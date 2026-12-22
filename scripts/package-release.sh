#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    echo "Usage: $0 [version] [build-number]"
    exit 0
fi
version="${1:-0.1.0}"
build_number="${2:-1}"
if [[ $# -gt 2 || ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ || ! "$build_number" =~ ^[1-9][0-9]*$ ]]; then
    echo "Usage: $0 [version, e.g. 0.1.0] [positive integer build-number]" >&2
    exit 2
fi

QUILL_VERSION="$version" QUILL_BUILD_NUMBER="$build_number" ./scripts/build-app.sh --release --universal
app="$PWD/dist/Quill Editor.app"
lipo "$app/Contents/MacOS/Quill-Editor" -verify_arch arm64 x86_64
archive_name="Quill-Editor-macOS-$version-build-$build_number-universal.zip"
archive="$PWD/dist/$archive_name"
temporary_archive="$(mktemp "$PWD/dist/.quill-release.XXXXXX")"
trap 'rm -f "$temporary_archive"' EXIT
ditto -c -k --sequesterRsrc --keepParent "$app" "$temporary_archive"
unzip -tq "$temporary_archive" > /dev/null
mv -f "$temporary_archive" "$archive"
(
    cd dist
    shasum -a 256 "$archive_name" > "$archive_name.sha256"
)
echo "Packaged $archive"
echo "Checksum $archive.sha256"
