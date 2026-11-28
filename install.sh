#!/bin/zsh
# Build differ in release mode and install it as ~/Applications/differ.app (plus the `differ` command).
set -euo pipefail
root=${0:A:h}
app=~/Applications/differ.app
command_link=~/dev/bin/differ

xcrun swift build --package-path $root -c release -q
rm -rf $app && mkdir -p $app/Contents/MacOS
cp $root/.build/release/differ $app/Contents/MacOS/differ
cat > $app/Contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>differ</string>
  <key>CFBundleIdentifier</key><string>com.pannous.differ.app</string>
  <key>CFBundleExecutable</key><string>differ</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
ln -sf $app/Contents/MacOS/differ $command_link
print "installed $app and $command_link"
