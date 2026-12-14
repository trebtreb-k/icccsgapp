#!/usr/bin/env bash
# สร้างไฟล์ .ipa สำหรับส่ง TestFlight / App Store
#   src/  →  ng build --prod  →  cordova prepare ios  →  xcodebuild archive  →  export .ipa
# ใช้: bash scripts/build_ios_release.sh
# ผลลัพธ์: build-ios/export/ICCCSG APP.ipa  (ลากใส่แอป Transporter แล้วกด Deliver)
set -euo pipefail

TEAM_ID="QFT25UA3MB"   # ICC International Public Company Limited
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

# --- environment ---
export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
# shellcheck disable=SC1091
[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh" && nvm use 20 >/dev/null
export NODE_OPTIONS=--openssl-legacy-provider   # Angular 11 + Node 20
export LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8      # pod install ล้มถ้า locale ไม่ใช่ UTF-8

BRANCH="$(git rev-parse --abbrev-ref HEAD)"
if [ "$BRANCH" != "ios" ]; then
  echo "⚠️  ตอนนี้อยู่ branch '$BRANCH' — iOS ต้อง build จาก branch 'ios'"; exit 1
fi

VERSION="$(sed -n 's/.*<widget[^>]* version="\([^"]*\)".*/\1/p' config.xml | head -1)"
OUT="$ROOT/build-ios"
ARCHIVE="$OUT/SalesTools-$VERSION.xcarchive"
echo "▶ Version $VERSION"

# --- 1. patches (ion2-calendar patch เก่า ล้มได้ ไม่กระทบ iOS build) ---
echo "▶ [1/5] patch-package"
npx patch-package || echo "  (มี patch ที่ apply ไม่ได้ — ตรวจว่าเป็นแค่ ion2-calendar)"

# --- 2. web build ---
echo "▶ [2/5] ng build --prod"
npx ng build --prod

# --- 3. copy into platforms/ios ---
echo "▶ [3/5] cordova prepare ios"
npx cordova prepare ios
node scripts/before_compile_ios.js

# --- 4. archive ---
echo "▶ [4/5] xcodebuild archive"
rm -rf "$ARCHIVE" "$OUT/export"
(cd platforms/ios && xcodebuild \
  -workspace "ICCCSG APP.xcworkspace" -scheme "ICCCSG APP" \
  -configuration Release -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE" -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGN_STYLE=Automatic CODE_SIGN_IDENTITY="Apple Development" \
  -quiet archive)

# --- 5. export .ipa (re-sign ด้วย Apple Distribution) ---
echo "▶ [5/5] export .ipa"
mkdir -p "$OUT"
cat > "$OUT/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>export</string>
<key>teamID</key><string>$TEAM_ID</string>
<key>signingStyle</key><string>automatic</string>
<key>uploadSymbols</key><true/>
</dict></plist>
EOF
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$OUT/export" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" -allowProvisioningUpdates -quiet

echo ""
echo "✅ เสร็จแล้ว: $OUT/export/ICCCSG APP.ipa"
echo "   ลากไฟล์นี้ใส่แอป Transporter แล้วกด Deliver"
open -R "$OUT/export/ICCCSG APP.ipa" 2>/dev/null || true
