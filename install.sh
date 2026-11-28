#!/bin/zsh
# Build differ in release mode and install it as ~/Applications/differ.app (plus the `differ` command).
set -euo pipefail
root=${0:A:h}
app=~/Applications/differ.app
command_link=~/dev/bin/differ

iconset=$root/.build/differ.iconset
icon_sizes=(16 32 128 256 512)

xcrun swift build --package-path $root -c release -q
rm -rf $app $iconset && mkdir -p $app/Contents/MacOS $app/Contents/Resources $iconset
cp $root/.build/release/differ $app/Contents/MacOS/differ

xcrun swift $root/tools/icon.swift $iconset/icon_512x512@2x.png
for size in $icon_sizes; do
  sips -z $size $size $iconset/icon_512x512@2x.png --out $iconset/icon_${size}x${size}.png >/dev/null
  (( size < 512 )) && sips -z $((size * 2)) $((size * 2)) $iconset/icon_512x512@2x.png --out $iconset/icon_${size}x${size}@2x.png >/dev/null
done
iconutil -c icns $iconset -o $app/Contents/Resources/differ.icns
cat > $app/Contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>differ</string>
  <key>CFBundleIdentifier</key><string>com.pannous.differ.app</string>
  <key>CFBundleExecutable</key><string>differ</string>
  <key>CFBundleIconFile</key><string>differ</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
ln -sf $app/Contents/MacOS/differ $command_link
print "installed $app and $command_link"
