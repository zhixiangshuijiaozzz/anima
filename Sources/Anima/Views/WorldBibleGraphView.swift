import AppKit
import SwiftUI

// MARK: - Graph Data Models

enum BibleNodeKind: String {
    case character
    case faction
    case arc
    case foreshadowing
    case culture
    case premise

    var label: String {
        switch self {
        case .character: return "人物"
        case .faction: return "组织"
        case .arc: return "剧情幕"
        case .foreshadowing: return "伏笔"
        case .culture: return "文化"
        case .premise: return "总纲"
        }
    }

    var icon: String {
        switch self {
        case .character: return "person.fill"
        case .faction: return "building.columns.fill"
        case .arc: return "film"
        case .foreshadowing: return "eye"
        case .culture: return "sparkles"
        case .premise: return "book.closed.fill"
        }
    }
}

struct BibleGraphNode: Identifiable, Equatable {
    let id: String
    let kind: BibleNodeKind
    let title: String
    let subtitle: String
    let badge: String
    let defaultPosition: CGPoint
    /// Linked object id inside WorldBible (for editing)
    let refId: String
}

struct BibleGraphEdge: Identifiable, Equatable {
    let id: String
    let fromId: String
    let toId: String
    let label: String
    let isDashed: Bool
    /// Optional CharacterRelationItem id for hover/click detail
    let relationId: String?
    let detailSummary: String
}

enum BibleSelection: Equatable {
    case node(BibleGraphNode)
    case edge(BibleGraphEdge)
}

// MARK: - Interactive Zoomable / Pannable Graph Canvas

struct WorldBibleGraphView: View {
    @ObservedObject var state: AppState
    let section: String // all | arcs | foreshadowing | relations | factions | culture

    @State private var scale: CGFloat = 0.92
    @State private var gestureScale: CGFloat = 1.0
    @State private var panOffset: CGSize = .zero
    @State private var panDrag: CGSize = .zero
    @State private var nodeOverrides: [String: CGPoint] = [:]
    @State private var draggingNodeId: String? = nil
    @State private var draggingNodeStart: CGPoint = .zero

    @State private var hoveredSelection: BibleSelection? = nil
    @State private var pinnedSelection: BibleSelection? = nil
    @State private var detailCardHovered: Bool = false
    @State private var lastFitKey: String = ""

