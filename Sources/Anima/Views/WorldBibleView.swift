import SwiftUI

struct WorldBibleView: View {
    @ObservedObject var state: AppState
    @State private var section: String = "all" // all | relations | factions | arcs | foreshadowing | culture
    @State private var viewMode: String = "graph" // graph | cards
    @State private var listSelection: BibleSelection? = nil

    var body: some View {
        let p = state.palette
        VStack(spacing: 0) {
            if let proj = state.currentProject {
                let bible = proj.worldBible

                // Top Bar
                HStack(spacing: 8) {
                    GlassSegmentedPicker(
                        selection: $section,
                        options: [
                            GlassOption(id: "all", label: "总览"),
                            GlassOption(id: "relations", label: "人物 \(bible.characterRelations.count)"),
                            GlassOption(id: "factions", label: "组织 \(bible.factions.count)"),
                            GlassOption(id: "arcs", label: "剧情 \(bible.storyArcs.count)"),
                            GlassOption(id: "foreshadowing", label: "伏笔 \(bible.foreshadowings.count)"),
                            GlassOption(id: "culture", label: "文化 \(bible.cultureRefs.count)")
                        ],
                        palette: p
                    )

                    Spacer()

                    if !bible.isEmpty {
                        GlassSegmentedPicker(
                            selection: $viewMode,
                            options: [
                                GlassOption(id: "graph", label: "图谱", icon: "point.3.connected.trianglepath.dotted"),
                                GlassOption(id: "cards", label: "卡片", icon: "square.grid.2x2")
                            ],
                            palette: p,
                            showIcons: true
                        )
                    }

                    GlassPillButton(
                        title: bible.isEmpty ? "AI 推演世界观" : "AI 优化扩展",
                        systemImage: "sparkles",
                        palette: p,
                        prominent: true,
                        compact: true,
                        helpText: "由 AGY 自动生成总剧情线、伏笔、人物/组织关系与文化考据卡片"
                    ) {
                        state.showWorldBibleSheet = true
                    }

                    Menu {
                        Button("新增剧情阶段") { addArc() }
                        Button("新增伏笔铺垫") { addForeshadowing() }
                        Button("新增人物关系") { addRelation() }
                        Button("新增组织势力") { addFaction() }
                        Button("新增文化考据") { addCulture() }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(p.ink)
                            .frame(width: 28, height: 28)
                            .background(p.soft)
                            .clipShape(Circle())
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("手动新增设定卡片")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                if bible.isEmpty {
                    emptyState(palette: p)
                } else if viewMode == "graph" {
                    WorldBibleGraphView(state: state, section: section)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ZStack {
                        cardsDirectoryView(proj: proj, bible: bible, palette: p)
                        if let sel = listSelection {
                            VStack {
                                HStack {
                                    Spacer()
                                    WorldBibleFloatingDetailCard(
                                        state: state,
                                        selection: sel,
                                        isPinned: true,
                                        palette: p,
                                        onPin: {},
                                        onClose: { listSelection = nil }
                                    )
                                }
                                Spacer()
                            }
                            .padding(14)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                    }
                    .animation(.spring(response: 0.24, dampingFraction: 0.86), value: listSelection)
                }
            }
        }
        .animaCard(p)
    }

    private func emptyState(palette p: AnimaPalette) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "book.pages")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(p.muted)
            Text("尚未构建世界观与总剧情")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(p.ink)
            Text("让 AI 一次推演总剧情线、前期铺垫与反转、人物关系、组织势力及希腊/东方文化考据，并自动生成可缩放的关系图谱卡片。")
                .font(.system(size: 13.5))
                .foregroundStyle(p.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
            GlassPillButton(
                title: "AI 推演世界观与总剧情",
                systemImage: "sparkles",
                palette: p,
                prominent: true
            ) {
                state.showWorldBibleSheet = true
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    // MARK: - Compact Non-Overlapping Cards Directory (Click to open floating detail)

    private func cardsDirectoryView(proj: DramaProject, bible: WorldBible, palette p: AnimaPalette) -> some View {
        let cols = [GridItem(.adaptive(minimum: 270, maximum: 380), spacing: 14, alignment: .top)]
        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                if section == "all" {
                    premiseCompactSection(proj: proj, bible: bible, palette: p)
                }

                if (section == "all" || section == "relations") && !bible.characterRelations.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        sectionHeader(title: "人物关系", count: bible.characterRelations.count, palette: p, onAdd: addRelation)
                        LazyVGrid(columns: cols, spacing: 14) {
                            ForEach(bible.characterRelations) { rel in
                                let edge = BibleGraphEdge(
                                    id: "edge-rel-\(rel.id)",
                                    fromId: "char-\(rel.sourceName)",
                                    toId: "char-\(rel.targetName)",
                                    label: rel.relationType,
                                    isDashed: false,
                                    relationId: rel.id,
                                    detailSummary: rel.description
                                )
                                compactSummaryCard(
                                    icon: "person.2",
                                    title: "\(rel.sourceName) → \(rel.targetName)",
                                    badge: rel.relationType,
                                    bodyText: rel.description,
                                    footText: rel.secretTension.isEmpty ? "" : "暗线：\(rel.secretTension)",
                                    selected: listSelection == .edge(edge),
                                    palette: p,
                                    onTap: { listSelection = .edge(edge) },
                                    onDelete: {
                                        if listSelection == .edge(edge) { listSelection = nil }
                                        state.mutateCurrentProject { $0.worldBible.characterRelations.removeAll { $0.id == rel.id } }
                                    }
                                )
                            }
                        }
                    }
                }

                if (section == "all" || section == "factions") && !bible.factions.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        sectionHeader(title: "组织势力", count: bible.factions.count, palette: p, onAdd: addFaction)
                        LazyVGrid(columns: cols, spacing: 14) {
                            ForEach(bible.factions) { fac in
                                let node = BibleGraphNode(
                                    id: "fac-\(fac.id)", kind: .faction, title: fac.name,
                                    subtitle: fac.ideology, badge: "组织", defaultPosition: .zero, refId: fac.id
                                )
                                compactSummaryCard(
                                    icon: "building.columns",
                                    title: fac.name,
                                    badge: fac.keyMembers.prefix(2).joined(separator: "·"),
                                    bodyText: fac.ideology,
                                    footText: fac.relations,
                                    selected: listSelection == .node(node),
                                    palette: p,
                                    onTap: { listSelection = .node(node) },
                                    onDelete: {
                                        if listSelection == .node(node) { listSelection = nil }
                                        state.mutateCurrentProject { $0.worldBible.factions.removeAll { $0.id == fac.id } }
                                    }
                                )
                            }
                        }
                    }
                }

                if (section == "all" || section == "arcs") && !bible.storyArcs.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        sectionHeader(title: "整体剧情线", count: bible.storyArcs.count, palette: p, onAdd: addArc)
                        LazyVGrid(columns: cols, spacing: 14) {
                            ForEach(bible.storyArcs) { arc in
                                let node = BibleGraphNode(
                                    id: "arc-\(arc.id)", kind: .arc, title: arc.title,
                                    subtitle: arc.summary, badge: arc.phase, defaultPosition: .zero, refId: arc.id
                                )
                                compactSummaryCard(
                                    icon: "film",
                                    title: arc.title,
                                    badge: arc.phase,
                                    bodyText: arc.summary,
                                    footText: arc.payoff.isEmpty ? arc.conflict : "反转：\(arc.payoff)",
                                    selected: listSelection == .node(node),
                                    palette: p,
                                    onTap: { listSelection = .node(node) },
                                    onDelete: {
                                        if listSelection == .node(node) { listSelection = nil }
                                        state.mutateCurrentProject { $0.worldBible.storyArcs.removeAll { $0.id == arc.id } }
                                    }
                                )
                            }
                        }
                    }
                }

                if (section == "all" || section == "foreshadowing") && !bible.foreshadowings.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        sectionHeader(title: "伏笔与铺垫", count: bible.foreshadowings.count, palette: p, onAdd: addForeshadowing)
                        LazyVGrid(columns: cols, spacing: 14) {
                            ForEach(bible.foreshadowings) { fs in
                                let node = BibleGraphNode(
                                    id: "fs-\(fs.id)", kind: .foreshadowing, title: fs.title,
                                    subtitle: fs.clue, badge: statusLabel(fs.status), defaultPosition: .zero, refId: fs.id
                                )
                                compactSummaryCard(
                                    icon: "eye",
                                    title: fs.title,
                                    badge: statusLabel(fs.status),
                                    bodyText: fs.clue,
                                    footText: fs.payoffAt.isEmpty ? fs.setupAt : "回收：\(fs.payoffAt)",
                                    selected: listSelection == .node(node),
                                    palette: p,
                                    onTap: { listSelection = .node(node) },
                                    onBadgeTap: { cycleForeshadowStatus(fs.id) },
                                    onDelete: {
                                        if listSelection == .node(node) { listSelection = nil }
                                        state.mutateCurrentProject { $0.worldBible.foreshadowings.removeAll { $0.id == fs.id } }
                                    }
                                )
                            }
                        }
                    }
                }

                if (section == "all" || section == "culture") && !bible.cultureRefs.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        sectionHeader(title: "文化考据与视觉转译", count: bible.cultureRefs.count, palette: p, onAdd: addCulture)
                        LazyVGrid(columns: cols, spacing: 14) {
                            ForEach(bible.cultureRefs) { cul in
                                let node = BibleGraphNode(
                                    id: "cul-\(cul.id)", kind: .culture, title: cul.motif.isEmpty ? cul.origin : cul.motif,
                                    subtitle: cul.visualElements, badge: cul.origin, defaultPosition: .zero, refId: cul.id
                                )
                                compactSummaryCard(
                                    icon: "sparkles",
                                    title: cul.motif.isEmpty ? cul.origin : cul.motif,
                                    badge: cul.origin,
                                    bodyText: cul.visualElements,
                                    footText: cul.storyIntegration,
                                    selected: listSelection == .node(node),
                                    palette: p,
                                    onTap: { listSelection = .node(node) },
                                    onDelete: {
                                        if listSelection == .node(node) { listSelection = nil }
                                        state.mutateCurrentProject { $0.worldBible.cultureRefs.removeAll { $0.id == cul.id } }
                                    }
                                )
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 24)
        }
    }

    private func premiseCompactSection(proj: DramaProject, bible: WorldBible, palette p: AnimaPalette) -> some View {
        let node = BibleGraphNode(
            id: "premise-core", kind: .premise, title: proj.title,
            subtitle: bible.premise, badge: "总纲", defaultPosition: .zero, refId: "premise"
        )
        return HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text("世界观总纲")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(p.muted)
                Text(bible.premise.isEmpty ? "点击编辑世界观总纲…" : bible.premise)
                    .font(.system(size: 13.5))
                    .foregroundStyle(p.body)
                    .lineLimit(3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider().frame(height: 54).overlay(p.edge)

            VStack(alignment: .leading, spacing: 5) {
                Text("核心法则与力量代价")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(p.muted)
                Text(bible.powerRules.isEmpty ? "点击编辑力量规则…" : bible.powerRules)
                    .font(.system(size: 13.5))
                    .foregroundStyle(p.body)
                    .lineLimit(3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .animaInnerCard(p, selected: listSelection == .node(node), cornerRadius: 12)
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .onTapGesture { listSelection = .node(node) }
    }

    /// Strict bounded compact card: never overflows column width, click to view/edit full floating card
    private func compactSummaryCard(
        icon: String,
        title: String,
        badge: String,
        bodyText: String,
        footText: String,
        selected: Bool,
        palette p: AnimaPalette,
        onTap: @escaping () -> Void,
        onBadgeTap: (() -> Void)? = nil,
        onDelete: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 11.5))
                    .foregroundStyle(p.secondary)
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(p.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                GlassIconButton(systemImage: "trash", palette: p, size: 22, iconSize: 10.5, helpText: "删除", action: onDelete)
            }

            if !badge.isEmpty {
                if let onBadgeTap {
                    Button(action: onBadgeTap) {
                        Text(badge)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(p.secondary)
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(p.soft)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(badge)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(p.secondary)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(p.soft)
                        .clipShape(Capsule())
                }
            }

            if !bodyText.isEmpty {
                Text(bodyText)
                    .font(.system(size: 13))
                    .foregroundStyle(p.body)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !footText.isEmpty {
                Text(footText)
                    .font(.system(size: 12))
                    .foregroundStyle(p.muted)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .animaInnerCard(p, selected: selected, cornerRadius: 12)
        .clipped()
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .onTapGesture(perform: onTap)
    }

    private func sectionHeader(title: String, count: Int, palette p: AnimaPalette, onAdd: @escaping () -> Void) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(p.ink)
            Text("\(count)")
                .font(.system(size: 12))
                .foregroundStyle(p.muted)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(p.subtle)
                .clipShape(Capsule())
            Spacer()
            GlassIconButton(systemImage: "plus", palette: p, size: 24, iconSize: 11.5, helpText: "新增\(title)卡片", action: onAdd)
        }
    }

    // MARK: - Helpers

    private func statusLabel(_ s: String) -> String {
        switch s {
        case "planted": return "已埋设"
        case "resolved": return "已回收"
        default: return "待埋设"
        }
    }

    private func cycleForeshadowStatus(_ id: String) {
        state.mutateCurrentProject { p in
            guard let i = p.worldBible.foreshadowings.firstIndex(where: { $0.id == id }) else { return }
            let cur = p.worldBible.foreshadowings[i].status
            p.worldBible.foreshadowings[i].status = cur == "planned" ? "planted" : (cur == "planted" ? "resolved" : "planned")
        }
    }

    private func addArc() {
        state.mutateCurrentProject { p in
            p.worldBible.storyArcs.append(StoryArcItem(phase: "第 \(p.worldBible.storyArcs.count + 1) 幕", title: "新阶段"))
        }
    }

    private func addForeshadowing() {
        state.mutateCurrentProject { p in
            p.worldBible.foreshadowings.append(ForeshadowingItem(title: "新伏笔"))
        }
    }

    private func addRelation() {
        state.mutateCurrentProject { p in
            p.worldBible.characterRelations.append(CharacterRelationItem(sourceName: "角色A", targetName: "角色B", relationType: "羁绊"))
        }
    }

    private func addFaction() {
        state.mutateCurrentProject { p in
            p.worldBible.factions.append(FactionItem(name: "新组织"))
        }
    }

    private func addCulture() {
        state.mutateCurrentProject { p in
            p.worldBible.cultureRefs.append(CultureRefItem(origin: "古希腊神话", motif: "新母题"))
        }
    }
}

// MARK: - AI World Bible Generator Sheet

struct AIWorldBibleSheet: View {
    @ObservedObject var state: AppState
    @State private var idea: String = ""
    @State private var cultures: String = "古希腊悲剧宿命与神话原型 + 东亚志怪与器灵美学"
    @State private var tone: String = "冷峻克制、强铺垫与后期高能反转，电影级连载质感"

    var body: some View {
        let p = state.palette
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("AI 推演世界观与总剧情")
                    .font(.system(size: 16.5, weight: .semibold))
                    .foregroundStyle(p.ink)
                Spacer()
                GlassIconButton(systemImage: "xmark", palette: p, size: 26, iconSize: 12) {
                    if !state.generatingBible { state.showWorldBibleSheet = false }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("核心脑洞 / 剧情想法")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(p.secondary)
                    Spacer()
                    VoiceDictationChip(voice: state.voice, target: .worldBibleIdea, palette: p, text: $idea)
                }
                ZStack(alignment: .topLeading) {
                    if idea.isEmpty {
                        Text("描述你的故事核心设定、力量规则、想埋的铺垫或角色方向…")
                            .font(.system(size: 14))
                            .foregroundStyle(p.muted)
                            .padding(11)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $idea)
                        .font(.system(size: 14))
                        .foregroundStyle(p.ink)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(height: 110)
                }
                .background(p.subtle)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("参考文化与母题")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(p.secondary)
                TextField("例如：古希腊悲剧、山海经、赛博朋克、青铜祭祀", text: $cultures)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .padding(10)
                    .background(p.subtle)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("整体基调与画风方向")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(p.secondary)
                TextField("可选", text: $tone)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .padding(10)
                    .background(p.subtle)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            if state.generatingBible {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(state.bibleStatus.isEmpty ? "正在推演总剧情线、伏笔、人物/组织关系与文化考据…" : state.bibleStatus)
                        .font(.system(size: 13))
                        .foregroundStyle(p.ink)
                    Spacer()
                }
                .padding(10)
                .background(p.selected)
                .clipShape(RoundedRectangle(cornerRadius: 9))
            }

            if let err = state.bibleError {
                Text(err)
                    .font(.system(size: 12.5))
                    .foregroundStyle(p.danger)
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(p.dangerSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
            }

            HStack {
                Text("生成后自动呈现为关系图谱卡片并落盘 00_世界观/")
                    .font(.system(size: 12))
                    .foregroundStyle(p.muted)
                Spacer()
                if state.generatingBible {
                    GlassPillButton(title: "停止", systemImage: "stop.fill", palette: p, destructive: true) {
                        state.cancelWorldBibleGeneration()
                    }
                } else {
                    GlassPillButton(title: "取消", palette: p) {
                        state.showWorldBibleSheet = false
                    }
                    GlassPillButton(
                        title: "开始推演上卡",
                        systemImage: "sparkles",
                        palette: p,
                        prominent: true,
                        disabled: idea.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ) {
                        state.generateWorldBibleWithAI(idea: idea, cultures: cultures, tone: tone)
                    }
                }
            }
        }
        .padding(22)
        .frame(width: 540)
        .background(p.isDark ? Color(red: 0.085, green: 0.09, blue: 0.105) : Color.white)
    }
}
