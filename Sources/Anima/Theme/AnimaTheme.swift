import AppKit
import SwiftUI

struct AnimaPalette {
    let isDark: Bool

    // Monochrome Pro surfaces (Obsidian / Graphite / Alabaster — zero rainbow neon)
    var surface: Color { isDark ? Color(red: 0.082, green: 0.086, blue: 0.098).opacity(0.84) : Color.white.opacity(0.86) }
    var elevated: Color { isDark ? Color(red: 0.112, green: 0.118, blue: 0.133).opacity(0.92) : Color.white.opacity(0.96) }
    var subtle: Color { isDark ? Color.white.opacity(0.045) : Color.black.opacity(0.036) }
    var soft: Color { isDark ? Color.white.opacity(0.075) : Color.black.opacity(0.055) }
    var hover: Color { isDark ? Color.white.opacity(0.115) : Color.black.opacity(0.085) }
    var selected: Color { isDark ? Color.white.opacity(0.125) : Color.black.opacity(0.085) }

    // Ultra-subtle specular glass rim
    var edge: Color { isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.06) }
    var glassHighlightTop: Color { isDark ? Color.white.opacity(0.11) : Color.white.opacity(0.9) }
    var glassHighlightBottom: Color { isDark ? Color.white.opacity(0.015) : Color.black.opacity(0.04) }
    var accentEdge: Color { isDark ? Color.white.opacity(0.28) : Color.black.opacity(0.22) }

    // Crisp monochrome typography hierarchy
    var ink: Color { isDark ? Color.white.opacity(0.94) : Color(red: 0.08, green: 0.085, blue: 0.10) }
    var body: Color { isDark ? Color.white.opacity(0.76) : Color(red: 0.22, green: 0.23, blue: 0.26) }
    var secondary: Color { isDark ? Color.white.opacity(0.56) : Color(red: 0.40, green: 0.42, blue: 0.46) }
    var muted: Color { isDark ? Color.white.opacity(0.38) : Color(red: 0.54, green: 0.56, blue: 0.60) }

    // Monochrome primary accent (High-contrast white on dark, obsidian on light)
    var solid: Color { isDark ? Color.white.opacity(0.92) : Color(red: 0.10, green: 0.11, blue: 0.13) }
    var onSolid: Color { isDark ? Color(red: 0.07, green: 0.075, blue: 0.09) : Color.white }

    // Restrained semantic dots only
    var positive: Color { isDark ? Color(red: 0.34, green: 0.82, blue: 0.58) : Color(red: 0.10, green: 0.55, blue: 0.36) }
    var caution: Color { isDark ? Color(red: 0.90, green: 0.68, blue: 0.36) : Color(red: 0.72, green: 0.45, blue: 0.08) }
    var danger: Color { isDark ? Color(red: 0.94, green: 0.44, blue: 0.48) : Color(red: 0.78, green: 0.18, blue: 0.24) }
    var dangerSoft: Color { isDark ? Color(red: 0.94, green: 0.36, blue: 0.42).opacity(0.14) : Color(red: 0.99, green: 0.93, blue: 0.94) }
}

/// Minimalist Monochrome Geometric 'A' Brand Mark (matches AppIcon.icns)
struct AnimaLogoMark: View {
    var size: CGFloat = 20
    var isDark: Bool = true

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: isDark
                            ? [Color(white: 0.18), Color(white: 0.09)]
                            : [Color(white: 0.16), Color(white: 0.08)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.16), lineWidth: max(0.5, size * 0.02))
                )
                .shadow(color: Color.black.opacity(isDark ? 0.45 : 0.18), radius: size * 0.22, y: size * 0.08)

            // Crisp architectural 'A' + minimalist frame bar
            Canvas { ctx, canvasSize in
                let w = canvasSize.width
                let h = canvasSize.height
                let strokeW = max(1.4, w * 0.095)

                var chevron = Path()
                chevron.move(to: CGPoint(x: w * 0.29, y: h * 0.73))
                chevron.addLine(to: CGPoint(x: w * 0.50, y: h * 0.26))
                chevron.addLine(to: CGPoint(x: w * 0.71, y: h * 0.73))
                ctx.stroke(
                    chevron,
                    with: .color(Color.white.opacity(0.95)),
                    style: StrokeStyle(lineWidth: strokeW, lineCap: .round, lineJoin: .round)
                )

                var bar = Path()
                bar.move(to: CGPoint(x: w * 0.41, y: h * 0.58))
                bar.addLine(to: CGPoint(x: w * 0.59, y: h * 0.58))
                ctx.stroke(
                    bar,
                    with: .color(Color.white.opacity(0.50)),
                    style: StrokeStyle(lineWidth: max(1.2, w * 0.075), lineCap: .round)
                )
            }
        }
        .frame(width: size, height: size)
    }
}

struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

struct TransparentTitlebarConfigurator: NSViewRepresentable {
    var topBarHeight: CGFloat = 44

    func makeCoordinator() -> Coordinator {
        Coordinator(topBarHeight: topBarHeight)
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window {
                context.coordinator.attach(to: window)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            if let window = nsView.window {
                context.coordinator.attach(to: window)
            }
        }
    }

    final class Coordinator: NSObject {
        let topBarHeight: CGFloat
        private weak var attachedWindow: NSWindow?
        private var observers: [NSObjectProtocol] = []

        init(topBarHeight: CGFloat) {
            self.topBarHeight = topBarHeight
        }

        deinit {
            for obs in observers {
                NotificationCenter.default.removeObserver(obs)
            }
        }

        func attach(to window: NSWindow) {
            if attachedWindow !== window {
                for obs in observers { NotificationCenter.default.removeObserver(obs) }
                observers.removeAll()
                attachedWindow = window

                window.titleVisibility = .hidden
                window.titlebarAppearsTransparent = true
                window.styleMask.insert(.fullSizeContentView)
                // Titlebar dragging is handled by WindowTitlebarDragArea; keep false so split handles & graph panning never fight window dragging
                window.isMovableByWindowBackground = false
                window.backgroundColor = .clear
                window.isOpaque = false
                window.toolbar = nil
                if #available(macOS 11.0, *) {
                    window.titlebarSeparatorStyle = .none
                }

                let names: [Notification.Name] = [
                    NSWindow.didResizeNotification,
                    NSWindow.didEndLiveResizeNotification,
                    NSWindow.didExitFullScreenNotification,
                    NSWindow.didBecomeKeyNotification
                ]
                for name in names {
                    let obs = NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self, weak window] _ in
                        guard let self, let window else { return }
                        self.alignTrafficLights(in: window)
                    }
                    observers.append(obs)
                }
            }
            alignTrafficLights(in: window)
        }

        func alignTrafficLights(in window: NSWindow) {
            guard !window.styleMask.contains(.fullScreen) else { return }
            guard let closeBtn = window.standardWindowButton(.closeButton),
                  let minBtn = window.standardWindowButton(.miniaturizeButton),
                  let zoomBtn = window.standardWindowButton(.zoomButton),
                  let titlebarView = closeBtn.superview else { return }

            // Expand titlebar container cleanly to match topBarHeight (44pt) so traffic lights center perfectly on the bar midline
            if let container = titlebarView.superview {
                var cFrame = container.frame
                let delta = topBarHeight - cFrame.height
                if abs(delta) > 0.5 {
                    cFrame.size.height = topBarHeight
                    cFrame.origin.y -= delta
                    container.frame = cFrame
                    titlebarView.frame = container.bounds
                }
            }

            let btnH = closeBtn.frame.height
            let targetY = floor((titlebarView.bounds.height - btnH) / 2.0)
            let startX: CGFloat = 15
            let spacing: CGFloat = 20

            for (idx, btn) in [closeBtn, minBtn, zoomBtn].enumerated() {
                var f = btn.frame
                f.origin.x = startX + CGFloat(idx) * spacing
                f.origin.y = targetY
                btn.frame = f
            }
        }
    }
}

