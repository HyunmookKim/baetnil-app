#!/usr/bin/env python3
"""
이름 겹침 검사 — 빌드 전에 돌린다. 하나라도 걸리면 1 로 끝나 빌드를 멈춘다.

  python3 scripts/check-names.py                  # 저장소 코드 검사
  python3 scripts/check-names.py --refresh JAR..  # 바깥 라이브러리 이름표(scripts/kotlin-star-names.tsv)에 jar·aar 이름을 더한다

검사하는 것
 (1) 아이폰(native/ios/Baetnil): 한 모듈 안 Swift 최상위 타입·함수·상수 이름이 두 파일 이상에서 같으면 실패.
     같은 파일 안에서 두 번 선언해도 실패. (private 끼리 다른 파일이면 괜찮다 — 스위프트 규칙)
     private 과 internal 이 다른 파일에서 같은 이름이면 경고(헷갈리기 쉽다).
 (2) 안드로이드: 같은 패키지 안 최상위 class·object·interface·typealias 이름이 두 번이면 실패 (private 이라도 JVM 클래스 이름이 겹친다).
 (3) 안드로이드: 한 파일이 별(*) import 두 개 이상으로 같은 이름을 받고, 그 이름을 실제로 쓰는데,
     그 이름이 파일 자신의 패키지에도 없고 명시 import 도 없으면 실패. (2026-12-15 Alarm.kt 의 Json 겹침이 이것)
     우리 패키지끼리(kr.baetnil.app.*)와, 우리 패키지와 바깥 라이브러리(이름표 파일) 사이를 모두 본다.
 (5) 안드로이드: return@이름 의 이름이 앞쪽에서 부른 함수(이름( · 이름 {) 나 붙인 표(이름@)로 없으면 실패.
     (2026-12-16 Button → OkButton 으로 바꾸며 return@Button 을 남겨 빌드 #86 이 깨진 것이 이것)
 (6) 아이폰: @MainActor 아닌 타입의 static 저장값이 Swift 6 에서 안전하지 않으면 실패 — static var(저장), 또는
     Any · Formatter · NSRegularExpression · EKEventStore · JSONDecoder 같은 Sendable 아닌 형의 static let 인데
     nonisolated(unsafe) 가 없는 것. (2026-12-16 Legal.swift LegalDocs.raw: [String: Any] 로 빌드 #88 아이폰이 깨진 것이 이것)
 (7) 안드로이드: 파일 안 private 클래스를 internal · public 최상위 선언(val · var · fun)의 형 자리에 쓰면 실패.
     ('internal' property exposes its 'private-in-file' type — 2026-12-19 StowPlan.kt SH_STYLES 가 private ShSt 를 드러내 빌드가 깨진 것이 이것)
 (4) 아이폰: @MainActor 없는 함수가 메인 스레드 전용(@MainActor 타입의 static · @MainActor 최상위)을 await 없이 부르면 실패.
     (2026-12-12 TalkView likeN → Pub.num, 2026-12-16 AdminView fail → Say.tell 이 이것. --swift 로도 돈다)
"""
import os, re, sys, zipfile, subprocess, io
from collections import defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
IOS = os.path.join(ROOT, "native/ios/Baetnil")
AND = os.path.join(ROOT, "native/android/app/src/main/java")
TSV = os.path.join(ROOT, "scripts/kotlin-star-names.tsv")
bad, warn = [], []

def strip_comments(s):
    # 줄 주석 · 블록 주석 · 문자열을 지운다 (줄 번호는 남긴다)
    out, i, n = [], 0, len(s)
    while i < n:
        c = s[i]
        if s.startswith("//", i):
            j = s.find("\n", i); j = n if j < 0 else j; i = j; continue
        if s.startswith("/*", i):
            depth, i = 1, i + 2
            while i < n and depth:
                if s.startswith("/*", i): depth += 1; i += 2
                elif s.startswith("*/", i): depth -= 1; i += 2
                else:
                    if s[i] == "\n": out.append("\n")
                    i += 1
            continue
        if s.startswith('"""', i):
            j = s.find('"""', i + 3); j = n if j < 0 else j + 3
            out.append('""' + "\n" * s.count("\n", i, j)); i = j; continue
        if c == '"':
            j = i + 1
            while j < n and s[j] != '"' and s[j] != "\n":
                j += 2 if s[j] == "\\" else 1
            out.append('""'); i = j + 1; continue
        out.append(c); i += 1
    return "".join(out)

