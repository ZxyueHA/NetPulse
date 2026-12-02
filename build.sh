#!/usr/bin/env bash
# 编译 Swift 包并组装成可双击运行的 .app（菜单栏应用需要 Info.plist + LSUIElement）。
set -euo pipefail
cd "$(dirname "$0")"

CONFIG="${1:-release}"
APP_NAME="NetPulse"
APP="dist/${APP_NAME}.app"
# UNIVERSAL=1 时同时编 arm64 + x86_64，lipo 成通用二进制（Intel Mac 也能跑）。
UNIVERSAL="${UNIVERSAL:-0}"

echo "==> swift build -c ${CONFIG}"
swift build -c "${CONFIG}" --product "${APP_NAME}"
BIN_DIR="$(swift build -c "${CONFIG}" --show-bin-path)"
BIN="${BIN_DIR}/${APP_NAME}"

if [[ "${UNIVERSAL}" == "1" ]]; then
  echo "==> 编译 x86_64 切片（通用二进制）"
  swift build -c "${CONFIG}" --triple x86_64-apple-macosx13.0 --product "${APP_NAME}"
  INTEL_DIR="$(swift build -c "${CONFIG}" --triple x86_64-apple-macosx13.0 --show-bin-path)"
  BIN_FAT="${BIN_DIR}/${APP_NAME}-universal"
  lipo -create "${BIN}" "${INTEL_DIR}/${APP_NAME}" -output "${BIN_FAT}"
  BIN="${BIN_FAT}"
  lipo -info "${BIN}"
fi

echo "==> 组装 ${APP}"
rm -rf "${APP}"
mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Resources"
cp "${BIN}" "${APP}/Contents/MacOS/${APP_NAME}"
cp Resources/Info.plist "${APP}/Contents/Info.plist"
if [[ -f Resources/AppIcon.icns ]]; then
  cp Resources/AppIcon.icns "${APP}/Contents/Resources/AppIcon.icns"
fi

# 本机自用，ad-hoc 签名即可（登录时启动 / Gatekeeper 都认）
codesign --force --deep --sign - "${APP}" >/dev/null 2>&1 \
  && echo "==> 已 ad-hoc 签名" \
  || echo "==> codesign 失败（不影响本机直接运行）"

echo "==> 完成: $(pwd)/${APP}"
echo "    打开: open \"${APP}\""