import SwiftUI
import PhotosUI
import UIKit

// ★ 사진 화면 — 옛 앱 사진 칸(.mrph 52 · .vph1 64 · .vphbig 꽉 차게 · .fp1 42) · 「촬영」「앨범」 · 사진 보기(#photoView)
//   안드로이드 PhotoUi.kt 와 같다.

/// 사진 한 장 — 폰에 있으면 폰에서, 없으면 받아서 그린다. 못 받으면 옛 앱처럼 「사진을 불러오지 못했습니다…」
struct PhotoImg: View {
    let src: String; let want: Int; var crop = true
    @State private var img: UIImage?
    @State private var failed = false
    var body: some View {
        let look = Store.shared.theme
        Group {
            if let img {
                if crop { Image(uiImage: img).resizable().scaledToFill() }
                else { Image(uiImage: img).resizable().scaledToFit() }
            } else {
                ZStack {
                    OldColor.of(0x0B1420, look)
                    if failed {
                        if want > 200 { Text(I18n.t("사진을 불러오지 못했습니다. 인터넷 연결을 확인해 주세요")).font(.subheadline).foregroundStyle(OldColor.of(0x7C93A8, look)).padding(10) }
                        else { Text("⚠").foregroundStyle(OldColor.of(0x7C93A8, look)) }
                    }
                }.frame(minHeight: crop ? nil : 120)
            }
        }
        .task(id: "\(want)|\(src.count)|\(src.prefix(64))|\(src.suffix(64))") {
            failed = false
            let s = src, w = want
            let r = await Task.detached { await Photos.load(s, w) }.value
            img = r; failed = r == nil
        }
    }
}

/// 「촬영」 사진기 — 옛 앱 <input capture="environment">
struct CameraPick: UIViewControllerRepresentable {
    var done: (Data?) -> Void
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Co { Co(done) }
    final class Co: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (Data?) -> Void
        init(_ d: @escaping (Data?) -> Void) { done = d }
        nonisolated func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let d = (info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.95)
            MainActor.assumeIsolated { picker.dismiss(animated: true); done(d) }
        }
        nonisolated func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            MainActor.assumeIsolated { picker.dismiss(animated: true); done(nil) }
        }
    }
}

/// 「촬영」 「앨범」 단추 — 고른 사진을 바이트로 넘긴다(여러 장)
struct PickBtns: View {
    var onFiles: ([Data]) -> Void
    @State private var cam = false
    @State private var items: [PhotosPickerItem] = []
    var body: some View {
        HStack(spacing: 8) {
            Button(I18n.t("촬영")) { cam = true }.buttonStyle(.mr)
            PhotosPicker(selection: $items, matching: .images) { Text(I18n.t("앨범")) }.buttonStyle(.mr)
        }
        .fullScreenCover(isPresented: $cam) {
            CameraPick { d in
                cam = false
                if let d { onFiles([d]) } else { }
            }.ignoresSafeArea()
        }
        .onChange(of: items) { l in
            guard !l.isEmpty else { return }
            items = []
            Task {
                var out: [Data] = []; var bad = false
                for it in l { if let d = try? await it.loadTransferable(type: Data.self) { out.append(d) } else { bad = true } }
                if bad { Say.tell(I18n.t("사진을 불러오지 못했습니다"), kind: "bad") }
                if !out.isEmpty { onFiles(out) }
            }
        }
    }
}

/// 고른 사진을 옛 앱 resizePhoto 로 줄인다 — 한 장씩 끝나는 대로 넘긴다
@MainActor func resizeEach(_ files: [Data], _ done: @escaping @MainActor (String) -> Void) {
    for b in files {
        Task {
            let url = await Task.detached { Photos.resize(b) }.value
            if let url { done(url) } else { Say.tell(I18n.t("사진을 불러오지 못했습니다"), kind: "bad") }
        }
    }
}

