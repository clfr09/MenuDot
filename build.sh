#!/bin/zsh
# Build MenuDot.app, run tests, install to ~/Applications.
set -e
cd "${0:A:h}"
swiftc -O Tiers.swift Tracked.swift tests/main.swift -o .test
./.test
rm .test
APP=build/MenuDot.app
rm -rf build && mkdir -p $APP/Contents/MacOS
swiftc -Osize -Xlinker -dead_strip Tiers.swift Tracked.swift Assertion.swift Model.swift Views.swift main.swift -o $APP/Contents/MacOS/MenuDot
strip -x $APP/Contents/MacOS/MenuDot
cat > $APP/Contents/Info.plist <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.glebo.MenuDot</string>
<key>CFBundleName</key><string>MenuDot</string>
<key>CFBundleExecutable</key><string>MenuDot</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>2.0</string>
<key>LSMinimumSystemVersion</key><string>27.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PL
codesign -s - --force $APP
pkill -x MenuDot || true
rm -rf ~/Applications/MenuDot.app && mkdir -p ~/Applications && cp -R $APP ~/Applications/
echo "installed ~/Applications/MenuDot.app"