    var body: some View {
        let p = state.palette
        let bible = state.currentProject?.worldBible ?? WorldBible()
        let assets = state.currentProject?.assets ?? []
        let graph = buildGraph(bible: bible, assets: assets, section: section)
        let activeSelection = pinnedSelection ?? hoveredSelection
        let effectiveScale = clampScale(scale * gestureScale)
        let effectivePan = CGSize(width: panOffset.width + panDrag.width, height: panOffset.height + panDrag.height)

        GeometryReader { geo in
            ZStack {
                // Subtle architectural dot grid background
                Canvas { ctx, size in
                    let spacing: CGFloat = max(18, 28 * effectiveScale)
                    let ox = effectivePan.width.truncatingRemainder(dividingBy: spacing)
                    let oy = effectivePan.height.truncatingRemainder(dividingBy: spacing)
                    let dotColor = p.isDark ? Color.white.opacity(0.065) : Color.black.opacity(0.06)
                    var x = ox
                    while x < size.width {
                        var y = oy
                        while y < size.height {
                            ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.8, height: 1.8)), with: .color(dotColor))
                            y += spacing
                        }
                        x += spacing
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    pinnedSelection = nil
                }
                .gesture(
                    DragGesture(minimumDistance: 3)
                        .onChanged { val in
                            panDrag = val.translation
                        }
                        .onEnded { val in
                            panOffset.width += val.translation.width
                            panOffset.height += val.translation.height
                            panDrag = .zero
                        }
                )
                .gesture(
                    MagnificationGesture()
                        .onChanged { mag in
                            gestureScale = mag
                        }
                        .onEnded { mag in
                            scale = clampScale(scale * mag)
                            gestureScale = 1.0
                        }
                )

                // World-space transform container (centered at viewport midpoint + pan)
                ZStack {
                    // 1. Curved connection lines (Canvas for crisp Retina anti-aliasing)
                    Canvas { ctx, size in
                        let cx = size.width / 2 + effectivePan.width
                        let cy = size.height / 2 + effectivePan.height
                        let nodeMap = Dictionary(uniqueKeysWithValues: graph.nodes.map { ($0.id, position(for: $0)) })

                        for edge in graph.edges {
                            guard let p1Raw = nodeMap[edge.fromId], let p2Raw = nodeMap[edge.toId] else { continue }
                            let p1 = CGPoint(x: cx + p1Raw.x * effectiveScale, y: cy + p1Raw.y * effectiveScale)
                            let p2 = CGPoint(x: cx + p2Raw.x * effectiveScale, y: cy + p2Raw.y * effectiveScale)

                            let isHighlighted = isEdgeHighlighted(edge, active: activeSelection)
                            let ctrl = controlPoint(from: p1, to: p2, bend: edgeBend(edge, edges: graph.edges))

                            var path = Path()
                            path.move(to: p1)
                            path.addQuadCurve(to: p2, control: ctrl)

                            let strokeColor: Color = isHighlighted
                                ? p.ink.opacity(0.75)
                                : (p.isDark ? Color.white.opacity(0.18) : Color.black.opacity(0.18))
                            let lineWidth: CGFloat = isHighlighted ? 2.0 : 1.15
                            let style = edge.isDashed
                                ? StrokeStyle(lineWidth: lineWidth, lineCap: .round, dash: [5, 4])
                                : StrokeStyle(lineWidth: lineWidth, lineCap: .round)

                            ctx.stroke(path, with: .color(strokeColor), style: style)

                            // Subtle directional arrowhead near midpoint->target (72% along curve)
                            let tip = quadPoint(p0: p1, p1: ctrl, p2: p2, t: 0.72)
                            let prev = quadPoint(p0: p1, p1: ctrl, p2: p2, t: 0.67)
                            let angle = atan2(tip.y - prev.y, tip.x - prev.x)
                            let arrowLen: CGFloat = max(5, 7.5 * effectiveScale)
                            var arrow = Path()
                            arrow.move(to: tip)
                            arrow.addLine(to: CGPoint(
                                x: tip.x - arrowLen * cos(angle - .pi / 6),
                                y: tip.y - arrowLen * sin(angle - .pi / 6)
                            ))
                            arrow.move(to: tip)
                            arrow.addLine(to: CGPoint(
                                x: tip.x - arrowLen * cos(angle + .pi / 6),
                                y: tip.y - arrowLen * sin(angle + .pi / 6)
                            ))
                            ctx.stroke(arrow, with: .color(strokeColor), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                        }
                    }
                    .allowsHitTesting(false)

                    // 2. Interactive Edge Label Pills (hover/click to inspect relation detail!)
                    ForEach(graph.edges) { edge in
                        if let n1 = graph.nodes.first(where: { $0.id == edge.fromId }),
                           let n2 = graph.nodes.first(where: { $0.id == edge.toId }),
                           !edge.label.isEmpty {
                            let p1Raw = position(for: n1)
                            let p2Raw = position(for: n2)
                            let p1 = CGPoint(x: geo.size.width / 2 + effectivePan.width + p1Raw.x * effectiveScale,
                                             y: geo.size.height / 2 + effectivePan.height + p1Raw.y * effectiveScale)
                            let p2 = CGPoint(x: geo.size.width / 2 + effectivePan.width + p2Raw.x * effectiveScale,
                                             y: geo.size.height / 2 + effectivePan.height + p2Raw.y * effectiveScale)
                            let ctrl = controlPoint(from: p1, to: p2, bend: edgeBend(edge, edges: graph.edges))
                            let mid = quadPoint(p0: p1, p1: ctrl, p2: p2, t: 0.5)
                            let isSelected = activeSelection == .edge(edge)

                            edgePill(edge: edge, isSelected: isSelected, scale: effectiveScale, palette: p)
                                .position(mid)
                        }
                    }

                    // 3. Draggable Compact Nodes (never overlapping, hover/click for full detail!)
                    ForEach(graph.nodes) { node in
                        let posRaw = position(for: node)
                        let screenPos = CGPoint(
                            x: geo.size.width / 2 + effectivePan.width + posRaw.x * effectiveScale,
                            y: geo.size.height / 2 + effectivePan.height + posRaw.y * effectiveScale
                        )
                        let isHighlighted = isNodeHighlighted(node, active: activeSelection, edges: graph.edges)
                        let isDimmed = activeSelection != nil && !isHighlighted

                        nodeCard(node: node, isSelected: activeSelection == .node(node), isHighlighted: isHighlighted, scale: effectiveScale, palette: p)
                            .opacity(isDimmed ? 0.36 : 1.0)
                            .position(screenPos)
                            .gesture(
                                DragGesture(minimumDistance: 3)
                                    .onChanged { val in
                                        if draggingNodeId != node.id {
                                            draggingNodeId = node.id
                                            draggingNodeStart = position(for: node)
                                        }
                                        nodeOverrides[node.id] = CGPoint(
                                            x: draggingNodeStart.x + val.translation.width / effectiveScale,
                                            y: draggingNodeStart.y + val.translation.height / effectiveScale
                                        )
                                    }
                                    .onEnded { _ in
                                        draggingNodeId = nil
                                    }
                            )
                    }
                }
                .clipped()

                // 4. Floating Zoom & Fit Toolbar (Bottom Left)
                VStack {
                    Spacer()
                    HStack(spacing: 6) {
                        GlassIconButton(systemImage: "minus", palette: p, size: 26, iconSize: 11, helpText: "缩小画布") {
                            withAnimation(.easeOut(duration: 0.16)) { scale = clampScale(scale - 0.14) }
                        }
                        Text("\(Int(effectiveScale * 100))%")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(p.secondary)
                            .frame(width: 42)
                        GlassIconButton(systemImage: "plus", palette: p, size: 26, iconSize: 11, helpText: "放大画布") {
                            withAnimation(.easeOut(duration: 0.16)) { scale = clampScale(scale + 0.14) }
                        }

                        Divider().frame(height: 14).overlay(p.edge)

                        GlassPillButton(title: "适应全图", systemImage: "arrow.up.left.and.arrow.down.right", palette: p, compact: true, helpText: "自动缩放居中显示所有卡片") {
                            fitToViewport(nodes: graph.nodes, viewport: geo.size, animated: true)
                        }

                        if !nodeOverrides.isEmpty {
                            GlassIconButton(systemImage: "arrow.counterclockwise", palette: p, size: 26, iconSize: 11, helpText: "重置卡片位置") {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                    nodeOverrides.removeAll()
                                    fitToViewport(nodes: graph.nodes, viewport: geo.size, animated: false)
                                }
                            }
                        }

                        Text("拖拽卡片调整 · 悬浮查看详情 · 点击固定编辑")
                            .font(.system(size: 11.5))
                            .foregroundStyle(p.muted)
                            .padding(.leading, 4)

                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        ZStack {
                            VisualEffectView(material: p.isDark ? .hudWindow : .popover, blendingMode: .withinWindow)
                            p.elevated
                        }
                    )
                    .clipShape(Capsule())
                    .overlay(Capsule().strokeBorder(p.edge, lineWidth: 0.6))
                    .shadow(color: Color.black.opacity(p.isDark ? 0.35 : 0.10), radius: 14, y: 5)
                    .padding(12)
                }

                // 5. Floating Hover / Pinned Detail Inspector Card (Top Right)
                if let sel = activeSelection {
                    VStack {
                        HStack {
                            Spacer()
                            WorldBibleFloatingDetailCard(
                                state: state,
                                selection: sel,
                                isPinned: pinnedSelection != nil,
                                palette: p,
                                onPin: { pinnedSelection = sel },
                                onClose: {
                                    pinnedSelection = nil
                                    hoveredSelection = nil
                                }
                            )
                            .onHover { hovering in
                                detailCardHovered = hovering
                                if !hovering && pinnedSelection == nil {
                                    Task { @MainActor in
                                        try? await Task.sleep(nanoseconds: 140_000_000)
                                        if !detailCardHovered && pinnedSelection == nil {
                                            hoveredSelection = nil
                                        }
                                    }
                                }
                            }
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                        Spacer()
                    }
                    .padding(14)
                    .animation(.spring(response: 0.24, dampingFraction: 0.86), value: activeSelection)
                }
            }
            .onAppear {
                let key = "\(section)-\(graph.nodes.count)-\(Int(geo.size.width))x\(Int(geo.size.height))"
                if lastFitKey != key && !graph.nodes.isEmpty {
                    lastFitKey = key
                    fitToViewport(nodes: graph.nodes, viewport: geo.size, animated: false)
                }
            }
            .onChange(of: section) { _, _ in
                pinnedSelection = nil
                hoveredSelection = nil
                nodeOverrides.removeAll()
                let updated = buildGraph(bible: bible, assets: assets, section: section)
                fitToViewport(nodes: updated.nodes, viewport: geo.size, animated: true)
            }
            .onChange(of: graph.nodes.count) { _, _ in
                fitToViewport(nodes: graph.nodes, viewport: geo.size, animated: true)
            }
        }
    }

    // MARK: - Node & Edge Visual Components

    private func nodeCard(
        node: BibleGraphNode,
        isSelected: Bool,
        isHighlighted: Bool,
        scale: CGFloat,
        palette p: AnimaPalette
    ) -> some View {
        let cardWidth: CGFloat = node.kind == .character ? 176 : (node.kind == .premise ? 220 : 204)

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: node.kind.icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isSelected ? p.onSolid : p.secondary)
                    .frame(width: 22, height: 22)
                    .background(isSelected ? p.solid : p.soft)
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 1) {
                    Text(node.title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(p.ink)
                        .lineLimit(1)
                    if !node.badge.isEmpty {
                        Text(node.badge)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(p.muted)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }

            if !node.subtitle.isEmpty {
                Text(node.subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(p.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(width: cardWidth, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(p.elevated)
                .shadow(
                    color: Color.black.opacity(isSelected ? (p.isDark ? 0.55 : 0.18) : (p.isDark ? 0.32 : 0.08)),
                    radius: isSelected ? 18 : 10,
                    y: isSelected ? 6 : 3
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    isSelected ? p.solid.opacity(0.75) : (isHighlighted ? p.accentEdge : p.edge),
                    lineWidth: isSelected ? 1.4 : 0.7
                )
        )
        .scaleEffect(scale)
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .onHover { hovering in
            if hovering {
                if pinnedSelection == nil {
                    hoveredSelection = .node(node)
                }
            } else {
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 160_000_000)
                    if !detailCardHovered && hoveredSelection == .node(node) {
                        hoveredSelection = nil
                    }
                }
            }
        }
        .onTapGesture {
            if pinnedSelection == .node(node) {
                pinnedSelection = nil
            } else {
                pinnedSelection = .node(node)
            }
        }
    }

    private func edgePill(edge: BibleGraphEdge, isSelected: Bool, scale: CGFloat, palette p: AnimaPalette) -> some View {
        let shortLabel = edge.label.count > 12 ? String(edge.label.prefix(11)) + "…" : edge.label
        return Text(shortLabel)
            .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
            .foregroundStyle(isSelected ? p.onSolid : p.body)
            .lineLimit(1)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(isSelected ? p.solid : p.elevated)
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(isSelected ? Color.clear : p.edge, lineWidth: 0.6))
            .shadow(color: Color.black.opacity(p.isDark ? 0.34 : 0.08), radius: 6, y: 2)
            .scaleEffect(max(0.72, min(1.05, scale)))
            .onHover { hovering in
                if hovering {
                    if pinnedSelection == nil {
                        hoveredSelection = .edge(edge)
                    }
                } else {
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 160_000_000)
                        if !detailCardHovered && hoveredSelection == .edge(edge) {
                            hoveredSelection = nil
                        }
                    }
                }
            }
            .onTapGesture {
                if pinnedSelection == .edge(edge) {
                    pinnedSelection = nil
                } else {
                    pinnedSelection = .edge(edge)
                }
            }
    }

    // MARK: - Layout & Geometry Helpers

    private func position(for node: BibleGraphNode) -> CGPoint {
        nodeOverrides[node.id] ?? node.defaultPosition
    }

    private func clampScale(_ s: CGFloat) -> CGFloat {
        min(1.65, max(0.38, s))
    }

    private func fitToViewport(nodes: [BibleGraphNode], viewport: CGSize, animated: Bool) {
        guard !nodes.isEmpty, viewport.width > 100, viewport.height > 100 else { return }
        let positions = nodes.map { position(for: $0) }
        let minX = (positions.map(\.x).min() ?? 0) - 130
        let maxX = (positions.map(\.x).max() ?? 0) + 130
        let minY = (positions.map(\.y).min() ?? 0) - 85
        let maxY = (positions.map(\.y).max() ?? 0) + 115

        let contentW = max(320, maxX - minX)
        let contentH = max(240, maxY - minY)
        let centerX = (minX + maxX) / 2
        let centerY = (minY + maxY) / 2

        let availW = max(240, viewport.width - 70)
        let availH = max(200, viewport.height - 96)
        let fitScale = clampScale(min(1.02, min(availW / contentW, availH / contentH)))
        let nextPan = CGSize(width: -centerX * fitScale, height: -centerY * fitScale)

        if animated {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                scale = fitScale
                panOffset = nextPan
            }
        } else {
            scale = fitScale
            panOffset = nextPan
        }
    }

    private func edgeBend(_ edge: BibleGraphEdge, edges: [BibleGraphEdge]) -> CGFloat {
        // If reverse edge exists between the same pair, curve them apart
        let hasReverse = edges.contains { $0.fromId == edge.toId && $0.toId == edge.fromId }
        if hasReverse { return 42 }
        return 18
    }

    private func controlPoint(from p1: CGPoint, to p2: CGPoint, bend: CGFloat) -> CGPoint {
        let mid = CGPoint(x: (p1.x + p2.x) / 2, y: (p1.y + p2.y) / 2)
        let dx = p2.x - p1.x
        let dy = p2.y - p1.y
        let len = max(1, hypot(dx, dy))
        let nx = -dy / len
        let ny = dx / len
        return CGPoint(x: mid.x + nx * bend, y: mid.y + ny * bend)
    }

    private func quadPoint(p0: CGPoint, p1: CGPoint, p2: CGPoint, t: CGFloat) -> CGPoint {
        let u = 1 - t
        let x = u * u * p0.x + 2 * u * t * p1.x + t * t * p2.x
        let y = u * u * p0.y + 2 * u * t * p1.y + t * t * p2.y
        return CGPoint(x: x, y: y)
    }

    private func isNodeHighlighted(_ node: BibleGraphNode, active: BibleSelection?, edges: [BibleGraphEdge]) -> Bool {
        guard let active else { return false }
        switch active {
        case .node(let n):
            if n.id == node.id { return true }
            return edges.contains { ($0.fromId == n.id && $0.toId == node.id) || ($0.toId == n.id && $0.fromId == node.id) }
        case .edge(let e):
            return e.fromId == node.id || e.toId == node.id
        }
    }

    private func isEdgeHighlighted(_ edge: BibleGraphEdge, active: BibleSelection?) -> Bool {
        guard let active else { return false }
        switch active {
        case .node(let n):
            return edge.fromId == n.id || edge.toId == n.id
        case .edge(let e):
            return e.id == edge.id
        }
    }

    // MARK: - Graph Construction (Non-overlapping Semantic Layout)

    private func buildGraph(bible: WorldBible, assets: [AssetItem], section: String) -> (nodes: [BibleGraphNode], edges: [BibleGraphEdge]) {
        switch section {
        case "relations":
            return buildCharacterRelationGraph(bible: bible, assets: assets)
        case "factions":
            return buildFactionGraph(bible: bible)
        case "arcs":
            return buildStoryArcGraph(bible: bible, includeForeshadowing: true)
        case "foreshadowing":
            return buildForeshadowingGraph(bible: bible)
        case "culture":
            return buildCultureGraph(bible: bible)
        default:
            return buildOverviewGraph(bible: bible, assets: assets)
        }
    }

    private func buildCharacterRelationGraph(bible: WorldBible, assets: [AssetItem]) -> ([BibleGraphNode], [BibleGraphEdge]) {
        // Deduplicate character names & count degree so protagonist sits in center
        var degree: [String: Int] = [:]
        var orderedNames: [String] = []
        func register(_ name: String) {
            let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !n.isEmpty else { return }
            if degree[n] == nil { orderedNames.append(n) }
            degree[n, default: 0] += 1
        }
        for rel in bible.characterRelations {
            register(rel.sourceName)
            register(rel.targetName)
        }
        for a in assets where a.kind == .character {
            if degree[a.name] == nil {
                orderedNames.append(a.name)
                degree[a.name] = 0
            }
        }
        guard !orderedNames.isEmpty else { return ([], []) }

        // Sort so highest-degree character is center anchor
        let sorted = orderedNames.sorted { (degree[$0] ?? 0) > (degree[$1] ?? 0) }
        let centerName = sorted[0]
        let ringNames = Array(sorted.dropFirst())

        var nodes: [BibleGraphNode] = []
        let assetMap = Dictionary(uniqueKeysWithValues: assets.map { ($0.name, $0) })

        func makeCharNode(_ name: String, at pos: CGPoint) -> BibleGraphNode {
            let assetSummary = assetMap[name]?.summary ?? ""
            let relCount = bible.characterRelations.filter { $0.sourceName == name || $0.targetName == name }.count
            let factionMatch = bible.factions.first { $0.keyMembers.contains(where: { $0.contains(name) || name.contains($0) }) }?.name ?? ""
            let badge = factionMatch.isEmpty ? "\(relCount) 条关系" : "\(factionMatch) · \(relCount) 关系"
            return BibleGraphNode(
                id: "char-\(name)",
                kind: .character,
                title: name,
                subtitle: assetSummary.isEmpty ? "点击查看人物全部关联与隐藏张力" : assetSummary,
                badge: badge,
                defaultPosition: pos,
                refId: name
            )
        }

        if ringNames.isEmpty {
            nodes.append(makeCharNode(centerName, at: .zero))
        } else {
            nodes.append(makeCharNode(centerName, at: .zero))
            let radiusX: CGFloat = max(310, CGFloat(ringNames.count) * 62)
            let radiusY: CGFloat = max(235, CGFloat(ringNames.count) * 44)
            for (idx, name) in ringNames.enumerated() {
                let angle = -CGFloat.pi / 2 + (2 * CGFloat.pi * CGFloat(idx) / CGFloat(ringNames.count))
                let pos = CGPoint(x: cos(angle) * radiusX, y: sin(angle) * radiusY)
                nodes.append(makeCharNode(name, at: pos))
            }
        }

        let edges: [BibleGraphEdge] = bible.characterRelations.map { rel in
            BibleGraphEdge(
                id: "edge-rel-\(rel.id)",
                fromId: "char-\(rel.sourceName.trimmingCharacters(in: .whitespacesAndNewlines))",
                toId: "char-\(rel.targetName.trimmingCharacters(in: .whitespacesAndNewlines))",
                label: rel.relationType.isEmpty ? "关联" : rel.relationType,
                isDashed: false,
                relationId: rel.id,
                detailSummary: rel.description
            )
        }
        return (nodes, edges)
    }

    private func buildFactionGraph(bible: WorldBible) -> ([BibleGraphNode], [BibleGraphEdge]) {
        guard !bible.factions.isEmpty else { return ([], []) }
        var nodes: [BibleGraphNode] = []
        var edges: [BibleGraphEdge] = []

        let count = bible.factions.count
        let radiusX: CGFloat = count <= 2 ? 230 : max(280, CGFloat(count) * 70)
        let radiusY: CGFloat = count <= 2 ? 0 : max(200, CGFloat(count) * 46)

        for (i, fac) in bible.factions.enumerated() {
            let pos: CGPoint
            if count == 1 {
                pos = .zero
            } else {
                let angle = -CGFloat.pi / 2 + (2 * CGFloat.pi * CGFloat(i) / CGFloat(count))
                pos = CGPoint(x: cos(angle) * radiusX, y: sin(angle) * radiusY)
            }
            nodes.append(
                BibleGraphNode(
                    id: "fac-\(fac.id)",
                    kind: .faction,
                    title: fac.name,
                    subtitle: fac.ideology.isEmpty ? fac.powerSystem : fac.ideology,
                    badge: fac.keyMembers.isEmpty ? "组织势力" : fac.keyMembers.prefix(3).joined(separator: " · "),
                    defaultPosition: pos,
                    refId: fac.id
                )
            )
        }

        // Auto-link factions when one mentions another in relations text, or ring-connect diplomat overview
        var linkedPairs = Set<String>()
        for fac in bible.factions {
            for other in bible.factions where other.id != fac.id {
                let pairKey = [fac.id, other.id].sorted().joined(separator: "-")
                if !linkedPairs.contains(pairKey) &&
                    (fac.relations.contains(other.name) || other.relations.contains(fac.name)) {
                    linkedPairs.insert(pairKey)
                    let label = inferFactionEdgeLabel(text: fac.relations + " " + other.relations)
                    edges.append(
                        BibleGraphEdge(
                            id: "edge-fac-\(pairKey)",
                            fromId: "fac-\(fac.id)",
                            toId: "fac-\(other.id)",
                            label: label,
                            isDashed: label.contains("暗") || label.contains("制衡"),
                            relationId: nil,
                            detailSummary: fac.relations
                        )
                    )
                }
            }
        }
        return (nodes, edges)
    }

    private func buildStoryArcGraph(bible: WorldBible, includeForeshadowing: Bool) -> ([BibleGraphNode], [BibleGraphEdge]) {
        var nodes: [BibleGraphNode] = []
        var edges: [BibleGraphEdge] = []

        let arcSpacing: CGFloat = 290
        let startX = -CGFloat(max(0, bible.storyArcs.count - 1)) * arcSpacing / 2

        for (i, arc) in bible.storyArcs.enumerated() {
            let pos = CGPoint(x: startX + CGFloat(i) * arcSpacing, y: includeForeshadowing && !bible.foreshadowings.isEmpty ? -90 : 0)
            nodes.append(
                BibleGraphNode(
                    id: "arc-\(arc.id)",
                    kind: .arc,
                    title: arc.title.isEmpty ? "阶段 \(i + 1)" : arc.title,
                    subtitle: arc.summary.isEmpty ? arc.conflict : arc.summary,
                    badge: arc.phase.isEmpty ? "第 \(i + 1) 幕" : arc.phase,
                    defaultPosition: pos,
                    refId: arc.id
                )
            )
            if i > 0 {
                edges.append(
                    BibleGraphEdge(
                        id: "edge-arc-\(bible.storyArcs[i - 1].id)-\(arc.id)",
                        fromId: "arc-\(bible.storyArcs[i - 1].id)",
                        toId: "arc-\(arc.id)",
                        label: "推进",
                        isDashed: false,
                        relationId: nil,
                        detailSummary: arc.conflict
                    )
                )
            }
        }

        if includeForeshadowing && !bible.foreshadowings.isEmpty {
            let fSpacing: CGFloat = 265
            let fStartX = -CGFloat(max(0, bible.foreshadowings.count - 1)) * fSpacing / 2
            for (j, fs) in bible.foreshadowings.enumerated() {
                let pos = CGPoint(x: fStartX + CGFloat(j) * fSpacing, y: 125)
                nodes.append(
                    BibleGraphNode(
                        id: "fs-\(fs.id)",
                        kind: .foreshadowing,
                        title: fs.title,
                        subtitle: fs.clue.isEmpty ? fs.setupAt : fs.clue,
                        badge: fs.status == "resolved" ? "已回收" : (fs.status == "planted" ? "已埋设" : "待埋设"),
                        defaultPosition: pos,
                        refId: fs.id
                    )
                )
                // Link to matching arc or evenly across timeline
                if !bible.storyArcs.isEmpty {
                    let targetIdx = min(bible.storyArcs.count - 1, j * bible.storyArcs.count / max(1, bible.foreshadowings.count))
                    edges.append(
                        BibleGraphEdge(
                            id: "edge-fs-\(fs.id)",
                            fromId: "arc-\(bible.storyArcs[targetIdx].id)",
                            toId: "fs-\(fs.id)",
                            label: fs.setupAt.isEmpty ? "伏笔" : String(fs.setupAt.prefix(8)),
                            isDashed: true,
                            relationId: nil,
                            detailSummary: fs.payoffAt
                        )
                    )
                }
            }
        }
        return (nodes, edges)
    }

    private func buildForeshadowingGraph(bible: WorldBible) -> ([BibleGraphNode], [BibleGraphEdge]) {
        buildStoryArcGraph(bible: bible, includeForeshadowing: true)
    }

    private func buildCultureGraph(bible: WorldBible) -> ([BibleGraphNode], [BibleGraphEdge]) {
        var nodes: [BibleGraphNode] = []
        var edges: [BibleGraphEdge] = []

        let centerId = "premise-core"
        nodes.append(
            BibleGraphNode(
                id: centerId,
                kind: .premise,
                title: state.currentProject?.title ?? "世界观总纲",
                subtitle: bible.premise.isEmpty ? "点击编辑世界观总纲与力量法则" : bible.premise,
                badge: "文化母体核心",
                defaultPosition: .zero,
                refId: "premise"
            )
        )

        let count = bible.cultureRefs.count
        let rx: CGFloat = max(290, CGFloat(count) * 58)
        let ry: CGFloat = max(210, CGFloat(count) * 42)
        for (i, cul) in bible.cultureRefs.enumerated() {
            let angle = -CGFloat.pi / 2 + (2 * CGFloat.pi * CGFloat(i) / CGFloat(max(1, count)))
            let pos = CGPoint(x: cos(angle) * rx, y: sin(angle) * ry)
            nodes.append(
                BibleGraphNode(
                    id: "cul-\(cul.id)",
                    kind: .culture,
                    title: cul.motif.isEmpty ? cul.origin : cul.motif,
                    subtitle: cul.visualElements.isEmpty ? cul.storyIntegration : cul.visualElements,
                    badge: cul.origin,
                    defaultPosition: pos,
                    refId: cul.id
                )
            )
            edges.append(
                BibleGraphEdge(
                    id: "edge-cul-\(cul.id)",
                    fromId: centerId,
                    toId: "cul-\(cul.id)",
                    label: cul.origin.isEmpty ? "转译" : String(cul.origin.prefix(8)),
                    isDashed: true,
                    relationId: nil,
                    detailSummary: cul.storyIntegration
                )
            )
        }
        return (nodes, edges)
    }

    /// Full World Map: Premise + Story Arcs (top lane), Character Relations (center), Factions (left/right), Culture & Foreshadowing (bottom)
    private func buildOverviewGraph(bible: WorldBible, assets: [AssetItem]) -> ([BibleGraphNode], [BibleGraphEdge]) {
        var nodes: [BibleGraphNode] = []
        var edges: [BibleGraphEdge] = []

        // 1. Center: Character Relationship Network
        let relRes = buildCharacterRelationGraph(bible: bible, assets: assets)
        let relMaxX = relRes.0.map { abs($0.defaultPosition.x) }.max() ?? 260
        let relMaxY = relRes.0.map { abs($0.defaultPosition.y) }.max() ?? 200
        for n in relRes.0 {
            nodes.append(BibleGraphNode(
                id: n.id, kind: n.kind, title: n.title, subtitle: n.subtitle, badge: n.badge,
                defaultPosition: CGPoint(x: n.defaultPosition.x, y: n.defaultPosition.y),
                refId: n.refId
            ))
        }
        edges.append(contentsOf: relRes.1)

        // 2. Top lane: Story Arcs horizontal flow (strictly above character ring)
        let topY = -(relMaxY + 210)
        let arcRes = buildStoryArcGraph(bible: bible, includeForeshadowing: false)
        for n in arcRes.0 {
            nodes.append(BibleGraphNode(
                id: n.id, kind: n.kind, title: n.title, subtitle: n.subtitle, badge: n.badge,
                defaultPosition: CGPoint(x: n.defaultPosition.x, y: topY),
                refId: n.refId
            ))
        }
        edges.append(contentsOf: arcRes.1)

        // 3. Left / Right outer flanks: Factions strictly outside character ring
        let flankX = max(560, relMaxX + 270)
        for (i, fac) in bible.factions.enumerated() {
            let side: CGFloat = (i % 2 == 0) ? -1 : 1
            let row = i / 2
            let totalRows = max(1, (bible.factions.count + 1) / 2)
            let yOff = (CGFloat(row) - CGFloat(totalRows - 1) / 2) * 165
            let pos = CGPoint(x: side * flankX, y: yOff)
            let facId = "fac-\(fac.id)"
            nodes.append(
                BibleGraphNode(
                    id: facId,
                    kind: .faction,
                    title: fac.name,
                    subtitle: fac.ideology,
                    badge: "组织势力",
                    defaultPosition: pos,
                    refId: fac.id
                )
            )
            // Link to matching character nodes
            for charNode in relRes.0 {
                if fac.keyMembers.contains(where: { $0.contains(charNode.title) || charNode.title.contains($0) }) {
                    edges.append(
                        BibleGraphEdge(
                            id: "edge-fac-char-\(fac.id)-\(charNode.id)",
                            fromId: facId,
                            toId: charNode.id,
                            label: "隶属",
                            isDashed: true,
                            relationId: nil,
                            detailSummary: fac.ideology
                        )
                    )
                }
            }
        }

        // 4. Bottom lane: Foreshadowings + Cultural References (strictly below character ring)
        let bottomY = relMaxY + 210
        var bottomItems: [BibleGraphNode] = []
        for fs in bible.foreshadowings {
            bottomItems.append(BibleGraphNode(
                id: "fs-\(fs.id)", kind: .foreshadowing, title: fs.title,
                subtitle: fs.clue, badge: fs.status == "resolved" ? "伏笔·已回收" : "伏笔",
                defaultPosition: .zero, refId: fs.id
            ))
        }
        for cul in bible.cultureRefs {
            bottomItems.append(BibleGraphNode(
                id: "cul-\(cul.id)", kind: .culture, title: cul.motif.isEmpty ? cul.origin : cul.motif,
                subtitle: cul.visualElements, badge: cul.origin,
                defaultPosition: .zero, refId: cul.id
            ))
        }
        let bSpacing: CGFloat = 245
        let bStartX = -CGFloat(max(0, bottomItems.count - 1)) * bSpacing / 2
        for (k, item) in bottomItems.enumerated() {
            nodes.append(BibleGraphNode(
                id: item.id, kind: item.kind, title: item.title, subtitle: item.subtitle, badge: item.badge,
                defaultPosition: CGPoint(x: bStartX + CGFloat(k) * bSpacing, y: bottomY),
                refId: item.refId
            ))
        }

        return (nodes, edges)
    }

    private func inferFactionEdgeLabel(text: String) -> String {
        if text.contains("敌") || text.contains("死敌") || text.contains("对抗") { return "敌对冲突" }
        if text.contains("制衡") || text.contains("监视") { return "互相制衡" }
        if text.contains("盟") || text.contains("合作") { return "暗中结盟" }
        if text.contains("共谋") || text.contains("交易") { return "利益共谋" }
        return "势力博弈"
    }
}