/// 작은 사진 + ✕
struct Thumb: View {
    let src: String; let size: CGFloat; var onOpen: () -> Void; var onDel: (() -> Void)?
    var body: some View {
        let look = Store.shared.theme
        PhotoImg(src: src, want: 240).frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(OldColor.of(0x2A5A8A, look), lineWidth: 1))
            .contentShape(Rectangle()).onTapGesture { onOpen() }
            .overlay(alignment: .topTrailing) {
                if let onDel {
                    Button(action: onDel) {
                        Text("✕").font(.bt(size: 12)).foregroundStyle(OldColor.of(0xE89090, look))
                            .frame(width: 24, height: 24).background(Circle().fill(OldColor.of(0x3A1010, look)))
                            .overlay(Circle().stroke(OldColor.of(0x7A3A3A, look), lineWidth: 1))
                    }.buttonStyle(.borderless).offset(x: 7, y: -7)
                }
            }
    }
}

struct ViewAt: Identifiable { let id: Int }

/// 기록 창 사진 줄 — 옛 앱 정비·장비·정비수첩·리뷰·수리·문서의 「사진」 줄 (메모 밑)
struct MrPhotoRow: View {
    let list: [String]; let edit: Bool; var onFiles: ([Data]) -> Void; var onDel: (Int) -> Void
    @State private var view: ViewAt?
    var body: some View {
        let look = Store.shared.theme
        HStack(alignment: .top) {
            Text(I18n.t("사진")).font(.bt(size: 10.5, weight: .semibold)).kerning(0.12 * 10.5).foregroundStyle(OldColor.of(0x8398AC, look))   // 옛 .mrlbl
                .frame(width: 80, alignment: .leading).padding(.top, 6)
            VStack(alignment: .leading, spacing: 8) {
                if list.isEmpty { Text(I18n.t("사진 없음")).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x7C93A8, look)).padding(.top, 8) }   // 옛 .mrnone2
                else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 62), alignment: .leading)], alignment: .leading, spacing: 10) {
                        ForEach(Array(list.enumerated()), id: \.offset) { i, p in Thumb(src: p, size: 52, onOpen: { view = ViewAt(id: i) }, onDel: edit ? { onDel(i) } : nil) }
                    }
                }
                if edit { PickBtns(onFiles: onFiles) }
            }
        }
        .fullScreenCover(item: $view) { v in PhotoViewer(list: list, start: v.id) { view = nil } }
    }
}

/// 항해일지 사진 자리 — 옛 앱 vphBox. 고칠 때 64 · ✕, 볼 때는 꽉 차게. 비었으면 단추만
struct VoyPhotoBox: View {
    let list: [String]; let edit: Bool; var onFiles: ([Data]) -> Void; var onDel: (Int) -> Void
    @State private var view: ViewAt?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !list.isEmpty {
                if edit {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), alignment: .leading)], alignment: .leading, spacing: 10) {
                        ForEach(Array(list.enumerated()), id: \.offset) { i, p in Thumb(src: p, size: 64, onOpen: { view = ViewAt(id: i) }, onDel: { onDel(i) }) }
                    }
                } else {
                    ForEach(Array(list.enumerated()), id: \.offset) { i, p in
                        PhotoImg(src: p, want: 1600, crop: false).frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 10))
                            .contentShape(Rectangle()).onTapGesture { view = ViewAt(id: i) }
                    }
                }
            }
            if edit { PickBtns(onFiles: onFiles) }
        }
        .fullScreenCover(item: $view) { v in PhotoViewer(list: list, start: v.id) { view = nil } }
    }
}