# ── (1) 스위프트
SW_DECL = re.compile(r'^(?:@\w+(?:\([^)]*\))?\s+)*((?:(?:public|internal|private|fileprivate|final|nonisolated|indirect)\s+)*)'
                     r'(struct|class|enum|actor|protocol|typealias|func|let|var)\s+([A-Za-z_]\w*)')
def swift():
    seen = defaultdict(list)   # 이름 -> [(파일, 줄, private?)]
    for f in sorted(os.listdir(IOS)):
        if not f.endswith(".swift"): continue
        txt = strip_comments(open(os.path.join(IOS, f), encoding="utf-8").read())
        for ln, line in enumerate(txt.split("\n"), 1):
            if not line or line[0] in " \t}": continue       # 최상위(들여쓰기 없음)만
            m = SW_DECL.match(line)
            if not m: continue
            mods, kind, name = m.groups()
            if kind == "func" and name in ("==", "<"): continue
            priv = "private" in mods
            seen[name].append((f, ln, priv, kind))
    for name, l in seen.items():
        if len(l) < 2: continue
        pub = [x for x in l if not x[2]]
        files = defaultdict(int)
        for x in l: files[x[0]] += 1
        # 함수는 겹쳐 싣기(overload)가 되므로 같은 파일 여러 개는 넘긴다 — 타입·상수만 같은 파일 두 번을 막는다
        same_file = [f for f, c in files.items() if c > 1 and any(x[0] == f and x[3] != "func" for x in l)]
        where = ", ".join(f"{x[0]}:{x[1]}" for x in l)
        if len({x[0] for x in pub}) > 1 and not all(x[3] == "func" for x in pub):
            bad.append(f"[아이폰] 최상위 이름 '{name}' 이 여러 파일에 있습니다: {where}")
        elif same_file:
            bad.append(f"[아이폰] 최상위 이름 '{name}' 이 한 파일에 두 번 있습니다: {where}")
        elif pub and len(l) > len(pub) and not all(x[3] == "func" for x in l):
            warn.append(f"[아이폰] '{name}' 이 private 과 공개 양쪽에 있습니다: {where}")

# ── 안드로이드 파일 읽기
KT_PKG = re.compile(r'^package\s+([\w.]+)', re.M)
KT_IMP = re.compile(r'^import\s+(\w+(?:\.\w+)*)(\.\*)?(?:\s+as\s+(\w+))?', re.M)
KT_TYPE = re.compile(r'^(?:@[\w.]+(?:\([^)]*\))?\s+)*((?:(?:private|internal|public|data|sealed|abstract|open|enum|annotation|inline|value|fun|inner)\s+)*)'
                     r'(class|object|interface|typealias)\s+([A-Za-z_]\w*)', re.M)
KT_TOP = re.compile(r'^(?:@[\w.]+(?:\([^)]*\))?\s+)*(?:(?:private|internal|public|inline|suspend|operator|infix|tailrec|const)\s+)*'
                    r'(?:fun|val|var)\s+(?:<[^>]*>\s*)?(?:[\w.<>?, ]+\.)?([A-Za-z_]\w*)', re.M)
def kt_files():
    for d, _, fs in os.walk(AND):
        for f in sorted(fs):
            if f.endswith(".kt"): yield os.path.join(d, f)

