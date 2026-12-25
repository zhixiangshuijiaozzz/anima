import SwiftUI

/// Dedicated UI Sheet for Project AI Memory & Hard Creative Rules.
/// Synced two-way with `00_世界观/ai_memory.md` so both the user and the AI Director can read & update it,
/// and injected at top priority into WorldBible, Script, Breakdown, Chat, and Image prompts.
struct AIMemorySheet: View {
    @ObservedObject var state: AppState
    @State private var forbiddenText: String = ""
    @State private var preferredText: String = ""
    @State private var memoryText: String = ""

    private let quickForbiddenPresets: [(label: String, rule: String)] = [
        ("禁止古风/古偶", "严禁古风、古偶、武侠、仙侠、朝廷皇权、江湖门派及“大人/臣/天子/之下/九鼎/司命”等古代官僚或文言套路；整体设定、服饰、建筑、剧情与台词均为现代/架空动漫质感。"),
        ("禁止古风人名", "严禁给任何角色起古风/网文生僻字人名（如沈/苏/谢/裴/玄/墨/渊/傩等）；人名必须像《海贼王》《火影》《斩神》《时光代理人》一样自然、顺口、现代或利落架空，喊出来顺嘴。"),
        ("禁止说教与水剧情", "严禁大段空洞世界观说教、流水账日常和降智台词；每集必须有强冲突、画面视觉奇观与结尾反转钩子。"),
        ("禁止古装画面", "生图与分镜严禁出现古代官服、长袍马褂、古风发髻、雕花古代宫殿或水墨武侠元素。")
    ]

