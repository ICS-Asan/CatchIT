#!/bin/bash
# Catch IT용 dmg 빌더.
# Unix symlink 대신 진짜 macOS Finder alias로 Applications 단축 생성.

set -e

# 기본 경로는 저장소 기준 상대 경로 (어느 맥에서 클론해도 동작).
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

APP_PATH="${1:-$REPO_ROOT/CatchIT/build/Build/Products/Release/CatchIT.app}"
DMG_OUT="${2:-$REPO_ROOT/dist/CatchIT.dmg}"
BG_PATH="${3:-$SCRIPT_DIR/background.png}"

if [ ! -d "$APP_PATH" ]; then
    echo "CatchIT.app을 찾을 수 없음: $APP_PATH" >&2
    echo "Release 빌드 후 다시 실행하거나 첫 번째 인자로 .app 경로를 넘겨주세요." >&2
    exit 1
fi
mkdir -p "$(dirname "$DMG_OUT")"

VOL_NAME="Catch IT"
STAGE=$(mktemp -d)
TEMP_DMG=$(mktemp -d)/CatchIT-rw.dmg

cleanup() {
    if [ -d "/Volumes/$VOL_NAME" ]; then
        hdiutil detach "/Volumes/$VOL_NAME" -quiet 2>/dev/null || true
    fi
    rm -rf "$STAGE"
    rm -f "$TEMP_DMG"
}
trap cleanup EXIT

echo "[0/5] 기존 'Catch IT' 마운트 정리"
for vol in /Volumes/Catch\ IT*; do
    if [ -d "$vol" ]; then
        hdiutil detach "$vol" -force -quiet 2>/dev/null || true
    fi
done
sleep 1

echo "[1/5] stage 준비"
cp -R "$APP_PATH" "$STAGE/"
mkdir -p "$STAGE/.background"
cp "$BG_PATH" "$STAGE/.background/background.png"
# macOS Finder가 hidden 표시 모드여도 강제로 숨기도록 finder visibility flag 적용.
chflags hidden "$STAGE/.background"

echo "[2/5] read-write dmg 생성"
rm -f "$TEMP_DMG"
hdiutil create -volname "$VOL_NAME" -srcfolder "$STAGE" -format UDRW -ov "$TEMP_DMG" >/dev/null

echo "[3/5] 마운트 + Finder alias 생성 + view options 설정"
hdiutil attach "$TEMP_DMG" -nobrowse -quiet
sleep 1
# 마운트 후에도 .background hidden 재확인.
chflags hidden "/Volumes/$VOL_NAME/.background" 2>/dev/null || true

osascript <<EOF
tell application "Finder"
    tell disk "$VOL_NAME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {200, 120, 800, 520}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 128
        set background picture of viewOptions to file ".background:background.png"
        make new alias file at container window to POSIX file "/Applications" with properties {name:"Applications"}
        delay 0.5
        set position of item "CatchIT.app" of container window to {150, 200}
        set position of item "Applications" of container window to {450, 200}
        update without registering applications
        delay 0.5
        close
    end tell
end tell
EOF

sync
sleep 1

echo "[3.5/5] Applications alias에 시스템 폴더 아이콘 명시 부여"
SYSTEM_APPS_ICON="/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/ApplicationsFolderIcon.icns"
if [ -f "$SYSTEM_APPS_ICON" ]; then
    swift "$SCRIPT_DIR/set-alias-icon.swift" "$SYSTEM_APPS_ICON" "/Volumes/$VOL_NAME/Applications" || \
        echo "  (아이콘 설정 실패 — alias는 정상 동작하지만 시각 표시는 시스템 기본)"
    sync
    sleep 1
fi

echo "[4/5] 마운트 해제"
hdiutil detach "/Volumes/$VOL_NAME" -quiet

echo "[5/5] 압축 UDZO 변환 → $DMG_OUT"
rm -f "$DMG_OUT"
hdiutil convert "$TEMP_DMG" -format UDZO -imagekey zlib-level=9 -o "$DMG_OUT" >/dev/null

ls -lh "$DMG_OUT"
echo "완료."