def kotlin():
    files = []
    types = defaultdict(lambda: defaultdict(list))   # 패키지 -> 이름 -> [파일:줄]
    names = defaultdict(set)                         # 패키지 -> 최상위 이름 (공개만)
    for p in kt_files():
        raw = open(p, encoding="utf-8").read()
        txt = strip_comments(raw)
        pkg = (KT_PKG.search(txt) or [None, ""])[1]
        rel = os.path.relpath(p, ROOT)
        for m in KT_TYPE.finditer(txt):
            mods, kind, name = m.groups()
            ln = txt.count("\n", 0, m.start()) + 1
            types[pkg][name].append(f"{rel}:{ln}")
            if "private" not in (mods or ""): names[pkg].add(name)
        for m in KT_TOP.finditer(txt):
            if "private" in m.group(0).split("fun")[0].split("val")[0].split("var")[0]: continue
            names[pkg].add(m.group(1))
        files.append((rel, pkg, txt))
    # (2) 같은 패키지 안 타입 이름 두 번
    for pkg, d in types.items():
        for name, l in d.items():
            if len(l) > 1:
                bad.append(f"[안드로이드] {pkg} 안에 '{name}' 타입이 두 번 있습니다: {', '.join(l)}")
    # (3) 별 import 로 같은 이름이 두 곳에서 들어오는 것
    ext = defaultdict(set)
    if os.path.exists(TSV):
        for line in open(TSV, encoding="utf-8"):
            if "\t" in line:
                a, b = line.rstrip("\n").split("\t", 1); ext[a].add(b)
    else:
        bad.append(f"[안드로이드] 바깥 라이브러리 이름표가 없습니다: {os.path.relpath(TSV, ROOT)}")
    missing = set()
    for rel, pkg, txt in files:
        stars, explicit = [], set()
        for m in KT_IMP.finditer(txt):
            path, star, alias = m.groups()
            if star: stars.append(path)
            else: explicit.add(alias or path.rsplit(".", 1)[-1])
        if len(stars) < 2: continue
        body = KT_IMP.sub("", txt)
        used = set(re.findall(r'(?<![\w.])([A-Za-z_]\w*)\b', body))
        src = defaultdict(list)
        for s in stars:
            if s.startswith("kr.baetnil."): pool = names.get(s, set())
            else:
                pool = ext.get(s)
                if pool is None: missing.add(s); continue
            for n in pool:
                if n in used: src[n].append(s)
        for n, l in src.items():
            l = sorted(set(l))
            if len(l) < 2 or n in explicit or n in names.get(pkg, set()): continue
            # 바깥 라이브러리끼리만 겹치는 것은 우리 책임이 아니다 (컴파일러가 이미 통과시킨 조합)
            if not any(x.startswith("kr.baetnil.") for x in l): continue
            bad.append(f"[안드로이드] {rel}: '{n}' 이 {' 와 '.join(x + '.*' for x in l)} 양쪽에서 들어옵니다 — 'import {[x for x in l if x.startswith('kr.baetnil.')][0]}.{n}' 처럼 하나를 적어 주세요")
    for s in sorted(missing):
        bad.append(f"[안드로이드] 이름표에 없는 별 import: {s}.* — scripts/check-names.py --refresh <jar> 로 더해 주세요")

# ── 이름표 만들기: jar · aar · JDK 모듈에서 패키지 바로 아래 공개 이름을 뽑는다
def jar_names(data, facades):
    out = set()
    z = zipfile.ZipFile(io.BytesIO(data))
    for n in z.namelist():
        if n.endswith(".jar"):            # aar 안 classes.jar
            out |= jar_names(z.read(n), facades); continue
        if not n.endswith(".class") or "$" in n or n.startswith("META-INF") or "/" not in n: continue
        pkg, cls = n[:-6].rsplit("/", 1)
        pkg = pkg.replace("/", ".")
        if cls.endswith("Kt") or "Kt__" in cls: facades.append(z.read(n))
        else: out.add((pkg, cls))
    return out
def facade_members(blobs):
    # 최상위 함수·속성 이름 — javap 로 public static 을 한꺼번에 읽는다 (파일 하나씩 부르면 아이콘 묶음에서 몇 분 걸린다)
    import tempfile
    out = set()
    d = tempfile.mkdtemp()
    paths = []
    for i, b in enumerate(blobs):
        q = os.path.join(d, f"c{i}.class"); open(q, "wb").write(b); paths.append(q)
    for k in range(0, len(paths), 400):
        r = subprocess.run(["javap"] + paths[k:k + 400], capture_output=True, text=True).stdout
        pkg = ""
        for line in r.split("\n"):
            m = re.match(r'(?:public )?(?:final )?(?:abstract )?class ([\w.]+)\.\w+ ', line)
            if m: pkg = m.group(1); continue
            m = re.search(r'public static (?:final )?(?:synchronized )?[\w.<>\[\], ?$]+ ([\w$]+(?:-[\w$]+)?)(?:\(|;)', line)
            if m and pkg:
                n = m.group(1)
                if n.startswith("get") and len(n) > 3 and n[3].isupper(): n = n[3].lower() + n[4:]
                out.add((pkg, n.split("-")[0]))     # Text-fLXpl1I 처럼 값 클래스 때문에 뒤에 붙는 꼬리를 뗀다
    return out