    var body: some View {
        let p = state.palette
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: "brain")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(p.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text("AI 记忆与创作红线")
                        .font(.system(size: 16.5, weight: .semibold))
                        .foregroundStyle(p.ink)
                    Text("每次推演世界观、写剧本、拆镜、对话与生图均置顶强制遵循 · 双向同步 00_世界观/ai_memory.md")
                        .font(.system(size: 12))
                        .foregroundStyle(p.muted)
                }
                Spacer()
                GlassIconButton(systemImage: "xmark", palette: p, size: 26, iconSize: 12) {
                    saveAndClose()
                }
            }

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    // 1. Forbidden Red Lines
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Label("严禁事项（绝对不要做什么）", systemImage: "nosign")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(p.ink)
                            Spacer()
                            VoiceDictationChip(voice: state.voice, target: .worldBibleIdea, palette: p, text: $forbiddenText)
                        }

                        // One-click red line chips
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(quickForbiddenPresets, id: \.label) { preset in
                                    let exists = forbiddenText.contains(preset.rule.prefix(10))
                                    Button {
                                        if !exists {
                                            if forbiddenText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                                forbiddenText = "- \(preset.rule)"
                                            } else {
                                                forbiddenText += "\n- \(preset.rule)"
                                            }
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: exists ? "checkmark" : "plus")
                                                .font(.system(size: 10, weight: .semibold))
                                            Text(preset.label)
                                                .font(.system(size: 12, weight: .medium))
                                        }
                                        .foregroundStyle(exists ? p.positive : p.secondary)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(p.soft)
                                        .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        ZStack(alignment: .topLeading) {
                            if forbiddenText.isEmpty {
                                Text("写下你绝对不想让 AI 出现的风格、人名、套路、剧情方向或画风禁忌…")
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(p.muted)
                                    .padding(10)
                                    .allowsHitTesting(false)
                            }
                            TextEditor(text: $forbiddenText)
                                .font(.system(size: 13.5))
                                .foregroundStyle(p.ink)
                                .scrollContentBackground(.hidden)
                                .padding(7)
                                .frame(minHeight: 96)
                        }
                        .background(p.subtle)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .padding(12)
                    .animaInnerCard(p, cornerRadius: 12)

                    // 2. Fixed Preferred Directives
                    VStack(alignment: .leading, spacing: 7) {
                        Label("固定要求（始终坚持做什么）", systemImage: "checkmark.seal")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(p.ink)

                        ZStack(alignment: .topLeading) {
                            if preferredText.isEmpty {
                                Text("例如：现代都市异能/轻架空奇幻质感、命名自然顺口、强伏笔与后期反转、台词犀利克制有电影感…")
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(p.muted)
                                    .padding(10)
                                    .allowsHitTesting(false)
                            }
                            TextEditor(text: $preferredText)
                                .font(.system(size: 13.5))
                                .foregroundStyle(p.ink)
                                .scrollContentBackground(.hidden)
                                .padding(7)
                                .frame(minHeight: 84)
                        }
                        .background(p.subtle)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .padding(12)
                    .animaInnerCard(p, cornerRadius: 12)

                    // 3. Long-Term Memory (Editable by both User and AI)
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Label("长期项目记忆（AI 可直接对话更新）", systemImage: "sparkles.rectangle.stack")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(p.ink)
                            Spacer()
                            Text("你可以直接对导演台说「把这个记住 / 改一下记忆」")
                                .font(.system(size: 11.5))
                                .foregroundStyle(p.muted)
                        }

                        ZStack(alignment: .topLeading) {
                            if memoryText.isEmpty {
                                Text("记录已拍板的核心人设、叙事基调、重要共识；在右侧导演台让 AI 修改记忆时，这里会自动同步更新…")
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(p.muted)
                                    .padding(10)
                                    .allowsHitTesting(false)
                            }
                            TextEditor(text: $memoryText)
                                .font(.system(size: 13.5))
                                .foregroundStyle(p.ink)
                                .scrollContentBackground(.hidden)
                                .padding(7)
                                .frame(minHeight: 84)
                        }
                        .background(p.subtle)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .padding(12)
                    .animaInnerCard(p, cornerRadius: 12)
                }
            }

            // Footer Actions
            HStack(spacing: 8) {
                GlassPillButton(
                    title: "让 AI 按红线排查当前设定",
                    systemImage: "wand.and.stars",
                    palette: p,
                    compact: true,
                    helpText: "保存记忆后，让右侧 AI 导演立刻按最新红线检查并改造现有世界观/组织/剧情里的违禁元素"
                ) {
                    saveChanges()
                    state.showAIMemorySheet = false
                    state.sendDirectorMessage(
                        rawPrompt: "请严格对照我刚刚保存的 `00_世界观/ai_memory.md`（最高优先级红线与偏好），帮我全面排查当前世界观、组织名、地名、剧情线与角色设定中所有违反红线（比如古风、朝廷皇权、古偶腔、生僻词）的地方，给出彻底现代化/去古风的改造方案并直接更新文件。",
                        displayPrompt: "按 AI 记忆红线排查并去古风改造当前设定"
                    )
                }

                Spacer()

                GlassPillButton(title: "取消", palette: p) {
                    state.showAIMemorySheet = false
                }
                GlassPillButton(title: "保存记忆", systemImage: "checkmark", palette: p, prominent: true) {
                    saveAndClose()
                }
            }
        }
        .padding(20)
        .frame(width: 620, height: 600)
        .background(p.isDark ? Color(red: 0.085, green: 0.09, blue: 0.105) : Color.white)
        .onAppear {
            if let mem = state.currentProject?.aiMemory {
                forbiddenText = mem.forbiddenRules
                preferredText = mem.preferredRules
                memoryText = mem.longTermMemory
            }
        }
    }

    private func saveChanges() {
        let next = ProjectAIMemory(
            forbiddenRules: forbiddenText.trimmingCharacters(in: .whitespacesAndNewlines),
            preferredRules: preferredText.trimmingCharacters(in: .whitespacesAndNewlines),
            longTermMemory: memoryText.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        state.mutateCurrentProject { $0.aiMemory = next }
        state.flushSaveImmediately()
        state.showToast("AI 记忆与创作红线已保存并写入 00_世界观/ai_memory.md")
    }

    private func saveAndClose() {
        saveChanges()
        state.showAIMemorySheet = false
    }
}