/// 사진 보기 — 옛 앱 #photoView: 어두운 바탕 · ‹ › · × · 「i / n」 · 「{n}배」 · 두 손가락 · 두 번 톡(2.5배) · 끌기 · 1~6배
struct PhotoViewer: View {
    let list: [String]; let start: Int; var onClose: () -> Void
    @State private var idx = 0
    @State private var s: CGFloat = 1
    @State private var s0: CGFloat = 1
    @State private var off: CGSize = .zero
    @State private var off0: CGSize = .zero
    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.opacity(0.93).ignoresSafeArea().onTapGesture { onClose() }
                if !list.isEmpty {
                    PhotoImg(src: list[min(idx, list.count - 1)], want: 1600, crop: false)
                        .frame(maxWidth: geo.size.width * 0.92, maxHeight: geo.size.height * 0.86)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .scaleEffect(s).offset(off)
                        .gesture(MagnificationGesture()
                            .onChanged { v in s = min(6, max(1, s0 * v)); clamp(geo.size) }
                            .onEnded { _ in s0 = s; off0 = off })
                        .simultaneousGesture(DragGesture()
                            .onChanged { v in guard s > 1.02 else { return }; off = CGSize(width: off0.width + v.translation.width, height: off0.height + v.translation.height); clamp(geo.size) }
                            .onEnded { _ in off0 = off })
                        .onTapGesture(count: 2) {
                            withAnimation(.easeOut(duration: 0.18)) { if s > 1.02 { reset() } else { s = 2.5; s0 = 2.5 } }
                        }
                }
                let one = list.count < 2 || s > 1.02
                if !one {
                    HStack {
                        vbtn("‹") { idx = (idx - 1 + list.count) % list.count; reset() }
                        Spacer()
                        vbtn("›") { idx = (idx + 1) % list.count; reset() }
                    }.padding(.horizontal, 8)
                }
                VStack {
                    HStack {
                        if s > 1.02 {     // 옛 #pvZoom{13px · 700 · #dfe9f2 · #0009 · 안쪽 4×10 · 모서리 12}
                            Text(I18n.tsub("{n}배", ["n": Logic.n1(Double(s))])).font(.bt(size: 13, weight: .bold)).foregroundStyle(Color(red: 0xDF / 255, green: 0xE9 / 255, blue: 0xF2 / 255))
                                .padding(.horizontal, 10).padding(.vertical, 4).background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.6)))
                        }
                        Spacer()
                        Button(action: onClose) {
                            Text("×").font(.bt(size: 22)).foregroundStyle(.white).frame(width: 44, height: 44)
                                .background(Circle().fill(Color.white.opacity(0.08))).overlay(Circle().stroke(Color.white.opacity(0.19), lineWidth: 1))
                        }.buttonStyle(.plain)
                    }.padding(14)
                    Spacer()
                    Text("\(idx + 1) / \(list.count)").font(.bt(size: 13)).foregroundStyle(Color(white: 0.8))   // 옛 #pvCnt{13px · #ccc · #0008 · 모서리 12}
                        .padding(.horizontal, 12).padding(.vertical, 3).background(Capsule().fill(Color.black.opacity(0.53))).padding(.bottom, 18)
                }
            }
        }
        .onAppear { idx = min(max(0, start), max(0, list.count - 1)) }
    }
    private func reset() { s = 1; s0 = 1; off = .zero; off0 = .zero }
    // 사진이 화면 밖으로 달아나지 않게 붙잡는다 (옛 pvClamp)
    private func clamp(_ sz: CGSize) {
        let mx = sz.width * (s - 1) / 2, my = sz.height * (s - 1) / 2
        off = CGSize(width: min(mx, max(-mx, off.width)), height: min(my, max(-my, off.height)))
    }
    private func vbtn(_ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Text(t).font(.bt(size: 26)).foregroundStyle(.white).frame(width: 48, height: 48)
                .background(Circle().fill(Color.white.opacity(0.08))).overlay(Circle().stroke(Color.white.opacity(0.19), lineWidth: 1))
        }.buttonStyle(.plain)
    }
}

/// 기록 창의 사진 — 창이 열려 있나 · 저장하고 닫았나 (옛 앱 창은 고치는 그대로 저장됐다)
@MainActor final class PhotoLive { var open = true; var saved = false }

