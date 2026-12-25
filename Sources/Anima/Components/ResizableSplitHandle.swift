import AppKit
import SwiftUI

/// Seamless monochrome vertical divider (drag left/right to resize adjacent panes).
/// Double-click resets to default size. Uses `.global` drag space so resizing never jitters.
struct VerticalSplitHandle: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let defaultValue: Double
    /// Set `invertDelta = true` when dragging the left edge of a right-anchored pane (e.g. Director panel).
    var invertDelta: Bool = false
    let palette: AnimaPalette

    @State private var isHovered: Bool = false
    @State private var isDragging: Bool = false
    @State private var startValue: Double? = nil

    var body: some View {
        ZStack {
            Color.clear
            Capsule()
                .fill(isDragging ? palette.ink.opacity(0.65) : (isHovered ? palette.secondary.opacity(0.55) : Color.clear))
                .frame(width: isDragging ? 3.5 : 3, height: isDragging ? 48 : 34)
                .animation(.easeOut(duration: 0.14), value: isHovered)
                .animation(.easeOut(duration: 0.12), value: isDragging)
        }
        .frame(width: 10)
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering != isHovered {
                isHovered = hovering
                if hovering {
                    NSCursor.resizeLeftRight.push()
                } else {
                    NSCursor.pop()
                }
            }
        }
        .onTapGesture(count: 2) {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                value = defaultValue
            }
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { drag in
                    if startValue == nil {
                        startValue = value
                        isDragging = true
                    }
                    let delta = invertDelta ? -drag.translation.width : drag.translation.width
                    let next = (startValue ?? value) + delta
                    value = min(range.upperBound, max(range.lowerBound, next))
                }
                .onEnded { _ in
                    startValue = nil
                    isDragging = false
                }
        )
        .onDisappear {
            if isHovered {
                isHovered = false
                NSCursor.pop()
            }
        }
    }
}

/// Seamless monochrome horizontal divider (drag up/down to resize stacked panes).
/// Double-click resets to default height.
struct HorizontalSplitHandle: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let defaultValue: Double
    /// Set `invertDelta = true` when dragging the top edge of a bottom-anchored pane (e.g. composer).
    var invertDelta: Bool = false
    let palette: AnimaPalette

    @State private var isHovered: Bool = false
    @State private var isDragging: Bool = false
    @State private var startValue: Double? = nil

    var body: some View {
        ZStack {
            Color.clear
            Capsule()
                .fill(isDragging ? palette.ink.opacity(0.65) : (isHovered ? palette.secondary.opacity(0.55) : palette.edge.opacity(0.75)))
                .frame(width: isDragging ? 48 : 34, height: isDragging ? 3.5 : 2.5)
                .animation(.easeOut(duration: 0.14), value: isHovered)
                .animation(.easeOut(duration: 0.12), value: isDragging)
        }
        .frame(height: 10)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering != isHovered {
                isHovered = hovering
                if hovering {
                    NSCursor.resizeUpDown.push()
                } else {
                    NSCursor.pop()
                }
            }
        }
        .onTapGesture(count: 2) {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                value = defaultValue
            }
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { drag in
                    if startValue == nil {
                        startValue = value
                        isDragging = true
                    }
                    let delta = invertDelta ? -drag.translation.height : drag.translation.height
                    let next = (startValue ?? value) + delta
                    value = min(range.upperBound, max(range.lowerBound, next))
                }
                .onEnded { _ in
                    startValue = nil
                    isDragging = false
                }
        )
        .onDisappear {
            if isHovered {
                isHovered = false
                NSCursor.pop()
            }
        }
    }
}
