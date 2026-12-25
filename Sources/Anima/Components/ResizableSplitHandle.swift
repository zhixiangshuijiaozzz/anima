import AppKit
import SwiftUI

/// Nexus-inspired minimalist vertical split handle (tight 5pt visual gap, generous 10pt hit target).
/// Invisible at rest; reveals a sleek full-height hairline glow on hover/drag; double-click resets default width.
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
        Color.clear
            .frame(width: 5)
            .frame(maxHeight: .infinity)
            .overlay {
                ZStack {
                    Color.clear
                    Capsule()
                        .fill(
                            isDragging
                                ? palette.ink.opacity(0.45)
                                : (isHovered ? palette.ink.opacity(0.22) : Color.clear)
                        )
                        .frame(width: isDragging ? 2.2 : 1.5)
                        .padding(.vertical, 10)
                        .animation(.easeOut(duration: 0.14), value: isHovered)
                        .animation(.easeOut(duration: 0.10), value: isDragging)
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
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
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
            }
            .zIndex(20)
            .onDisappear {
                if isHovered {
                    isHovered = false
                    NSCursor.pop()
                }
            }
    }
}

/// Nexus-inspired minimalist horizontal split handle (tight 6pt visual gap, full-width subtle hairline on hover).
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
        Color.clear
            .frame(height: 6)
            .frame(maxWidth: .infinity)
            .overlay {
                ZStack {
                    Color.clear
                    Capsule()
                        .fill(
                            isDragging
                                ? palette.ink.opacity(0.45)
                                : (isHovered ? palette.ink.opacity(0.22) : palette.edge.opacity(0.55))
                        )
                        .frame(height: isDragging ? 2.2 : (isHovered ? 1.5 : 0.75))
                        .padding(.horizontal, 6)
                        .animation(.easeOut(duration: 0.14), value: isHovered)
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
            }
            .zIndex(20)
            .onDisappear {
                if isHovered {
                    isHovered = false
                    NSCursor.pop()
                }
            }
    }
}
