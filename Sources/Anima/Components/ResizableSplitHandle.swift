import AppKit
import SwiftUI

/// Native AppKit split-handle NSView:
/// Uses AppKit's native `resetCursorRects` + `NSTrackingArea` + `mouseDown/mouseDragged/mouseUp`
/// so the resize cursor NEVER flickers and dragging ALWAYS responds across 100% of the gap width/height.
private struct NativeSplitDragOverlay: NSViewRepresentable {
    let isVertical: Bool
    let invertDelta: Bool
    let range: ClosedRange<Double>
    let defaultValue: Double
    @Binding var value: Double
    @Binding var isHovered: Bool
    @Binding var isDragging: Bool

    func makeNSView(context: Context) -> SplitDragNSView {
        let view = SplitDragNSView()
        sync(view)
        return view
    }

    func updateNSView(_ nsView: SplitDragNSView, context: Context) {
        sync(nsView)
    }

    private func sync(_ view: SplitDragNSView) {
        let orientationChanged = view.isVertical != isVertical
        view.isVertical = isVertical
        view.invertDelta = invertDelta
        view.range = range
        view.defaultValue = defaultValue
        view.getValue = { value }
        view.setValue = { next in value = next }
        view.setHovered = { hovered in
            if isHovered != hovered { isHovered = hovered }
        }
        view.setDragging = { dragging in
            if isDragging != dragging { isDragging = dragging }
        }
        if orientationChanged {
            view.window?.invalidateCursorRects(for: view)
        }
    }

    final class SplitDragNSView: NSView {
        var isVertical: Bool = true
        var invertDelta: Bool = false
        var range: ClosedRange<Double> = 180...600
        var defaultValue: Double = 244
        var getValue: (() -> Double)?
        var setValue: ((Double) -> Void)?
        var setHovered: ((Bool) -> Void)?
        var setDragging: ((Bool) -> Void)?

        private var trackingArea: NSTrackingArea?
        private var dragStartScreenPoint: NSPoint?
        private var dragStartValue: Double = 0

        override var mouseDownCanMoveWindow: Bool { false }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() {
            discardCursorRects()
            let cursor: NSCursor = isVertical ? .resizeLeftRight : .resizeUpDown
            addCursorRect(bounds, cursor: cursor)
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let existing = trackingArea {
                removeTrackingArea(existing)
            }
            let area = NSTrackingArea(
                rect: bounds,
                options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect, .cursorUpdate],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            trackingArea = area
            window?.invalidateCursorRects(for: self)
        }

        override func cursorUpdate(with event: NSEvent) {
            (isVertical ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown).set()
        }

        override func mouseEntered(with event: NSEvent) {
            (isVertical ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown).set()
            setHovered?(true)
        }

        override func mouseExited(with event: NSEvent) {
            if dragStartScreenPoint == nil {
                setHovered?(false)
            }
        }

        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 {
                dragStartScreenPoint = nil
                setDragging?(false)
                withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) {
                    setValue?(defaultValue)
                }
                return
            }
            dragStartScreenPoint = NSEvent.mouseLocation
            dragStartValue = getValue?() ?? defaultValue
            setDragging?(true)
            (isVertical ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown).set()
        }

        override func mouseDragged(with event: NSEvent) {
            guard let startPt = dragStartScreenPoint else { return }
            let curPt = NSEvent.mouseLocation
            // AppKit screen coordinates: +X is right, +Y is UP (so dragging down means curPt.y < startPt.y)
            let rawDelta: Double
            if isVertical {
                rawDelta = Double(curPt.x - startPt.x)
            } else {
                // Moving mouse down = positive downward delta in SwiftUI layout
                rawDelta = Double(startPt.y - curPt.y)
            }
            let delta = invertDelta ? -rawDelta : rawDelta
            let clamped = min(range.upperBound, max(range.lowerBound, dragStartValue + delta))
            setValue?(clamped)
            (isVertical ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown).set()
        }

        override func mouseUp(with event: NSEvent) {
            dragStartScreenPoint = nil
            setDragging?(false)
            let localPt = convert(event.locationInWindow, from: nil)
            let stillInside = bounds.contains(localPt)
            setHovered?(stillInside)
            if stillInside {
                (isVertical ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown).set()
            } else {
                NSCursor.arrow.set()
            }
        }
    }
}

/// Nexus-style native vertical split handle (full 8pt gap is 100% interactive with zero cursor flicker).
struct VerticalSplitHandle: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let defaultValue: Double
    var invertDelta: Bool = false
    let palette: AnimaPalette

    @State private var isHovered: Bool = false
    @State private var isDragging: Bool = false

    var body: some View {
        ZStack {
            Capsule()
                .fill(
                    isDragging
                        ? palette.ink.opacity(0.62)
                        : (isHovered ? palette.ink.opacity(0.32) : Color.clear)
                )
                .frame(width: isDragging ? 2.5 : 2.0)
                .padding(.vertical, 10)
                .animation(.easeOut(duration: 0.12), value: isHovered)
                .animation(.easeOut(duration: 0.08), value: isDragging)
                .allowsHitTesting(false)

            NativeSplitDragOverlay(
                isVertical: true,
                invertDelta: invertDelta,
                range: range,
                defaultValue: defaultValue,
                value: $value,
                isHovered: $isHovered,
                isDragging: $isDragging
            )
        }
        .frame(width: 8)
        .frame(maxHeight: .infinity)
    }
}

/// Nexus-style native horizontal split handle (full 10pt gap is 100% interactive with zero cursor flicker).
struct HorizontalSplitHandle: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let defaultValue: Double
    var invertDelta: Bool = false
    let palette: AnimaPalette

    @State private var isHovered: Bool = false
    @State private var isDragging: Bool = false

    var body: some View {
        ZStack {
            Capsule()
                .fill(
                    isDragging
                        ? palette.ink.opacity(0.62)
                        : (isHovered ? palette.ink.opacity(0.32) : palette.edge.opacity(0.55))
                )
                .frame(height: isDragging ? 2.5 : (isHovered ? 2.0 : 0.75))
                .padding(.horizontal, isHovered || isDragging ? 4 : 14)
                .animation(.easeOut(duration: 0.12), value: isHovered)
                .animation(.easeOut(duration: 0.08), value: isDragging)
                .allowsHitTesting(false)

            NativeSplitDragOverlay(
                isVertical: false,
                invertDelta: invertDelta,
                range: range,
                defaultValue: defaultValue,
                value: $value,
                isHovered: $isHovered,
                isDragging: $isDragging
            )
        }
        .frame(height: 10)
        .frame(maxWidth: .infinity)
    }
}