// MARK: - Floating Hover / Pinned Detail Inspector Card

struct WorldBibleFloatingDetailCard: View {
    @ObservedObject var state: AppState
    let selection: BibleSelection
    let isPinned: Bool
    let palette: AnimaPalette
    let onPin: () -> Void
    let onClose: () -> Void

    var body: some View {
        let p = palette
        VStack(alignment: .leading, spacing: 10) {
            // Header
            HStack(spacing: 8) {
                switch selection {
                case .node(let node):
                    Image(systemName: node.kind.icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(p.ink)
                    Text(node.kind.label)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(p.muted)
                    Text("·")
                        .foregroundStyle(p.muted)
                    Text(node.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(p.ink)
                        .lineLimit(1)
                case .edge(let edge):
                    Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(p.ink)
                    Text("关联详情 · \(edge.label)")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(p.ink)
                        .lineLimit(1)
                }

                Spacer()

                if !isPinned {
                    GlassPillButton(title: "编辑", systemImage: "pencil", palette: p, compact: true) {
                        onPin()
                    }
                } else {
                    GlassIconButton(systemImage: "xmark", palette: p, size: 22, iconSize: 10.5, helpText: "关闭详情") {
                        onClose()
                    }
                }
            }

            Divider().overlay(p.edge)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    detailBody(palette: p)
                }
            }
            .frame(maxHeight: 360)
        }
        .padding(14)
        .frame(width: 348)
        .background(
            ZStack {
                VisualEffectView(material: p.isDark ? .hudWindow : .popover, blendingMode: .withinWindow)
                p.elevated
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: [p.glassHighlightTop, p.edge], startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.8
                )
        )
        .shadow(color: Color.black.opacity(p.isDark ? 0.55 : 0.16), radius: 24, y: 10)
    }

