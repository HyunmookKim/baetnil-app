#!/usr/bin/env bash
# ★ 2026-12-11 — 새 아이폰 앱 스토어용 빌드·테스트플라이트 올리기. 자동 작업 파일(native-release.yml)이 부른다.
#   받는 값: VERSION · UPLOAD · GOOGLE_SERVICE_PLIST · ASC_KEY_P8 · ASC_KEY_ID · ASC_KEY_ID_PLAIN · ASC_ISSUER_ID · APPLE_TEAM_ID
#   ★ 2026-12-17 HANDOFF 13번 — 채웠다. 옛 앱(ios-release.yml)의 열쇠 · 인증서 · 프로파일 · 보관본 · 확인 · 올리기 단계를
#     그대로 옮겼다. 다른 점은 Xcode 프로젝트가 xcodegen 으로 만든 Baetnil.xcodeproj(타깃 Baetnil)라는 것뿐이다.
#   ★ 서명은 옛 앱과 같은 배포 인증서(certs/ 보관함 · fastlane cert)를 쓴다. 번들 번호도 같다(kr.baetnil.app) → 스토어에서 같은 앱의 업데이트.
#   ★ 비밀값은 이 기계의 임시 자리에만 풀고 끝나면 지운다. 로그에 값을 찍지 않는다.
set -e
R="$(cd "$(dirname "$0")/.." && pwd)"
BUNDLE_ID=kr.baetnil.app

# ── 판 번호 — 새 앱은 6.NN (2026-12-18 사장님 결정). 5.x 는 옛 웹 앱 몫.
: "${VERSION:?판 번호가 없습니다}"
bash "$R/ci/native-version-check.sh" "$VERSION"
# ── 올리기 막음 — 사장님이 직접 써 본 뒤 「올려라」라고 해야만 올린다 (2026-12-18). 작업 파일의 guard 와 이중으로.
if [ "${UPLOAD:-none}" != none ] && [ "${CONFIRM:-}" != "올려라" ]; then
  echo "::error::스토어 올리기는 confirm 칸에 「올려라」가 있어야 합니다(사장님이 써 본 뒤). 올리지 않고 멈춥니다."; exit 1; fi

# ── 옛 앱에서 뽑는 것들 · 빌드 전 검사 (native-ios.sh 와 같다)
node "$R/ci/i18n-extract.js"     # 화면 말 사전(옛 앱 그대로)
node "$R/ci/seeds-extract.js"    # 새 배 기본값(옛 앱 그대로)
node "$R/ci/legal-extract.js"    # 약관 · 개인정보 · 위치정보 약관(옛 앱 그대로)
node "$R/ci/dg-extract.js"       # 기본 도면 · 기본 칸 번호(옛 앱 그대로)
node "$R/ci/hc-extract.js"       # 조화상수 물때 계산기(옛 앱 그대로)
(cd "$R" && python3 scripts/check-names.py --swift && python3 scripts/brace-check.py $(git -C "$R" ls-files 'native/ios/*.swift') \
   && python3 scripts/swift-api-check.py $(git -C "$R" ls-files 'native/ios/*.swift') && python3 scripts/i18n-check.py $(git -C "$R" ls-files 'native/ios/*.swift'))

