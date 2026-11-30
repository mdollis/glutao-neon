#!/bin/zsh
# Compila o Glutão Neon e empacota como .app (só precisa das Command Line Tools).
set -euo pipefail
cd "$(dirname "$0")"
APP="build/Glutao Neon.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -swift-version 5 -target arm64-apple-macos14.0 \
  Sources/*.swift -o "$APP/Contents/MacOS/GlutaoNeon"

cp Icon/AppIcon.icns "$APP/Contents/Resources/"
cp -R Resources/NotoEmoji "$APP/Contents/Resources/"
# Créditos e licença, mostrados em "Sobre o Glutão Neon"
textutil -cat rtf -format txt -inputencoding UTF-8 Resources/NotoEmoji/NOTICE.txt Resources/NotoEmoji/LICENSE.txt -output "$APP/Contents/Resources/Credits.rtf"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Glutão Neon</string>
  <key>CFBundleDisplayName</key><string>Glutão Neon</string>
  <key>CFBundleExecutable</key><string>GlutaoNeon</string>
  <key>CFBundleIdentifier</key><string>local.glutao-neon.appstore</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.arcade-games</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>CFBundleDevelopmentRegion</key><string>pt-BR</string>
  <key>CFBundleLocalizations</key><array><string>pt-BR</string></array>
  <key>ITSAppUsesNonExemptEncryption</key><false/>
  <key>NSHumanReadableCopyright</key><string>© 2026 Marcos Dollis</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST

codesign --force --sign - --entitlements GlutaoNeon.entitlements "$APP"
echo "OK: $APP"