    @ViewBuilder
    private func detailBody(palette p: AnimaPalette) -> some View {
        let bible = state.currentProject?.worldBible ?? WorldBible()
        switch selection {
        case .edge(let edge):
            if let relId = edge.relationId,
               let rel = bible.characterRelations.first(where: { $0.id == relId }) {
                HStack(spacing: 6) {
                    Text(rel.sourceName)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(p.ink)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 11))
                        .foregroundStyle(p.muted)
                    Text(rel.targetName)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(p.ink)
                    Spacer()
                    if isPinned {
                        GlassIconButton(systemImage: "trash", palette: p, size: 22, iconSize: 11, helpText: "删除此关系") {
                            state.mutateCurrentProject { $0.worldBible.characterRelations.removeAll { $0.id == rel.id } }
                            onClose()
                        }
                    }
                }
                if isPinned {
                    detailField("关系标签", text: bindRel(rel.id, \.relationType), palette: p)
                    detailField("关系现状", text: bindRel(rel.id, \.description), palette: p)
                    detailField("隐藏张力", text: bindRel(rel.id, \.secretTension), palette: p)
                } else {
                    readBlock("关系现状", text: rel.description, palette: p)
                    readBlock("隐藏张力", text: rel.secretTension, palette: p)
                }
            } else {
                readBlock("关联说明", text: edge.detailSummary.isEmpty ? edge.label : edge.detailSummary, palette: p)
            }

