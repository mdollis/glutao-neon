#!/bin/zsh
# Gera as capturas da loja em Loja/capturas (em um app temporário com ID próprio).
set -euo pipefail
cd "$(dirname "$0")/.."
T=$(mktemp -d); X="$T/C.app/Contents"; mkdir -p "$X/MacOS" "$X/Resources" Loja/capturas
cp -R Resources/NotoEmoji "$X/Resources/"
echo '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>local.glutao-neon.capturas</string><key>CFBundleExecutable</key><string>C</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>' > "$X/Info.plist"
cp tools/capturas.swift "$T/main.swift"
swiftc -O -swift-version 5 -target arm64-apple-macos14.0 "$T/main.swift" Sources/{Maze,Gamepad,Graphics,GameScene,Audio}.swift -o "$X/MacOS/C"
"$X/MacOS/C" "$PWD/Loja/capturas"
rm -r "$T"