cd "$R/native/ios"
command -v xcodegen >/dev/null || brew install xcodegen
KC="$RUNNER_TEMP/build.keychain-db"
cleanup() { rm -rf ~/private_keys "$RUNNER_TEMP/asc_key.json" "$RUNNER_TEMP/a" "$RUNNER_TEMP/b" "$RUNNER_TEMP"/*.raw "$RUNNER_TEMP/try.p8"
            security delete-keychain "$KC" 2>/dev/null || true; rm -f "$R/native/ios/Baetnil/GoogleService-Info.plist"; }
trap cleanup EXIT
# 파이어베이스 설정 — 스토어용은 반드시 있어야 한다(없으면 켜자마자 죽는다 · 옛 앱 빌드 18)
: "${GOOGLE_SERVICE_PLIST:?GoogleService-Info.plist 비밀값이 없습니다}"
printf '%s' "$GOOGLE_SERVICE_PLIST" > "$RUNNER_TEMP/gs.raw"
if head -c5 "$RUNNER_TEMP/gs.raw" | grep -q '<'; then cp "$RUNNER_TEMP/gs.raw" Baetnil/GoogleService-Info.plist
else base64 --decode -i "$RUNNER_TEMP/gs.raw" -o Baetnil/GoogleService-Info.plist; fi
REV=$(/usr/libexec/PlistBuddy -c "Print :REVERSED_CLIENT_ID" Baetnil/GoogleService-Info.plist 2>/dev/null || true)
export REV
xcodegen generate

# ── 애플 열쇠 놓기 (옛 앱 그대로 — 두 비밀값 중 실제로 열리는 열쇠를 골라 쓴다)
mkdir -p ~/private_keys
clean () { tr -d '\r' < "$1" | sed $'1s/^\xEF\xBB\xBF//'; }
printf '%s' "$ASC_KEY_P8" > "$RUNNER_TEMP/a.raw"; clean "$RUNNER_TEMP/a.raw" > "$RUNNER_TEMP/a"
printf '%s' "$ASC_KEY_ID" > "$RUNNER_TEMP/b.raw"; clean "$RUNNER_TEMP/b.raw" > "$RUNNER_TEMP/b"
KEY_ID=$(printf '%s' "$ASC_KEY_ID_PLAIN" | tr -d '[:space:]')
printf '%s' "$KEY_ID" | grep -Eq '^[A-Z0-9]{10}$' || { echo "::error::저장소 변수 ASC_KEY_ID_PLAIN 이 열 글자짜리 키 ID 가 아닙니다."; exit 1; }
ASC_KEY_PATH=~/private_keys/AuthKey_${KEY_ID}.p8
OK=0
for CAND in "$RUNNER_TEMP/a" "$RUNNER_TEMP/b"; do
  BODY=$(sed -e 's/-----BEGIN PRIVATE KEY-----//g' -e 's/-----END PRIVATE KEY-----//g' "$CAND" | tr -d '[:space:]')
  [ ${#BODY} -gt 100 ] || continue
  { echo '-----BEGIN PRIVATE KEY-----'; printf '%s' "$BODY" | fold -w 64; echo; echo '-----END PRIVATE KEY-----'; } > "$RUNNER_TEMP/try.p8"
  if openssl pkey -in "$RUNNER_TEMP/try.p8" -noout 2>/dev/null; then cp "$RUNNER_TEMP/try.p8" "$ASC_KEY_PATH"; chmod 600 "$ASC_KEY_PATH"; OK=1; echo "열쇠를 찾았습니다"; break; fi
done
[ "$OK" = 1 ] || { echo "::error::어느 비밀값에서도 온전한 .p8 열쇠를 찾지 못했습니다."; exit 1; }

# ── 배포용 인증서 · 프로파일 받아 오기 (옛 앱 그대로)
export FASTLANE_SKIP_UPDATE_CHECK=1 FASTLANE_HIDE_CHANGELOG=1 FASTLANE_DISABLE_COLORS=1
KEY_ID="$KEY_ID" ISSUER="$ASC_ISSUER_ID" KP="$ASC_KEY_PATH" ruby -rjson -e \
  'puts JSON.pretty_generate({"key_id"=>ENV["KEY_ID"],"issuer_id"=>ENV["ISSUER"],"key"=>File.read(ENV["KP"]),"in_house"=>false})' > "$RUNNER_TEMP/asc_key.json"
security create-keychain -p ci "$KC"
security set-keychain-settings -lut 21600 "$KC"
security unlock-keychain -p ci "$KC"
security list-keychains -d user -s "$KC" $(security list-keychains -d user | tr -d '"')
security default-keychain -s "$KC"
# ★ 2026-12-17 — 서명은 기본으로 애플 클라우드 서명(SIGN_MODE=cloud).
#   까닭: 옛 배포 인증서의 비밀 열쇠가 있던 깃허브 보관함(ios-dist-cert-v1)이 지워졌고, 애플 배포 인증서는 3개 한도라 새로 못 만든다.
#   클라우드 서명은 인증서를 취소하지도, 비밀 열쇠를 보관하지도 않는다. 보관본은 서명 없이 만들고, 내보낼 때 애플이 서명한다.
#   옛 방식(fastlane cert/sigh)은 SIGN_MODE=fastlane 으로 그대로 남겨 둔다.
SIGN_MODE="${SIGN_MODE:-cloud}"
if [ "$SIGN_MODE" = fastlane ]; then
mkdir -p "$R/certs" "$RUNNER_TEMP/profiles"
fastlane run cert development:false api_key_path:"$RUNNER_TEMP/asc_key.json" team_id:"$APPLE_TEAM_ID" \
  keychain_path:"$KC" keychain_password:ci output_path:"$R/certs"
fastlane run sigh development:false app_identifier:"$BUNDLE_ID" api_key_path:"$RUNNER_TEMP/asc_key.json" team_id:"$APPLE_TEAM_ID" \
  output_path:"$RUNNER_TEMP/profiles" filename:baetnil.mobileprovision
PP="$RUNNER_TEMP/profiles/baetnil.mobileprovision"
PROFILE_NAME=$(security cms -D -i "$PP" | plutil -extract Name raw -)
UUID=$(security cms -D -i "$PP" | plutil -extract UUID raw -)
mkdir -p ~/Library/MobileDevice/Provisioning\ Profiles
cp "$PP" ~/Library/MobileDevice/Provisioning\ Profiles/"$UUID".mobileprovision
echo "프로파일 준비 완료 · $PROFILE_NAME"

# ── 앱 타깃(Baetnil)에만 서명 설정 — 패키지(파이어베이스 등)에는 손대지 않는다 (옛 앱 「팟에는 손대지 않는다」와 같은 뜻)
TEAM="$APPLE_TEAM_ID" PROFILE_NAME="$PROFILE_NAME" BUNDLE_ID="$BUNDLE_ID" ruby - <<'RUBY'
require 'xcodeproj'
proj = Xcodeproj::Project.open('Baetnil.xcodeproj')
app  = proj.targets.find { |t| t.name == 'Baetnil' }
raise 'Baetnil 타깃을 못 찾음' unless app
app.build_configurations.each do |c|
  c.build_settings['CODE_SIGN_ENTITLEMENTS']    = 'Baetnil/Baetnil.entitlements'
  c.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = ENV['BUNDLE_ID']
  c.build_settings['DEVELOPMENT_TEAM']          = ENV['TEAM']
  c.build_settings['CODE_SIGN_STYLE']           = 'Manual'
  c.build_settings['CODE_SIGN_IDENTITY']        = 'Apple Distribution'
  c.build_settings['PROVISIONING_PROFILE_SPECIFIER'] = ENV['PROFILE_NAME']
end
proj.save
puts "Baetnil 타깃 서명 설정 완료"
RUBY

else
TEAM="$APPLE_TEAM_ID" BUNDLE_ID="$BUNDLE_ID" ruby - <<'RUBY'
require 'xcodeproj'
proj = Xcodeproj::Project.open('Baetnil.xcodeproj')
app  = proj.targets.find { |t| t.name == 'Baetnil' }
raise 'Baetnil 타깃을 못 찾음' unless app
app.build_configurations.each do |c|
  c.build_settings['CODE_SIGN_ENTITLEMENTS']    = 'Baetnil/Baetnil.entitlements'
  c.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = ENV['BUNDLE_ID']
  c.build_settings['DEVELOPMENT_TEAM']          = ENV['TEAM']
  c.build_settings['CODE_SIGN_STYLE']           = 'Automatic'
end
proj.save
puts "Baetnil 타깃 서명 설정 완료 (클라우드 서명)"
RUBY
fi
# ── 보관본 만들기 (archive). 빌드 번호는 시각(분까지) — 늘 커지고 겹치지 않는다
BUILD_NO=$(date -u +%Y%m%d%H%M)
security unlock-keychain -p ci "$KC"
set +e
xcodebuild archive -project Baetnil.xcodeproj -scheme Baetnil -configuration Release -destination 'generic/platform=iOS' \
  -archivePath "$RUNNER_TEMP/Baetnil.xcarchive" MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD_NO" \
  $([ "$SIGN_MODE" = cloud ] && echo CODE_SIGNING_ALLOWED=NO) > "$RUNNER_TEMP/archive.log" 2>&1
AR=$?
set -e
grep -E " error: |\*\* ARCHIVE" "$RUNNER_TEMP/archive.log" | head -n 40 || true
[ $AR = 0 ] || { tail -n 60 "$RUNNER_TEMP/archive.log"; echo "::error::보관본(archive)을 만들지 못했습니다"; exit 1; }

# ── ★ 올리기 앞에서 본다: 파이어베이스 설정이 앱 알맹이에 들어갔나 · 애플 로그인 · 알림 권한이 서명에 들어갔나 (옛 앱 그대로)
APP=$(ls -d "$RUNNER_TEMP/Baetnil.xcarchive/Products/Applications"/*.app | head -1)
[ -f "$APP/GoogleService-Info.plist" ] || { echo "::error::앱 알맹이에 GoogleService-Info.plist 가 없습니다. 이대로 내면 아이폰에서 켜자마자 죽습니다."; exit 1; }
plutil -lint "$APP/GoogleService-Info.plist"
entcheck () {
codesign -d --entitlements - "$1" > "$RUNNER_TEMP/ent.txt" 2>&1 || true
grep -q "com.apple.developer.applesignin" "$RUNNER_TEMP/ent.txt" || { echo "::error::서명에 애플 로그인 권한(applesignin)이 없습니다."; exit 1; }
grep -q "aps-environment" "$RUNNER_TEMP/ent.txt" || { echo "::error::서명에 알림 권한(aps-environment)이 없습니다."; exit 1; }
}
# 클라우드 서명은 보관본에 서명이 없으니, 권한 검사는 내보낸 앱에서 한다(아래).
[ "$SIGN_MODE" = fastlane ] && entcheck "$APP"
SV=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Info.plist")
[ "$SV" = "$VERSION" ] || { echo "::error::앱 판 번호가 $SV 입니다($VERSION 이어야 합니다)."; exit 1; }
echo "확인 끝 · 판 $SV ($BUILD_NO)"

# ── 클라우드 서명: 먼저 이 기계로 내보내 서명 권한을 보고, 고르면 그 .ipa 를 애플(테스트플라이트)로 올린다
if [ "$SIGN_MODE" = cloud ]; then
cat > "$RUNNER_TEMP/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>teamID</key><string>${APPLE_TEAM_ID}</string>
  <key>destination</key><string>export</string>
  <key>uploadSymbols</key><true/>
  <key>signingStyle</key><string>automatic</string>
  <key>generateAppStoreInformation</key><true/>
</dict>
</plist>
PLIST
plutil -lint "$RUNNER_TEMP/ExportOptions.plist"
set +e
xcodebuild -exportArchive -archivePath "$RUNNER_TEMP/Baetnil.xcarchive" -exportOptionsPlist "$RUNNER_TEMP/ExportOptions.plist" \
  -exportPath "$RUNNER_TEMP/out" -allowProvisioningUpdates \
  -authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID" > "$RUNNER_TEMP/export.log" 2>&1
EX=$?
set -e
grep -iE "error|cloud|certificate|signing|EXPORT" "$RUNNER_TEMP/export.log" | head -n 40 || true
[ $EX = 0 ] || { tail -n 40 "$RUNNER_TEMP/export.log"; echo "::error::클라우드 서명으로 내보내지 못했습니다"; exit 1; }
IPA=$(ls "$RUNNER_TEMP/out"/*.ipa | head -1)
rm -rf "$RUNNER_TEMP/ipa" && mkdir -p "$RUNNER_TEMP/ipa" && (cd "$RUNNER_TEMP/ipa" && unzip -q "$IPA")
entcheck "$(ls -d "$RUNNER_TEMP/ipa/Payload"/*.app | head -1)"
codesign -dvv "$(ls -d "$RUNNER_TEMP/ipa/Payload"/*.app | head -1)" 2>&1 | grep -E "^Authority=" | head -3
if [ "$UPLOAD" = testflight ]; then
  xcrun altool --upload-app -f "$IPA" -t ios --apiKey "$KEY_ID" --apiIssuer "$ASC_ISSUER_ID"
  echo "테스트플라이트로 올렸습니다 · 판 $VERSION ($BUILD_NO)"
else
  echo "만들기만 했습니다(올리지 않음) · 판 $VERSION ($BUILD_NO)"; ls -la "$RUNNER_TEMP/out"
fi
exit 0
fi

# ── 내보내기 · 고르면 애플(테스트플라이트)로 올리기
DEST=export; [ "$UPLOAD" = testflight ] && DEST=upload
cat > "$RUNNER_TEMP/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>teamID</key><string>${APPLE_TEAM_ID}</string>
  <key>destination</key><string>${DEST}</string>
  <key>uploadSymbols</key><true/>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>Apple Distribution</string>
  <key>provisioningProfiles</key>
  <dict><key>${BUNDLE_ID}</key><string>${PROFILE_NAME}</string></dict>
  <key>generateAppStoreInformation</key><true/>
</dict>
</plist>
PLIST
plutil -lint "$RUNNER_TEMP/ExportOptions.plist"
security unlock-keychain -p ci "$KC"
xcodebuild -exportArchive -archivePath "$RUNNER_TEMP/Baetnil.xcarchive" -exportOptionsPlist "$RUNNER_TEMP/ExportOptions.plist" \
  -exportPath "$RUNNER_TEMP/out" -authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID"
if [ "$DEST" = upload ]; then echo "테스트플라이트로 올렸습니다 · 판 $VERSION ($BUILD_NO)"; else echo "만들기만 했습니다(올리지 않음) · 판 $VERSION ($BUILD_NO)"; ls -la "$RUNNER_TEMP/out"; fi