        case .node(let node):
            switch node.kind {
            case .character:
                let rels = bible.characterRelations.filter {
                    $0.sourceName == node.refId || $0.targetName == node.refId
                }
                if let asset = state.currentProject?.assets.first(where: { $0.name == node.refId }), !asset.summary.isEmpty {
                    readBlock("角色定位", text: asset.summary, palette: p)
                }
                if rels.isEmpty {
                    Text("暂无关联人物，可点右上角「+」新增人物关系。")
                        .font(.system(size: 13))
                        .foregroundStyle(p.muted)
                } else {
                    Text("关联人物 (\(rels.count))")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(p.muted)
                    ForEach(rels) { rel in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 5) {
                                Text("\(rel.sourceName) → \(rel.targetName)")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(p.ink)
                                    .lineLimit(1)
                                Spacer()
                                Text(rel.relationType)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(p.secondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(p.soft)
                                    .clipShape(Capsule())
                            }
                            if !rel.description.isEmpty {
                                Text(rel.description)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(p.body)
                            }
                            if !rel.secretTension.isEmpty {
                                Text("暗线：\(rel.secretTension)")
                                    .font(.system(size: 12))
                                    .foregroundStyle(p.secondary)
                            }
                        }
                        .padding(9)
                        .background(p.subtle)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                }

            case .arc:
                if let arc = bible.storyArcs.first(where: { $0.id == node.refId }) {
                    if isPinned {
                        detailField("阶段标签", text: bindArc(arc.id, \.phase), palette: p)
                        detailField("阶段标题", text: bindArc(arc.id, \.title), palette: p)
                        detailField("剧情推进", text: bindArc(arc.id, \.summary), palette: p)
                        detailField("核心冲突", text: bindArc(arc.id, \.conflict), palette: p)
                        detailField("铺垫伏笔", text: bindArc(arc.id, \.foreshadowing), palette: p)
                        detailField("反转回收", text: bindArc(arc.id, \.payoff), palette: p)
                    } else {
                        readBlock("剧情推进", text: arc.summary, palette: p)
                        readBlock("核心冲突", text: arc.conflict, palette: p)
                        readBlock("铺垫伏笔", text: arc.foreshadowing, palette: p)
                        readBlock("反转回收", text: arc.payoff, palette: p)
                    }
                }

            case .foreshadowing:
                if let fs = bible.foreshadowings.first(where: { $0.id == node.refId }) {
                    if isPinned {
                        detailField("伏笔名", text: bindFs(fs.id, \.title), palette: p)
                        detailField("埋设位置", text: bindFs(fs.id, \.setupAt), palette: p)
                        detailField("画面线索", text: bindFs(fs.id, \.clue), palette: p)
                        detailField("回收真相", text: bindFs(fs.id, \.payoffAt), palette: p)
                    } else {
                        readBlock("埋设位置", text: fs.setupAt, palette: p)
                        readBlock("画面线索", text: fs.clue, palette: p)
                        readBlock("回收真相", text: fs.payoffAt, palette: p)
                    }
                }

            case .faction:
                if let fac = bible.factions.first(where: { $0.id == node.refId }) {
                    if !fac.keyMembers.isEmpty {
                        readBlock("核心成员", text: fac.keyMembers.joined(separator: "、"), palette: p)
                    }
                    if isPinned {
                        detailField("组织名", text: bindFac(fac.id, \.name), palette: p)
                        detailField("信条立场", text: bindFac(fac.id, \.ideology), palette: p)
                        detailField("力量体系", text: bindFac(fac.id, \.powerSystem), palette: p)
                        detailField("势力外交", text: bindFac(fac.id, \.relations), palette: p)
                    } else {
                        readBlock("信条立场", text: fac.ideology, palette: p)
                        readBlock("力量体系", text: fac.powerSystem, palette: p)
                        readBlock("势力外交", text: fac.relations, palette: p)
                    }
                }

            case .culture:
                if let cul = bible.cultureRefs.first(where: { $0.id == node.refId }) {
                    if isPinned {
                        detailField("文化源流", text: bindCul(cul.id, \.origin), palette: p)
                        detailField("核心母题", text: bindCul(cul.id, \.motif), palette: p)
                        detailField("视觉符号", text: bindCul(cul.id, \.visualElements), palette: p)
                        detailField("剧情融合", text: bindCul(cul.id, \.storyIntegration), palette: p)
                    } else {
                        readBlock("文化源流", text: cul.origin, palette: p)
                        readBlock("视觉符号", text: cul.visualElements, palette: p)
                        readBlock("剧情融合", text: cul.storyIntegration, palette: p)
                    }
                }

            case .premise:
                if isPinned {
                    detailField("世界观总纲", text: Binding(
                        get: { state.currentProject?.worldBible.premise ?? "" },
                        set: { v in state.mutateCurrentProject { $0.worldBible.premise = v } }
                    ), palette: p)
                    detailField("核心法则与力量代价", text: Binding(
                        get: { state.currentProject?.worldBible.powerRules ?? "" },
                        set: { v in state.mutateCurrentProject { $0.worldBible.powerRules = v } }
                    ), palette: p)
                } else {
                    readBlock("世界观总纲", text: bible.premise, palette: p)
                    readBlock("核心法则与力量代价", text: bible.powerRules, palette: p)
                }
            }
        }
    }

    private func readBlock(_ title: String, text: String, palette p: AnimaPalette) -> some View {
        Group {
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(p.muted)
                    Text(text)
                        .font(.system(size: 13.5))
                        .foregroundStyle(p.body)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(p.subtle)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }

    private func detailField(_ title: String, text: Binding<String>, palette p: AnimaPalette) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(p.muted)
            TextField(title, text: text, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 13.5))
                .foregroundStyle(p.ink)
                .padding(8)
                .background(p.subtle)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    // Bindings
    private func bindRel(_ id: String, _ kp: WritableKeyPath<CharacterRelationItem, String>) -> Binding<String> {
        Binding(
            get: { state.currentProject?.worldBible.characterRelations.first(where: { $0.id == id })?[keyPath: kp] ?? "" },
            set: { v in state.mutateCurrentProject { if let i = $0.worldBible.characterRelations.firstIndex(where: { $0.id == id }) { $0.worldBible.characterRelations[i][keyPath: kp] = v } } }
        )
    }

    private func bindArc(_ id: String, _ kp: WritableKeyPath<StoryArcItem, String>) -> Binding<String> {
        Binding(
            get: { state.currentProject?.worldBible.storyArcs.first(where: { $0.id == id })?[keyPath: kp] ?? "" },
            set: { v in state.mutateCurrentProject { if let i = $0.worldBible.storyArcs.firstIndex(where: { $0.id == id }) { $0.worldBible.storyArcs[i][keyPath: kp] = v } } }
        )
    }

    private func bindFs(_ id: String, _ kp: WritableKeyPath<ForeshadowingItem, String>) -> Binding<String> {
        Binding(
            get: { state.currentProject?.worldBible.foreshadowings.first(where: { $0.id == id })?[keyPath: kp] ?? "" },
            set: { v in state.mutateCurrentProject { if let i = $0.worldBible.foreshadowings.firstIndex(where: { $0.id == id }) { $0.worldBible.foreshadowings[i][keyPath: kp] = v } } }
        )
    }

    private func bindFac(_ id: String, _ kp: WritableKeyPath<FactionItem, String>) -> Binding<String> {
        Binding(
            get: { state.currentProject?.worldBible.factions.first(where: { $0.id == id })?[keyPath: kp] ?? "" },
            set: { v in state.mutateCurrentProject { if let i = $0.worldBible.factions.firstIndex(where: { $0.id == id }) { $0.worldBible.factions[i][keyPath: kp] = v } } }
        )
    }

    private func bindCul(_ id: String, _ kp: WritableKeyPath<CultureRefItem, String>) -> Binding<String> {
        Binding(
            get: { state.currentProject?.worldBible.cultureRefs.first(where: { $0.id == id })?[keyPath: kp] ?? "" },
            set: { v in state.mutateCurrentProject { if let i = $0.worldBible.cultureRefs.firstIndex(where: { $0.id == id }) { $0.worldBible.cultureRefs[i][keyPath: kp] = v } } }
        )
    }
}