/// 옛 openForm 의 photos 칸 (renderFormPhotos · formPhotoPick) — 64×64 썸네일(모서리 8 · 테두리 #2a5a8a),
/// 왼쪽 아래 번호(.fphotn #1e4060 · #c8dff0 11px), 오른쪽 위 ✕(.fphotox 20 · #a33), 없으면 「아직 사진이 없습니다」(.fhint),
/// 그 밑 칩 [+ 사진 추가](.fchip #12283e · 테두리 #24486c · #9ed0f5 12px · 모서리 14). 칩을 누르면 촬영 · 앨범. 안드로이드 FormPhotos 와 같다.
struct FormPhotos: View {
    let list: [String]
    var canAdd = true
    let onFiles: ([Data]) -> Void
    let onDel: (Int) -> Void
    @State private var menu = false
    @State private var cam = false
    @State private var album = false
    @State private var items: [PhotosPickerItem] = []
    @State private var view: ViewAt?
    var body: some View {
        let look = Store.shared.theme
        VStack(alignment: .leading, spacing: 0) {
            if list.isEmpty {
                Text(I18n.t("아직 사진이 없습니다")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8AA0B4, look)).padding(.top, 7)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), alignment: .leading)], alignment: .leading, spacing: 8) {
                    ForEach(Array(list.enumerated()), id: \.offset) { i, p in
                        ZStack {
                            PhotoImg(src: p, want: 128).frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(OldColor.of(0x2A5A8A, look), lineWidth: 1))
                                .onTapGesture { view = ViewAt(id: i) }
                            Text(String(i + 1)).font(.bt(size: 11)).foregroundStyle(OldColor.of(0xC8DFF0, look))
                                .padding(.horizontal, 4).frame(minWidth: 18, minHeight: 18)
                                .background(OldColor.of(0x1E4060, look), in: Capsule())
                                .frame(width: 64, height: 64, alignment: .bottomLeading).offset(x: -4, y: 4)
                            Button { onDel(i) } label: {
                                Text("✕").font(.bt(size: 12)).foregroundStyle(.white).frame(width: 20, height: 20)
                                    .background(Color(hex: 0xAA3333), in: Circle())
                            }.buttonStyle(.plain)
                                .frame(width: 64, height: 64, alignment: .topTrailing).offset(x: 6, y: -6)
                        }.padding(.top, 4).padding(.trailing, 6)
                    }
                }
            }
            if canAdd {
                Button { menu = true } label: {
                    Text(I18n.t("+ 사진 추가")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x9ED0F5, look))
                        .padding(.horizontal, 11).padding(.vertical, 5)
                        .background(OldColor.of(0x12283E, look), in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(OldColor.of(0x24486C, look), lineWidth: 1))
                }.buttonStyle(.plain).padding(.top, 7)
            }
        }
        .confirmationDialog(I18n.t("+ 사진 추가"), isPresented: $menu) {
            Button(I18n.t("촬영")) { cam = true }
            Button(I18n.t("앨범")) { album = true }
        }
        .fullScreenCover(isPresented: $cam) {
            CameraPick { d in
                cam = false
                if let d { onFiles([d]) }
            }.ignoresSafeArea()
        }
        .photosPicker(isPresented: $album, selection: $items, matching: .images)
        .onChange(of: items) { l in
            guard !l.isEmpty else { return }
            items = []
            Task {
                var out: [Data] = []; var bad = false
                for it in l { if let d = try? await it.loadTransferable(type: Data.self) { out.append(d) } else { bad = true } }
                if bad { Say.tell(I18n.t("사진을 불러오지 못했습니다"), kind: "bad") }
                if !out.isEmpty { onFiles(out) }
            }
        }
        .fullScreenCover(item: $view) { v in PhotoViewer(list: list, start: v.id) { view = nil } }
    }
}