def refresh(paths):
    rows = set()
    if os.path.exists(TSV):
        rows = {tuple(l.rstrip("\n").split("\t", 1)) for l in open(TSV, encoding="utf-8") if "\t" in l}
    for p in paths:
        if p.startswith("jdk:"):          # jdk:java.time
            pk = p[4:]
            r = subprocess.run(["jimage", "list", os.path.join(os.environ.get("JAVA_HOME", "/usr/lib/jvm/default-java"), "lib/modules")],
                               capture_output=True, text=True).stdout
            pre = pk.replace(".", "/") + "/"
            for line in r.split("\n"):
                line = line.strip()
                if line.startswith(pre) and line.endswith(".class") and "$" not in line and "/" not in line[len(pre):]:
                    rows.add((pk, line[len(pre):-6]))
        else:
            fac = []
            rows |= jar_names(open(p, "rb").read(), fac)
            rows |= facade_members(fac)
    with open(TSV, "w", encoding="utf-8") as f:
        for a, b in sorted(rows): f.write(f"{a}\t{b}\n")
    print("이름표:", len(rows), "줄")

# ── (4) 아이폰 메인 스레드 검사 (2026-12-16 AdminView fail 이 Say.tell 을 불러 아이폰 빌드 #69~#71 실패 — 같은 실수 두 번째)
#   @MainActor 가 붙은 타입의 static 함수·값(nonisolated 아닌 것)과 @MainActor 최상위 함수·값은 메인 스레드 전용이다.
#   @MainActor 없는 최상위 함수, 또는 메인 스레드 아닌 타입 안의 함수가 그것을 await 없이 부르면 실패.
#   (본문에 MainActor · DispatchQueue.main 이 있으면 스스로 메인으로 넘기는 것으로 보고 넘긴다)
MA_TYPE = re.compile(r'^(?:@[\w.]+(?:\([^)]*\))?\s+)*(?:(?:public|internal|private|fileprivate|final|indirect)\s+)*'
                     r'(struct|class|enum|actor|extension)\s+([A-Za-z_][\w.]*)([^{]*)')
MA_MEM = re.compile(r'^\s*((?:@[\w.]+(?:\([^)]*\))?\s+)*)((?:(?:public|internal|private|fileprivate|final|override|nonisolated(?:\(unsafe\))?|static|class|lazy|mutating)\s+)*)'
                    r'(func|var|let)\s+([A-Za-z_]\w*)')
MA_TOP = re.compile(r'^((?:@[\w.]+(?:\([^)]*\))?\s+)*)((?:(?:public|internal|private|fileprivate|nonisolated(?:\(unsafe\))?)\s+)*)(func|var|let)\s+([A-Za-z_]\w*)')

def _ma_body(txt, start):
    # start 위치부터 첫 { 를 찾아 짝 맞는 } 까지 (본문 시작, 끝) — 없으면 None
    i = txt.find("{", start)
    if i < 0: return None
    d, j = 0, i
    while j < len(txt):
        c = txt[j]
        if c == "{": d += 1
        elif c == "}":
            d -= 1
            if d == 0: return (i, j + 1)
        j += 1
    return (i, len(txt))

