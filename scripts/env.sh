# Shared settings. The system setting may point at the Command Line Tools, which cannot build an app.
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD="$ROOT/build"
SIMULATOR="${SIMULATOR:-iPhone 18 Pro}"
mkdir -p "$BUILD"
