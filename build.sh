#!/bin/bash
set -e

# 用法: bash build.sh [--install]
#   不带参数: 只在仓库里生成 GLMUsageBar.app
#   --install: 打包后复制到 /Applications（可用 INSTALL_DIR 覆盖）并重新启动 App
APP_NAME="GLMUsageBar"
BUILD_DIR=".build/release"
APP_BUNDLE="${APP_NAME}.app"
ICON="Resources/AppIcon.icns"
INSTALL_DIR="${INSTALL_DIR:-/Applications}"

INSTALL=0
for arg in "$@"; do
    case "${arg}" in
        --install) INSTALL=1 ;;
        -h|--help) echo "Usage: bash build.sh [--install]"; exit 0 ;;
        *) echo "Unknown option: ${arg}" >&2; echo "Usage: bash build.sh [--install]" >&2; exit 1 ;;
    esac
done

if [ ! -f "${ICON}" ]; then
    echo "Missing ${ICON} — generate it with: python3 scripts/make-icon.py" >&2
    exit 1
fi

echo "Building ${APP_NAME}..."
swift build -c release

echo "Creating app bundle..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources"

cp "${BUILD_DIR}/${APP_NAME}" "${APP_BUNDLE}/Contents/MacOS/"
cp "${ICON}" "${APP_BUNDLE}/Contents/Resources/"

cat > "${APP_BUNDLE}/Contents/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>GLMUsageBar</string>
    <key>CFBundleIdentifier</key>
    <string>com.glm.usagebar</string>
    <key>CFBundleName</key>
    <string>GLM Usage Bar</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleVersion</key>
    <string>1.0.0</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

echo "Done! App bundle: ${APP_BUNDLE}"

if [ "${INSTALL}" -eq 1 ]; then
    if pgrep -x "${APP_NAME}" >/dev/null; then
        echo "Quitting running ${APP_NAME}..."
        pkill -x "${APP_NAME}" || true
        for _ in $(seq 1 20); do pgrep -x "${APP_NAME}" >/dev/null || break; sleep 0.1; done
    fi
    echo "Installing to ${INSTALL_DIR}..."
    rm -rf "${INSTALL_DIR}/${APP_BUNDLE}"
    ditto "${APP_BUNDLE}" "${INSTALL_DIR}/${APP_BUNDLE}"
    open "${INSTALL_DIR}/${APP_BUNDLE}"
    echo "Installed and launched: ${INSTALL_DIR}/${APP_BUNDLE}"
    echo "Note: 如果开着「开机自启」，请在 App 设置里关一次再开，让登录项指向新位置。"
else
    echo "Run with: open ${APP_BUNDLE}"
fi