def swift_mainactor():
    files = {}
    for f in sorted(os.listdir(IOS)):
        if f.endswith(".swift"):
            files[f] = strip_comments(open(os.path.join(IOS, f), encoding="utf-8").read())
    main_types, ma_static, ma_top = set(), set(), {}   # ma_top: 이름 -> 파일(private 이면) 또는 None
    types, funcs = [], []   # types: (파일, 이름, 메인?, 본문범위) · funcs: (파일, 줄, 이름, 메인?, async?, 본문범위, 타입이름)
    for f, txt in files.items():
        lines = txt.split("\n"); off = 0; offs = []
        for l in lines: offs.append(off); off += len(l) + 1
        for k, line in enumerate(lines):
            if not line or line[0] in " \t}": continue
            prev = lines[k - 1].strip() if k else ""
            m = MA_TYPE.match(line)
            if m:
                kind, name, rest = m.groups()
                main = "@MainActor" in line or prev == "@MainActor" or re.search(r'[:,]\s*(View|App|ViewModifier|Scene|UIViewRepresentable|UIViewControllerRepresentable|UIView|UIViewController|UIApplicationDelegate)\b', rest)
                rng = _ma_body(txt, offs[k])
                types.append((f, name, bool(main), kind, rng))
                if main and kind != "extension": main_types.add(name)
                continue
            m = MA_TOP.match(line)
            if m:
                attrs, mods, kind, name = m.groups()
                main = "@MainActor" in attrs or prev == "@MainActor"
                if main: ma_top[name] = f if ("private" in mods) else None
                if kind == "func":
                    rng = _ma_body(txt, offs[k])
                    head = txt[offs[k]: rng[0]] if rng else line
                    funcs.append((f, k + 1, name, main, " async" in head, rng, None))
    # 타입 안의 멤버 (한 단계 안쪽만)
    for f, tname, tmain, kind, rng in types:
        if not rng: continue
        txt = files[f]; base = tname.split(".")[0]
        if kind == "extension" and base in main_types: tmain = True
        body = txt[rng[0] + 1: rng[1] - 1]; d = 0; pos = 0
        for line in body.split("\n"):
            if d == 0:
                m = MA_MEM.match(line)
                if m:
                    attrs, mods, mk, mname = m.groups()
                    iso_off = "nonisolated" in mods
                    mmain = (tmain and not iso_off) or "@MainActor" in attrs
                    if tmain and not iso_off and ("static" in mods or "class " in mods) and kind != "extension":
                        ma_static.add((base, mname))
                    if mk == "func":
                        a = rng[0] + 1 + pos; r = _ma_body(txt, a)
                        head = txt[a: r[0]] if r else line
                        ln = txt.count("\n", 0, a) + 1
                        funcs.append((f, ln, f"{tname}.{mname}", mmain, " async" in head, r, tname))
            d += line.count("{") - line.count("}")
            pos += len(line) + 1
    for f, ln, name, main, asy, rng, tname in funcs:
        if main or not rng: continue
        body = files[f][rng[0]: rng[1]]
        if "MainActor" in body or "DispatchQueue.main" in body: continue
        hits = []
        for st in body.split("\n"):
            for tm in re.finditer(r'\b([A-Z]\w*)\s*\.\s*([A-Za-z_]\w*)\b', st):
                if (tm.group(1), tm.group(2)) in ma_static and not (asy and "await" in st[:tm.start()]):
                    hits.append(f"{tm.group(1)}.{tm.group(2)}")
            for tm in re.finditer(r'(?<![\w.])([A-Za-z_]\w*)\b', st):
                n = tm.group(1)
                if n in ma_top and (ma_top[n] is None or ma_top[n] == f) and not (asy and "await" in st[:tm.start()]):
                    hits.append(n)
        if hits:
            bad.append(f"[아이폰] {f}:{ln} 함수 '{name}' 에 @MainActor 가 없는데 메인 스레드 전용 {', '.join(sorted(set(hits)))} 을 부릅니다 — 함수 앞에 @MainActor 를 붙이세요")

NONSEND = re.compile(r'\bAny\b|AnyObject|Formatter\b|NSRegularExpression|EKEventStore|JSONDecoder|JSONEncoder|NSCache|UserDefaults|NSMutable|\bData\?|URLSession\b|CLLocationManager|AVAudio')
def swift_static():
    for f in sorted(os.listdir(IOS)):
        if not f.endswith(".swift"): continue
        txt = strip_comments(open(os.path.join(IOS, f), encoding="utf-8").read())
        lines = txt.split("\n"); off = 0; offs = []
        for l in lines: offs.append(off); off += len(l) + 1
        for k, line in enumerate(lines):
            if not line or line[0] in " \t}": continue
            m = MA_TYPE.match(line)
            if not m: continue
            kind, name, rest = m.groups()
            prev = lines[k - 1].strip() if k else ""
            if kind == "actor" or "@MainActor" in line or prev == "@MainActor" or re.search(r'[:,]\s*(View|App|ViewModifier|Scene|UIViewRepresentable|UIViewControllerRepresentable|UIView|UIViewController|UIApplicationDelegate)\b', rest):
                continue
            rng = _ma_body(txt, offs[k])
            if not rng: continue
            body = txt[rng[0] + 1: rng[1] - 1]; d = 0; pos = 0
            for bl in body.split("\n"):
                if d == 0:
                    mm = re.match(r'^\s*((?:@[\w.]+(?:\([^)]*\))?\s+)*)((?:(?:public|internal|private|fileprivate|final|nonisolated(?:\(unsafe\))?|static|lazy)\s+)*)(var|let)\s+([A-Za-z_]\w*)(.*)$', bl)
                    if mm and "static" in mm.group(2) and "nonisolated" not in mm.group(2) and "@MainActor" not in mm.group(1):
                        vk, vname, tail = mm.group(3), mm.group(4), mm.group(5)
                        eq = tail.find("="); br = tail.find("{")
                        stored = eq >= 0 and (br < 0 or eq < br) or br < 0
                        if stored:
                            why = None
                            if vk == "var": why = "static var(바뀌는 공유 값)"
                            else:
                                head = tail[:eq] if eq >= 0 else tail
                                rhs = tail[eq + 1:].strip() if eq >= 0 else ""
                                if NONSEND.search(head) or (":" not in head and NONSEND.search(rhs[:60])): why = "Sendable 아닌 형"
                            if why:
                                ln = txt.count("\n", 0, rng[0] + 1 + pos) + 1
                                bad.append(f"[아이폰] {f}:{ln} {name}.{vname} — {why} 의 static 이 @MainActor 아닌 타입에 있습니다. 앞에 nonisolated(unsafe) 를 붙이거나 타입에 @MainActor 를 붙이세요")
                d += bl.count("{") - bl.count("}")
                pos += len(bl) + 1

