#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h}"
APP="$ROOT/dist/Markdown Studio.app"
CONTENTS="$APP/Contents"

cd "$ROOT"
swift build -c release
rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
cp ".build/release/MarkdownStudio" "$CONTENTS/MacOS/MarkdownStudio"
cp "Resources/Info.plist" "$CONTENTS/Info.plist"
cp "Resources/AppIcon-master.png" "$CONTENTS/Resources/AppIcon.png"
codesign --force --deep --sign - "$APP"
echo "$APP"
