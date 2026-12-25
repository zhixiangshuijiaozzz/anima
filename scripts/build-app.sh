#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Anima"
APP_BUNDLE="$ROOT_DIR/dist/${APP_NAME}.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RES_DIR="$CONTENTS/Resources"

echo "[Anima] 正在编译 Release 原生 SwiftUI 应用..."
cd "$ROOT_DIR"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/${APP_NAME}"
if [[ ! -f "$BIN_PATH" ]]; then
  echo "未找到编译产物：$BIN_PATH" >&2
  exit 1
fi

echo "[Anima] 正在生成极简单色几何 A 图标 (AppIcon.icns)..."
ICON_TMP="$(mktemp -d)"
ICONSET="$ICON_TMP/AppIcon.iconset"
mkdir -p "$ICONSET"

swift - "$ICONSET" <<'SWIFT'
import AppKit
import Foundation

let iconsetPath = CommandLine.arguments[1]

func renderIcon(size: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    let s = CGFloat(size)

    // Matte obsidian monochrome squircle (Zero neon / rainbow gradients)
    let inset = s * 0.08
    let bgRect = rect.insetBy(dx: inset, dy: inset)
    let bgPath = NSBezierPath(roundedRect: bgRect, xRadius: s * 0.225, yRadius: s * 0.225)

    let grad = NSGradient(colors: [
        NSColor(calibratedWhite: 0.145, alpha: 1.0),
        NSColor(calibratedWhite: 0.075, alpha: 1.0)
    ])!
    grad.draw(in: bgPath, angle: -90)

    // Hairline silver top rim
    NSColor.white.withAlphaComponent(0.14).setStroke()
    bgPath.lineWidth = max(1, s * 0.012)
    bgPath.stroke()

    // Crisp monochrome geometric 'A' monogram (architectural precision)
    let strokeW = max(1.6, s * 0.078)
    let topY = s * 0.72
    let botY = s * 0.28
    let leftX = s * 0.30
    let rightX = s * 0.70
    let midX = s * 0.50

    let chevron = NSBezierPath()
    chevron.move(to: NSPoint(x: leftX, y: botY))
    chevron.line(to: NSPoint(x: midX, y: topY))
    chevron.line(to: NSPoint(x: rightX, y: botY))
    chevron.lineWidth = strokeW
    chevron.lineCapStyle = .round
    chevron.lineJoinStyle = .round
    NSColor.white.withAlphaComponent(0.96).setStroke()
    chevron.stroke()

    // Minimalist horizontal frame bar inside the 'A'
    let barY = s * 0.42
    let bar = NSBezierPath()
    bar.move(to: NSPoint(x: s * 0.415, y: barY))
    bar.line(to: NSPoint(x: s * 0.585, y: barY))
    bar.lineWidth = max(1.4, s * 0.062)
    bar.lineCapStyle = .round
    NSColor.white.withAlphaComponent(0.55).setStroke()
    bar.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let specs: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png")
]

for (px, name) in specs {
    let data = renderIcon(size: px)
    try data.write(to: URL(fileURLWithPath: "\(iconsetPath)/\(name)"))
}
SWIFT

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

if command -v iconutil >/dev/null 2>&1; then
  iconutil -c icns "$ICONSET" -o "$RES_DIR/AppIcon.icns"
fi
rm -rf "$ICON_TMP"

cat > "$CONTENTS/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>Anima</string>
    <key>CFBundleExecutable</key>
    <string>Anima</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.anima.studio</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Anima</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSMicrophoneUsageDescription</key>
    <string>Anima 需要访问麦克风以启用 Apple 语音控制与 AI 导演台语音对话。</string>
    <key>NSSpeechRecognitionUsageDescription</key>
    <string>Anima 使用 Apple 原生语音识别将您的口述内容实时转为指令或漫剧创意。</string>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$APP_BUNDLE" 2>/dev/null || true
echo "[Anima] 打包完成：$APP_BUNDLE"