def kt_labels():
    for f in kt_files():
        txt = strip_comments(open(f, encoding="utf-8").read())
        rel = os.path.relpath(f, ROOT)
        for m in re.finditer(r"\breturn@(\w+)", txt):
            lab, at = m.group(1), m.start()
            back = txt[max(0, at - 8000):at]
            if re.search(r"\b" + re.escape(lab) + r"\s*(\(|\{)", back) or re.search(r"\b" + re.escape(lab) + r"@", back):
                continue
            ln = txt.count("\n", 0, at) + 1
            bad.append(f"[안드로이드] {rel}:{ln} return@{lab} — 앞에서 {lab}( 나 {lab} {{ 를 부른 곳이 없습니다 (이름을 바꾸고 표를 안 바꿨나요?)")

def kt_exposes():
    for f in kt_files():
        txt = strip_comments(open(f, encoding="utf-8").read())
        rel = os.path.relpath(f, ROOT)
        priv = set(re.findall(r"(?m)^private\s+(?:data\s+|enum\s+|sealed\s+|abstract\s+|open\s+|inner\s+)*(?:class|interface|object)\s+(\w+)", txt))
        if not priv: continue
        # 줄 맨 앞(최상위)에서 private 아닌 val · var · fun — 그 줄의 이름 뒤 형 자리(: … = / { 앞까지)
        for m in re.finditer(r"(?m)^(?:internal\s+|public\s+)?(?:(?:inline|suspend|operator|infix|tailrec|const|lateinit)\s+)*(val|var|fun)\b([^\n]*)", txt):
            line = m.group(0)
            if line.startswith("private"): continue
            # 그 선언이 끝나는 곳(다음 최상위 줄)까지 — 여러 줄에 걸친 mapOf(…) 의 생성자 이름도 형이 된다.
            #   fun 은 몸통({ … }) 안 지역 쓰임은 형이 아니므로 첫 줄(매개변수 · 돌려주는 형)만 본다
            nxt = re.search(r"\n(?=\S)", txt[m.end():])
            whole = txt[m.start(): m.end() + (nxt.start() if nxt else len(txt))]
            sig = m.group(2) if m.group(1) == "fun" else whole
            # fun: 괄호 안 매개변수 형 + 돌려주는 형 / val · var: 이름 뒤 : 형 또는 = 오른쪽의 mapOf<…>(…) 같은 것까지 본다 (= 뒤 생성자 이름도 형이 된다)
            for p in priv:
                if re.search(r"\b" + re.escape(p) + r"\b", sig):
                    ln = txt.count("\n", 0, m.start()) + 1
                    bad.append(f"[안드로이드] {rel}:{ln} private 클래스 {p} 를 private 아닌 최상위 {m.group(1)} 가 씁니다 — 클래스도 internal 로 하거나 그 선언을 private 으로 하세요")
                    break

if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "--refresh":
        refresh(sys.argv[2:]); sys.exit(0)
    swift()
    swift_mainactor()
    swift_static()
    if "--swift" not in sys.argv: kotlin(); kt_labels(); kt_exposes()
    for w in warn: print("경고:", w)
    for b in bad: print("실패:", b)
    print(f"이름 겹침 검사: 실패 {len(bad)} · 경고 {len(warn)}")
    sys.exit(1 if bad else 0)
