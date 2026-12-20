#!/usr/bin/env bash
set -euo pipefail

# Android 匯出輔助腳本（需於本機桌機或具備 Export Templates + JDK 17 + Android SDK 的環境執行）
# 用法：
#   ./scripts/tools/export_android.sh debug   # 匯出測試用 APK
#   ./scripts/tools/export_android.sh release # 匯出上架用 AAB（需先於 Godot 設定好 export_presets.cfg 與本機簽章金鑰）

MODE="${1:-debug}"
GODOT_BIN="${GODOT_BIN:-godot}"
OUT_DIR="export/android"

if ! command -v "$GODOT_BIN" >/dev/null 2>&1; then
  echo "錯誤：找不到 Godot 執行檔（請設定 GODOT_BIN 或將 godot 加入 PATH）。" >&2
  exit 1
fi

if [[ ! -f "export_presets.cfg" ]]; then
  echo "錯誤：尚未建立 export_presets.cfg。" >&2
  echo "請先在 Godot 編輯器開啟 Project -> Export... -> 新增 Android 預設集（不要將金鑰密碼提交至 Git）。" >&2
  exit 1
fi

mkdir -p "$OUT_DIR"

case "$MODE" in
  debug)
    echo "正在匯出 Android Debug APK..."
    "$GODOT_BIN" --headless --path . --export-debug "Android" "$OUT_DIR/townmaker-debug.apk"
    echo "完成：$OUT_DIR/townmaker-debug.apk"
    ;;
  release)
    echo "正在匯出 Android Release AAB..."
    "$GODOT_BIN" --headless --path . --export-release "Android" "$OUT_DIR/townmaker-release.aab"
    echo "完成：$OUT_DIR/townmaker-release.aab"
    ;;
  *)
    echo "用法：$0 [debug|release]" >&2
    exit 1
    ;;
esac
