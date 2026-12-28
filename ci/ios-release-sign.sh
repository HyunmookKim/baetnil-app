#!/usr/bin/env bash
# ★ 2026-12-28 — 옛 앱(5.x) 아이폰: 보관본 만들기 → 애플 클라우드 서명 → 확인 → 애플에 올리기.
#   .github/workflows/ios-release.yml 이 부른다. 바꿀 때 사장님 손이 들지 않게 단계를 여기로 옮겼다.
#   까닭: 배포 인증서의 비밀 열쇠를 깃허브 캐시(ios-dist-cert-v1)에 두었는데, 캐시가 10GB 를 넘으면 오래된 것부터 지워진다
#     (새 앱 빌드의 gradle 캐시가 하루에도 몇 GB). 그때마다 인증서를 새로 만들려다 한도(3개)에 걸렸다 — #49 · #52 · #56.
#   클라우드 서명은 인증서와 비밀 열쇠를 애플이 갖고 있다. 우리는 아무것도 보관하지 않고, 인증서를 취소할 일도 없다.
#     (애플 문서 「Cloud signing」 — App Store Connect API 키가 Admin 이어야 한다. 사장님이 2026-12-17 에 Admin 키로 바꾸심.)
#   받는 값: VERSION · BUILD_NO · UPLOAD(true|false) · TEAM · ISSUER · ASC_KEY_PATH · ASC_KEY_ID_OK · BUNDLE_ID
set -euo pipefail
for v in VERSION BUILD_NO UPLOAD TEAM ISSUER ASC_KEY_PATH ASC_KEY_ID_OK BUNDLE_ID; do [ -n "${!v:-}" ] || { echo "::error::빈 값: $v"; exit 1; }; done
cd "$(dirname "$0")/../ios/App"
AUTH=(-authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID_OK" -authenticationKeyIssuerID "$ISSUER")
AR="$RUNNER_TEMP/App.xcarchive"; LOG="$RUNNER_TEMP/xc.log"
show () { grep -iE " error: |error:|Cloud signing|No signing certificate|provisioning|\*\* (ARCHIVE|EXPORT)" "$1" | sort -u | head -n 40 || true; }

echo "── 보관본 (서명은 아래에서 애플이 한다)"
xcodebuild archive -workspace App.xcworkspace -scheme App -configuration Release -destination 'generic/platform=iOS' \
  -archivePath "$AR" MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD_NO" \
  DEVELOPMENT_TEAM="$TEAM" CODE_SIGNING_ALLOWED=NO > "$LOG" 2>&1 \
  || { show "$LOG"; tail -n 60 "$LOG"; echo "::error::보관본을 만들지 못했습니다"; exit 1; }
show "$LOG"
APP=$(ls -d "$AR/Products/Applications"/*.app | head -1)
[ -f "$APP/GoogleService-Info.plist" ] || { echo "::error::앱 알맹이에 GoogleService-Info.plist 가 없습니다. 이대로 내면 아이폰에서 켜자마자 죽습니다."; exit 1; }
plutil -lint "$APP/GoogleService-Info.plist"
pb () { /usr/libexec/PlistBuddy -c "Print :$1" "$APP/Info.plist"; }
[ "$(pb CFBundleIdentifier)" = "$BUNDLE_ID" ] && [ "$(pb CFBundleShortVersionString)" = "$VERSION" ] && [ "$(pb CFBundleVersion)" = "$BUILD_NO" ] \
  || { echo "::error::보관본의 번들·버전·빌드 번호가 다릅니다: $(pb CFBundleIdentifier) $(pb CFBundleShortVersionString) $(pb CFBundleVersion)"; exit 1; }
# 내보내기는 「보관본에 적힌 권한」 을 보고 서명한다. 서명 없는 보관본에는 그것이 없으므로, 권한만 적는 임시 서명(ad-hoc)을 해 둔다.
for F in "$APP"/Frameworks/*; do [ -e "$F" ] && codesign --force --sign - --timestamp=none "$F"; done
codesign --force --sign - --timestamp=none --entitlements App/App.entitlements "$APP"
/usr/libexec/PlistBuddy -c "Add :ApplicationProperties:Team string $TEAM" "$AR/Info.plist" 2>/dev/null || /usr/libexec/PlistBuddy -c "Set :ApplicationProperties:Team $TEAM" "$AR/Info.plist"

opts () { cat > "$RUNNER_TEMP/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>teamID</key><string>${TEAM}</string>
  <key>destination</key><string>$1</string>
  <key>uploadSymbols</key><true/>
  <key>signingStyle</key><string>automatic</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>generateAppStoreInformation</key><true/>
</dict></plist>
PLIST
plutil -lint "$RUNNER_TEMP/ExportOptions.plist" >/dev/null; }
exp () { opts "$1"; xcodebuild -exportArchive -archivePath "$AR" -exportOptionsPlist "$RUNNER_TEMP/ExportOptions.plist" -exportPath "$2" \
  -allowProvisioningUpdates "${AUTH[@]}" > "$LOG" 2>&1 || { show "$LOG"; tail -n 50 "$LOG"; echo "::error::$3"; exit 1; }; show "$LOG"; }

echo "── 먼저 이 기계로만 내보내 서명과 권한을 본다"
exp export "$RUNNER_TEMP/out" "클라우드 서명으로 내보내지 못했습니다"
IPA=$(ls "$RUNNER_TEMP/out"/*.ipa | head -1); rm -rf "$RUNNER_TEMP/ipa"; mkdir -p "$RUNNER_TEMP/ipa"; unzip -q "$IPA" -d "$RUNNER_TEMP/ipa"
S=$(ls -d "$RUNNER_TEMP/ipa/Payload"/*.app | head -1)
codesign --verify --deep --strict "$S"; codesign -dvv "$S" 2>&1 | grep -E "^Authority=" | head -3
codesign -d --entitlements - "$S" > "$RUNNER_TEMP/ent.txt" 2>&1 || true
for k in com.apple.developer.applesignin aps-environment; do grep -q "$k" "$RUNNER_TEMP/ent.txt" || { echo "::error::서명에 권한이 없습니다: $k"; exit 1; }; done
grep -A3 aps-environment "$RUNNER_TEMP/ent.txt" | grep -q production || { echo "::error::알림 권한이 production 이 아닙니다"; exit 1; }
echo "확인 끝 · $VERSION ($BUILD_NO) · 애플 로그인 · 알림 권한 있음"
if [ "$UPLOAD" = true ]; then exp upload "$RUNNER_TEMP/up" "애플에 올리지 못했습니다"; echo "★ 애플에 올렸습니다 · $VERSION ($BUILD_NO)"; else echo "만들기만 했습니다"; fi
