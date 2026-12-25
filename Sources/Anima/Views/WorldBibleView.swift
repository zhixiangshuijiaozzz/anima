import SwiftUI

struct WorldBibleView: View {
    @ObservedObject var state: AppState
    @State private var section: String = "all" // all | arcs | foreshadowing | relations | factions | culture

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
                            GlassOption(id: "arcs", label: "剧情线 \(bible.storyArcs.count)"),
                            GlassOption(id: "foreshadowing", label: "伏笔 \(bible.foreshadowings.count)"),
                            GlassOption(id: "relations", label: "人物关系 \(bible.characterRelations.count)"),
                            GlassOption(id: "factions", label: "组织 \(bible.factions.count)"),
                            GlassOption(id: "culture", label: "文化 \(bible.cultureRefs.count)")
                        ],
                        palette: p
                    )

                    Spacer()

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
                    VStack(spacing: 14) {
                        Image(systemName: "book.pages")
                            .font(.system(size: 32, weight: .light))
                            .foregroundStyle(p.muted)
                        Text("尚未构建世界观与总剧情")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(p.ink)
                        Text("让 AI 一次推演总剧情线、前期铺垫与反转、人物关系、组织势力及希腊/东方文化考据，并自动生成结构化卡片。")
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
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 20) {
                            // 1. Premise & Power Rules (shown on 'all')
                            if section == "all" {
                                premiseSection(proj: proj, bible: bible, palette: p)
                            }

                            // 2. Story Arcs
                            if (section == "all" || section == "arcs") && (!bible.storyArcs.isEmpty || section == "arcs") {
                                storyArcsSection(arcs: bible.storyArcs, palette: p)
                            }

                            // 3. Foreshadowings
                            if (section == "all" || section == "foreshadowing") && (!bible.foreshadowings.isEmpty || section == "foreshadowing") {
                                foreshadowingSection(items: bible.foreshadowings, palette: p)
                            }

                            // 4. Character Relations
                            if (section == "all" || section == "relations") && (!bible.characterRelations.isEmpty || section == "relations") {
                                relationsSection(items: bible.characterRelations, palette: p)
                            }

                            // 5. Factions
                            if (section == "all" || section == "factions") && (!bible.factions.isEmpty || section == "factions") {
                                factionsSection(items: bible.factions, palette: p)
                            }

                            // 6. Cultural References
                            if (section == "all" || section == "culture") && (!bible.cultureRefs.isEmpty || section == "culture") {
                                cultureSection(items: bible.cultureRefs, palette: p)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 4)
                        .padding(.bottom, 20)
                    }
                }
            }
        }
        .animaCard(p)
    }

    // MARK: - Sections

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

    private func premiseSection(proj: DramaProject, bible: WorldBible, palette p: AnimaPalette) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("世界观总纲")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(p.secondary)
                TextEditor(
                    text: Binding(
                        get: { state.currentProject?.worldBible.premise ?? "" },
                        set: { val in state.mutateCurrentProject { $0.worldBible.premise = val } }
                    )
                )
                .font(.system(size: 13.5))
                .foregroundStyle(p.ink)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 78)
            }
            .padding(12)
            .frame(maxWidth: .infinity)
            .animaInnerCard(p, cornerRadius: 12)

            VStack(alignment: .leading, spacing: 6) {
                Text("核心法则与力量代价")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(p.secondary)
                TextEditor(
                    text: Binding(
                        get: { state.currentProject?.worldBible.powerRules ?? "" },
                        set: { val in state.mutateCurrentProject { $0.worldBible.powerRules = val } }
                    )
                )
                .font(.system(size: 13.5))
                .foregroundStyle(p.ink)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 78)
            }
            .padding(12)
            .frame(maxWidth: .infinity)
            .animaInnerCard(p, cornerRadius: 12)
        }
    }

    private func storyArcsSection(arcs: [StoryArcItem], palette p: AnimaPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(title: "整体剧情线", count: arcs.count, palette: p, onAdd: addArc)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 12)], spacing: 12) {
                ForEach(arcs) { arc in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            TextField(
                                "阶段",
                                text: bindingArc(arc.id, \.phase)
                            )
                            .textFieldStyle(.plain)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(p.ink)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(p.selected)
                            .clipShape(Capsule())
                            .fixedSize()

                            TextField("阶段标题", text: bindingArc(arc.id, \.title))
                                .textFieldStyle(.plain)
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundStyle(p.ink)

                            Spacer()

                            GlassIconButton(systemImage: "trash", palette: p, size: 22, iconSize: 11, helpText: "删除") {
                                state.mutateCurrentProject { $0.worldBible.storyArcs.removeAll { $0.id == arc.id } }
                            }
                        }

                        editableRow(label: "剧情推进", text: bindingArc(arc.id, \.summary), palette: p)
                        editableRow(label: "核心冲突", text: bindingArc(arc.id, \.conflict), palette: p)
                        editableRow(label: "铺垫伏笔", text: bindingArc(arc.id, \.foreshadowing), palette: p)
                        editableRow(label: "反转回收", text: bindingArc(arc.id, \.payoff), palette: p)
                    }
                    .padding(13)
                    .animaInnerCard(p, cornerRadius: 12)
                }
            }
        }
    }

    private func foreshadowingSection(items: [ForeshadowingItem], palette p: AnimaPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(title: "伏笔与铺垫", count: items.count, palette: p, onAdd: addForeshadowing)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12)], spacing: 12) {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            TextField("伏笔名", text: bindingForeshadow(item.id, \.title))
                                .textFieldStyle(.plain)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(p.ink)
                            Spacer()
                            Button {
                                cycleForeshadowStatus(item.id)
                            } label: {
                                Text(statusLabel(item.status))
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(item.status == "resolved" ? p.positive : p.secondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(p.soft)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)

                            GlassIconButton(systemImage: "trash", palette: p, size: 22, iconSize: 11) {
                                state.mutateCurrentProject { $0.worldBible.foreshadowings.removeAll { $0.id == item.id } }
                            }
                        }

                        editableRow(label: "埋设位置", text: bindingForeshadow(item.id, \.setupAt), palette: p)
                        editableRow(label: "画面线索", text: bindingForeshadow(item.id, \.clue), palette: p)
                        editableRow(label: "回收真相", text: bindingForeshadow(item.id, \.payoffAt), palette: p)
                    }
                    .padding(13)
                    .animaInnerCard(p, cornerRadius: 12)
                }
            }
        }
    }

    private func relationsSection(items: [CharacterRelationItem], palette p: AnimaPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(title: "人物关系", count: items.count, palette: p, onAdd: addRelation)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12)], spacing: 12) {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            TextField("角色A", text: bindingRelation(item.id, \.sourceName))
                                .textFieldStyle(.plain)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(p.ink)
                                .fixedSize()

                            Image(systemName: "arrow.right")
                                .font(.system(size: 11))
                                .foregroundStyle(p.muted)

                            TextField("角色B", text: bindingRelation(item.id, \.targetName))
                                .textFieldStyle(.plain)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(p.ink)
                                .fixedSize()

                            TextField("关系", text: bindingRelation(item.id, \.relationType))
                                .textFieldStyle(.plain)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(p.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2.5)
                                .background(p.soft)
                                .clipShape(Capsule())
                                .fixedSize()

                            Spacer()

                            GlassIconButton(systemImage: "trash", palette: p, size: 22, iconSize: 11) {
                                state.mutateCurrentProject { $0.worldBible.characterRelations.removeAll { $0.id == item.id } }
                            }
                        }

                        editableRow(label: "关系现状", text: bindingRelation(item.id, \.description), palette: p)
                        editableRow(label: "隐藏张力", text: bindingRelation(item.id, \.secretTension), palette: p)
                    }
                    .padding(13)
                    .animaInnerCard(p, cornerRadius: 12)
                }
            }
        }
    }

    private func factionsSection(items: [FactionItem], palette p: AnimaPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(title: "组织势力与关系", count: items.count, palette: p, onAdd: addFaction)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 12)], spacing: 12) {
                ForEach(items) { fac in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            TextField("组织名", text: bindingFaction(fac.id, \.name))
                                .textFieldStyle(.plain)
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundStyle(p.ink)
                            Spacer()
                            GlassIconButton(systemImage: "trash", palette: p, size: 22, iconSize: 11) {
                                state.mutateCurrentProject { $0.worldBible.factions.removeAll { $0.id == fac.id } }
                            }
                        }

                        if !fac.keyMembers.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 5) {
                                    ForEach(fac.keyMembers, id: \.self) { m in
                                        Text(m)
                                            .font(.system(size: 12))
                                            .foregroundStyle(p.secondary)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 2.5)
                                            .background(p.subtle)
                                            .clipShape(Capsule())
                                    }
                                }
                            }
                        }

                        editableRow(label: "信条立场", text: bindingFaction(fac.id, \.ideology), palette: p)
                        editableRow(label: "力量体系", text: bindingFaction(fac.id, \.powerSystem), palette: p)
                        editableRow(label: "势力外交", text: bindingFaction(fac.id, \.relations), palette: p)
                    }
                    .padding(13)
                    .animaInnerCard(p, cornerRadius: 12)
                }
            }
        }
    }

    private func cultureSection(items: [CultureRefItem], palette p: AnimaPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(title: "文化考据与视觉转译", count: items.count, palette: p, onAdd: addCulture)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 12)], spacing: 12) {
                ForEach(items) { cul in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            TextField("文化源流", text: bindingCulture(cul.id, \.origin))
                                .textFieldStyle(.plain)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(p.ink)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(p.selected)
                                .clipShape(Capsule())
                                .fixedSize()

                            TextField("核心母题", text: bindingCulture(cul.id, \.motif))
                                .textFieldStyle(.plain)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(p.ink)

                            Spacer()

                            GlassIconButton(systemImage: "trash", palette: p, size: 22, iconSize: 11) {
                                state.mutateCurrentProject { $0.worldBible.cultureRefs.removeAll { $0.id == cul.id } }
                            }
                        }

                        editableRow(label: "视觉符号", text: bindingCulture(cul.id, \.visualElements), palette: p)
                        editableRow(label: "剧情融合", text: bindingCulture(cul.id, \.storyIntegration), palette: p)
                    }
                    .padding(13)
                    .animaInnerCard(p, cornerRadius: 12)
                }
            }
        }
    }

    private func editableRow(label: String, text: Binding<String>, palette p: AnimaPalette) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(p.muted)
            TextField(label, text: text, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 13.5))
                .foregroundStyle(p.body)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(p.subtle)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    // MARK: - Bindings & Helpers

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

    private func bindingArc(_ id: String, _ kp: WritableKeyPath<StoryArcItem, String>) -> Binding<String> {
        Binding(
            get: { state.currentProject?.worldBible.storyArcs.first(where: { $0.id == id })?[keyPath: kp] ?? "" },
            set: { val in
                state.mutateCurrentProject { p in
                    if let i = p.worldBible.storyArcs.firstIndex(where: { $0.id == id }) {
                        p.worldBible.storyArcs[i][keyPath: kp] = val
                    }
                }
            }
        )
    }

    private func bindingForeshadow(_ id: String, _ kp: WritableKeyPath<ForeshadowingItem, String>) -> Binding<String> {
        Binding(
            get: { state.currentProject?.worldBible.foreshadowings.first(where: { $0.id == id })?[keyPath: kp] ?? "" },
            set: { val in
                state.mutateCurrentProject { p in
                    if let i = p.worldBible.foreshadowings.firstIndex(where: { $0.id == id }) {
                        p.worldBible.foreshadowings[i][keyPath: kp] = val
                    }
                }
            }
        )
    }

    private func bindingRelation(_ id: String, _ kp: WritableKeyPath<CharacterRelationItem, String>) -> Binding<String> {
        Binding(
            get: { state.currentProject?.worldBible.characterRelations.first(where: { $0.id == id })?[keyPath: kp] ?? "" },
            set: { val in
                state.mutateCurrentProject { p in
                    if let i = p.worldBible.characterRelations.firstIndex(where: { $0.id == id }) {
                        p.worldBible.characterRelations[i][keyPath: kp] = val
                    }
                }
            }
        )
    }

    private func bindingFaction(_ id: String, _ kp: WritableKeyPath<FactionItem, String>) -> Binding<String> {
        Binding(
            get: { state.currentProject?.worldBible.factions.first(where: { $0.id == id })?[keyPath: kp] ?? "" },
            set: { val in
                state.mutateCurrentProject { p in
                    if let i = p.worldBible.factions.firstIndex(where: { $0.id == id }) {
                        p.worldBible.factions[i][keyPath: kp] = val
                    }
                }
            }
        )
    }

    private func bindingCulture(_ id: String, _ kp: WritableKeyPath<CultureRefItem, String>) -> Binding<String> {
        Binding(
            get: { state.currentProject?.worldBible.cultureRefs.first(where: { $0.id == id })?[keyPath: kp] ?? "" },
            set: { val in
                state.mutateCurrentProject { p in
                    if let i = p.worldBible.cultureRefs.firstIndex(where: { $0.id == id }) {
                        p.worldBible.cultureRefs[i][keyPath: kp] = val
                    }
                }
            }
        )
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
                Text("生成后自动呈现为结构化卡片并落盘 00_世界观/")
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
