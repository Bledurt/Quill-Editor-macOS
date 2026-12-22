#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

configuration=debug
universal=false
for option in "$@"; do
    case "$option" in
        --release) configuration=release ;;
        --universal) universal=true ;;
        --help|-h) echo "Usage: $0 [--release] [--universal]"; exit 0 ;;
        *) echo "Unknown option: $option" >&2; exit 2 ;;
    esac
done
version="${QUILL_VERSION:-0.1.0}"
build_number="${QUILL_BUILD_NUMBER:-1}"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ || ! "$build_number" =~ ^[1-9][0-9]*$ ]]; then
    echo "Use a three-part version and a positive integer build number." >&2
    exit 2
fi

export CLANG_MODULE_CACHE_PATH="$PWD/.build/module-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$CLANG_MODULE_CACHE_PATH"
build_options=(--configuration "$configuration" --disable-sandbox --cache-path .build/cache)
if "$universal"; then build_options+=(--arch arm64 --arch x86_64); fi
swift build "${build_options[@]}"
bin_path="$(swift build "${build_options[@]}" --show-bin-path)"
app="$PWD/dist/Quill Editor.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp LICENSE "$app/Contents/Resources/LICENSE"
cp "$bin_path/Quill-Editor" "$app/Contents/MacOS/.Quill-Editor.new"
mv -f "$app/Contents/MacOS/.Quill-Editor.new" "$app/Contents/MacOS/Quill-Editor"

cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
    <key>CFBundleExecutable</key><string>Quill-Editor</string>
    <key>CFBundleIdentifier</key><string>dev.quilleditor.starter.mac</string>
    <key>CFBundleName</key><string>Quill Editor</string>
    <key>CFBundleDisplayName</key><string>Quill Editor</string>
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

/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" -c "Set :CFBundleVersion $build_number" "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
echo "Built $app"