/// Native macOS titlebar blank-area handler:
/// - Single drag moves the window smoothly.
/// - Double-click zooms / fills the screen visibleFrame (maximizes to fill desktop while keeping menu bar & Dock, NOT fullscreen Space),
///   and double-clicking again restores the previous window frame.
struct WindowTitlebarDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> TitlebarInteractionNSView {
        TitlebarInteractionNSView()
    }

    func updateNSView(_ nsView: TitlebarInteractionNSView, context: Context) {}

    final class TitlebarInteractionNSView: NSView {
        private var savedNormalFrame: NSRect?

        override var mouseDownCanMoveWindow: Bool { false }

        override func mouseDown(with event: NSEvent) {
            guard let window = self.window else { return }
            if event.clickCount == 2 {
                toggleFillScreen(window: window)
            } else if event.clickCount == 1 {
                window.performDrag(with: event)
            }
        }

        private func toggleFillScreen(window: NSWindow) {
            guard !window.styleMask.contains(.fullScreen) else { return }
            guard let screen = window.screen ?? NSScreen.main else {
                window.performZoom(nil)
                return
            }
            let visible = screen.visibleFrame
            let cur = window.frame
            let isAlreadyFilled =
                abs(cur.width - visible.width) <= 8 &&
                abs(cur.height - visible.height) <= 8 &&
                abs(cur.origin.x - visible.origin.x) <= 8 &&
                abs(cur.origin.y - visible.origin.y) <= 8

            if isAlreadyFilled {
                let target: NSRect
                if let saved = savedNormalFrame,
                   saved.width < visible.width - 12 || saved.height < visible.height - 12 {
                    target = saved
                } else {
                    let w = min(1440, visible.width * 0.84)
                    let h = min(860, visible.height * 0.84)
                    target = NSRect(
                        x: visible.origin.x + (visible.width - w) / 2,
                        y: visible.origin.y + (visible.height - h) / 2,
                        width: w,
                        height: h
                    )
                }
                window.setFrame(target, display: true, animate: true)
            } else {
                savedNormalFrame = cur
                window.setFrame(visible, display: true, animate: true)
            }
        }
    }
}

/// Clean Matte Monochrome Canvas (Zero flashy rainbow aurora)
struct NexusAuroraBackground: View {
    let isDark: Bool

    var body: some View {
        ZStack {
            VisualEffectView(
                material: isDark ? .underWindowBackground : .windowBackground,
                blendingMode: .behindWindow
            )
            LinearGradient(
                colors: isDark
                    ? [
                        Color(red: 0.055, green: 0.058, blue: 0.068).opacity(0.94),
                        Color(red: 0.045, green: 0.047, blue: 0.056).opacity(0.96)
                    ]
                    : [
                        Color(red: 0.955, green: 0.958, blue: 0.966).opacity(0.94),
                        Color(red: 0.935, green: 0.940, blue: 0.950).opacity(0.96)
                    ],
                startPoint: .top,
                endPoint: .bottom
            )
            // Very faint neutral zenith light falloff (architectural studio lighting)
            RadialGradient(
                colors: [Color.white.opacity(isDark ? 0.035 : 0.45), .clear],
                center: UnitPoint(x: 0.5, y: 0.0),
                startRadius: 20,
                endRadius: 640
            )
        }
        .ignoresSafeArea()
    }
}

struct AnimaCardModifier: ViewModifier {
    let palette: AnimaPalette
    var cornerRadius: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    VisualEffectView(
                        material: palette.isDark ? .popover : .sheet,
                        blendingMode: .withinWindow
                    )
                    palette.surface
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [palette.glassHighlightTop, .clear, palette.glassHighlightBottom],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.5
                    )
            )
            .shadow(color: Color.black.opacity(palette.isDark ? 0.34 : 0.07), radius: 16, x: 0, y: 6)
    }
}

struct AnimaInnerCardModifier: ViewModifier {
    let palette: AnimaPalette
    var selected: Bool = false
    var cornerRadius: CGFloat = 12

    func body(content: Content) -> some View {
        content
            .background(palette.elevated)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        selected ? palette.accentEdge : palette.glassHighlightTop.opacity(0.45),
                        lineWidth: selected ? 0.85 : 0.45
                    )
            )
            .shadow(
                color: Color.black.opacity(palette.isDark ? (selected ? 0.38 : 0.26) : 0.06),
                radius: selected ? 14 : 9,
                x: 0,
                y: selected ? 4 : 3
            )
    }
}

extension View {
    func animaCard(_ palette: AnimaPalette, cornerRadius: CGFloat = 14) -> some View {
        modifier(AnimaCardModifier(palette: palette, cornerRadius: cornerRadius))
    }

    func animaInnerCard(_ palette: AnimaPalette, selected: Bool = false, cornerRadius: CGFloat = 12) -> some View {
        modifier(AnimaInnerCardModifier(palette: palette, selected: selected, cornerRadius: cornerRadius))
    }
}
