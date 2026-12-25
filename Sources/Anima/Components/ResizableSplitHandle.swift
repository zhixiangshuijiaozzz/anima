import AppKit
import SwiftUI

/// Reliable macOS vertical split handle:
/// Dedicated 8pt solid hit-test strip (never occluded by sibling NSScrollViews) with subtle resting hairline
/// and crisp full-height highlight on hover/drag. Double-click resets default width.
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
            // Non-zero alpha guarantees AppKit hit-testing never drops clicks/drags
            Color.white.opacity(0.001)

            Capsule()
                .fill(
                    isDragging
                        ? palette.ink.opacity(0.60)
                        : (isHovered ? palette.ink.opacity(0.32) : palette.edge.opacity(0.55))
                )
                .frame(width: isDragging ? 2.5 : (isHovered ? 2.0 : 1.0))
                .padding(.vertical, isHovered || isDragging ? 8 : 24)
                .animation(.easeOut(duration: 0.12), value: isHovered)
                .animation(.easeOut(duration: 0.10), value: isDragging)
        }
        .frame(width: 8)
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
            withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                value = defaultValue
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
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

/// Reliable macOS horizontal split handle:
/// Dedicated 10pt solid hit-test strip with subtle resting hairline and smooth drag resizing.
/// Double-click resets default height.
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
            Color.white.opacity(0.001)

            Capsule()
                .fill(
                    isDragging
                        ? palette.ink.opacity(0.60)
                        : (isHovered ? palette.ink.opacity(0.32) : palette.edge.opacity(0.65))
                )
                .frame(height: isDragging ? 2.5 : (isHovered ? 2.0 : 1.0))
                .padding(.horizontal, isHovered || isDragging ? 4 : 16)
                .animation(.easeOut(duration: 0.12), value: isHovered)
                .animation(.easeOut(duration: 0.10), value: isDragging)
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
            withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                value = defaultValue
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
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
