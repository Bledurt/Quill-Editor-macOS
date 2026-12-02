#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

export CLANG_MODULE_CACHE_PATH="$PWD/.build/module-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$CLANG_MODULE_CACHE_PATH"
swift build --disable-sandbox --cache-path .build/cache
bin_path="$(swift build --disable-sandbox --cache-path .build/cache --show-bin-path)"
app="$PWD/dist/Quill-Editor-Starter.app"
mkdir -p "$app/Contents/MacOS"
cp "$bin_path/Quill-Editor-Starter" "$app/Contents/MacOS/.Quill-Editor-Starter.new"
mv -f "$app/Contents/MacOS/.Quill-Editor-Starter.new" "$app/Contents/MacOS/Quill-Editor-Starter"

cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
    <key>CFBundleExecutable</key><string>Quill-Editor-Starter</string>
    <key>CFBundleIdentifier</key><string>dev.quilleditor.starter.mac</string>
    <key>CFBundleName</key><string>Quill-Editor Starter</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>CFBundleDocumentTypes</key><array><dict>
        <key>CFBundleTypeName</key><string>Markdown document</string>
        <key>CFBundleTypeRole</key><string>Editor</string>
        <key>LSHandlerRank</key><string>Alternate</string>
        <key>LSItemContentTypes</key><array><string>net.daringfireball.markdown</string><string>public.plain-text</string></array>
    </dict></array>
    <key>UTImportedTypeDeclarations</key><array><dict>
        <key>UTTypeIdentifier</key><string>net.daringfireball.markdown</string>
        <key>UTTypeDescription</key><string>Markdown document</string>
        <key>UTTypeConformsTo</key><array><string>public.plain-text</string></array>
        <key>UTTypeTagSpecification</key><dict>
            <key>public.filename-extension</key><array><string>md</string><string>markdown</string></array>
            <key>public.mime-type</key><string>text/markdown</string>
        </dict>
    </dict></array>
</dict></plist>
PLIST

codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
echo "Built $app"
