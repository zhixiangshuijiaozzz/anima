import AppKit
import Combine
import Foundation
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    @Published var config: AppConfig
    @Published var currentProject: DramaProject? = nil
    @Published var activeEpisodeId: String = ""
    @Published var selectedShotId: String? = nil

    @Published var activeTab: ActivityTab = .storyboard
    @Published var directorOpen: Bool = true
    @Published var showAIScriptSheet: Bool = false
    @Published var showWorldBibleSheet: Bool = false
    @Published var showAIMemorySheet: Bool = false

    @Published var env: EnvDiagnostics = EnvDiagnostics()
    @Published var models: [AgyModelInfo] = []
    @Published var loadingModels: Bool = false
    @Published var selectedModel: String = "gemini-4-neon-high"
    @Published var selectedEffort: String = "medium"

    @Published var streamingDirector: Bool = false
    @Published var breakingDown: Bool = false
    @Published var breakdownStatus: String = ""
    @Published var creatingScript: Bool = false
    @Published var createScriptStatus: String = ""
    @Published var createScriptError: String? = nil
    @Published var generatingBible: Bool = false
    @Published var bibleStatus: String = ""
    @Published var bibleError: String? = nil
    @Published var toastMessage: String? = nil

    @Published var pendingDirectorAttachment: AttachedImage? = nil
    @Published var directorDraftText: String = ""

    let voice = VoiceControlService()
    private var voiceCancellable: AnyCancellable? = nil
    private var draftPrefixBeforeVoice: String = ""

    private var activeChatRequestId: String? = nil
    private var activeBreakdownRequestId: String? = nil
    private var activeScriptRequestId: String? = nil
    private var activeBibleRequestId: String? = nil
    private var saveWorkItem: DispatchWorkItem? = nil
    private var chatSaveWorkItem: DispatchWorkItem? = nil

    var palette: AnimaPalette {
        AnimaPalette(isDark: config.isDarkMode)
    }

    var workspaceURL: URL? {
        guard let path = currentProject?.workspacePath, !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    var currentEpisodeIndex: Int? {
        guard let proj = currentProject else { return nil }
        return proj.episodes.firstIndex { $0.id == activeEpisodeId } ?? (proj.episodes.isEmpty ? nil : 0)
    }

    var currentEpisode: EpisodeItem? {
        guard let proj = currentProject, let epIdx = currentEpisodeIndex else { return nil }
        return proj.episodes[epIdx]
    }

    var selectedShot: ShotItem? {
        guard let ep = currentEpisode else { return nil }
        if let sid = selectedShotId, let found = ep.shots.first(where: { $0.id == sid }) {
            return found
        }
        return ep.shots.first
    }

    var selectedModelDisplayName: String {
        models.first(where: { $0.id == selectedModel })?.name ?? selectedModel
    }

    init() {
        let loadedCfg = ProjectStore.shared.loadConfig()
        self.config = loadedCfg
        self.selectedModel = loadedCfg.agy.defaultModel
        self.selectedEffort = loadedCfg.agy.defaultEffort

        self.voiceCancellable = voice.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }

        // Restore last workspace ONLY if it still exists on disk; never generate fake sample data!
        if !loadedCfg.lastWorkspacePath.isEmpty,
           FileManager.default.fileExists(atPath: loadedCfg.lastWorkspacePath) {
            let url = URL(fileURLWithPath: loadedCfg.lastWorkspacePath, isDirectory: true)
            if let proj = try? ProjectStore.shared.openOrInitializeWorkspace(at: url) {
                self.currentProject = proj
                self.activeEpisodeId = proj.episodes.first?.id ?? ""
                self.selectedShotId = proj.episodes.first?.shots.first?.id
            }
        }

        Task {
            await refreshEnvironment()
            await refreshModels()
        }
    }

    func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            if toastMessage == message {
                toastMessage = nil
            }
        }
    }

    func refreshEnvironment() async {
        env = await AgyRunner.shared.diagnoseEnvironment()
    }

    func refreshModels() async {
        loadingModels = true
        let list = await AgyRunner.shared.fetchModels()
        if !list.isEmpty {
            models = list
        }
        loadingModels = false
    }

    func saveConfig(_ next: AppConfig) {
        config = next
        selectedModel = next.agy.defaultModel
        selectedEffort = next.agy.defaultEffort
        ProjectStore.shared.saveConfig(next)
        showToast("设置已保存")
    }

    func toggleTheme() {
        config.isDarkMode.toggle()
        ProjectStore.shared.saveConfig(config)
    }

    // MARK: - Workspace Folder Management

    func chooseWorkspaceFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "设为工作文件夹"
        panel.message = "选择或新建一个本地文件夹，所有剧本、三视图、分镜与导出成片都将保存在此目录中。"
        if panel.runModal() == .OK, let url = panel.url {
            openWorkspace(at: url)
        }
    }

    func openWorkspace(at url: URL) {
        do {
            let proj = try ProjectStore.shared.openOrInitializeWorkspace(at: url)
            currentProject = proj
            activeEpisodeId = proj.episodes.first?.id ?? ""
            selectedShotId = proj.episodes.first?.shots.first?.id
            activeTab = .storyboard

            // Remember in recent workspaces
            var recents = config.recentWorkspaces.filter { $0.path != url.path }
            recents.insert(
                WorkspaceRecord(path: url.path, title: proj.title, lastOpenedAt: Date().timeIntervalSince1970),
                at: 0
            )
            config.recentWorkspaces = Array(recents.prefix(10))
            config.lastWorkspacePath = url.path
            ProjectStore.shared.saveConfig(config)
            showToast("已打开工作区：\(url.lastPathComponent)")
        } catch {
            showToast("打开文件夹失败：\(error.localizedDescription)")
        }
    }

    func reloadCurrentWorkspaceFromDisk() {
        guard let url = workspaceURL else { return }
        if let reloaded = try? ProjectStore.shared.openOrInitializeWorkspace(at: url) {
            currentProject = reloaded
            if !reloaded.episodes.contains(where: { $0.id == activeEpisodeId }) {
                activeEpisodeId = reloaded.episodes.first?.id ?? ""
            }
            showToast("已从文件夹重新同步")
        }
    }

    func closeWorkspace() {
        currentProject = nil
        activeEpisodeId = ""
        selectedShotId = nil
        config.lastWorkspacePath = ""
        ProjectStore.shared.saveConfig(config)
    }

    func revealWorkspaceInFinder() {
        guard let url = workspaceURL else { return }
        NSWorkspace.shared.open(url)
    }

    func mutateCurrentProject(_ update: (inout DramaProject) -> Void) {
        guard var proj = currentProject else { return }
        update(&proj)
        proj.updatedAt = Date().timeIntervalSince1970
        currentProject = proj

        // Keep recent title fresh
        if let rIdx = config.recentWorkspaces.firstIndex(where: { $0.path == proj.workspacePath }) {
            config.recentWorkspaces[rIdx].title = proj.title
        }

        let snapshot = proj
        scheduleSave(snapshot)
    }

    func flushSaveImmediately() {
        saveWorkItem?.cancel()
        saveWorkItem = nil
        if let proj = currentProject {
            ProjectStore.shared.saveWorkspace(proj)
        }
    }

    private func scheduleSave(_ project: DramaProject) {
        saveWorkItem?.cancel()
        let item = DispatchWorkItem {
            ProjectStore.shared.saveWorkspace(project)
        }
        saveWorkItem = item
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    /// Updates ONLY director chat messages/session and persists ONLY `.anima/director_chat.json`.
    /// Prevents chat streaming from ever overwriting `anima.json` or `00_世界观/world_bible.json` modified by AI!
    func mutateDirectorChatOnly(_ update: (inout DramaProject) -> Void) {
        guard var proj = currentProject else { return }
        update(&proj)
        currentProject = proj

        let msgs = proj.directorMessages
        let cid = proj.directorConversationId
        let wsPath = proj.workspacePath
        chatSaveWorkItem?.cancel()
        let item = DispatchWorkItem {
            ProjectStore.shared.saveDirectorChatOnly(messages: msgs, conversationId: cid, workspacePath: wsPath)
        }
        chatSaveWorkItem = item
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.25, execute: item)
    }

    /// Hot-reloads project data (`anima.json`, `00_世界观/world_bible.json`, `01_剧本/`) from disk
    /// while preserving current in-memory director chat history and conversation ID.
    func hotReloadProjectDataFromDiskIfChanged(previousFingerprint: String) {
        guard let cur = currentProject, !cur.workspacePath.isEmpty else { return }
        let newFP = ProjectStore.shared.projectFilesFingerprint(workspacePath: cur.workspacePath)
        guard !newFP.isEmpty, newFP != previousFingerprint else { return }
        let url = URL(fileURLWithPath: cur.workspacePath, isDirectory: true)
        guard var reloaded = try? ProjectStore.shared.openOrInitializeWorkspace(at: url) else { return }
        // Preserve the freshest in-memory chat stream and conversationId
        reloaded.directorMessages = cur.directorMessages
        reloaded.directorConversationId = cur.directorConversationId
        currentProject = reloaded
        if !reloaded.episodes.contains(where: { $0.id == activeEpisodeId }) {
            activeEpisodeId = reloaded.episodes.first?.id ?? ""
        }
        if let rIdx = config.recentWorkspaces.firstIndex(where: { $0.path == reloaded.workspacePath }) {
            config.recentWorkspaces[rIdx].title = reloaded.title
        }
        showToast("已同步 AI 对工作区文件的最新修改")
    }

    // MARK: - Episode & Shot Mutations

    func addEpisode() {
        mutateCurrentProject { proj in
            let nextIndex = proj.episodes.count + 1
            let ep = EpisodeItem(
                id: String(format: "ep-%02d", nextIndex),
                index: nextIndex,
                title: "第 \(nextIndex) 集",
                script: "",
                shots: []
            )
            proj.episodes.append(ep)
            activeEpisodeId = ep.id
            selectedShotId = nil
        }
    }

    func addShot() {
        guard let epIdx = currentEpisodeIndex else { return }
        mutateCurrentProject { proj in
            let nextNum = proj.episodes[epIdx].shots.count + 1
            let shot = ShotItem(
                id: "shot-\(UUID().uuidString.prefix(6).lowercased())",
                code: String(format: "S%02d", nextNum),
                title: "镜头 \(nextNum)",
                shotType: "中景",
                cameraMove: "缓慢推轨",
                durationSec: 5,
                assetIds: [],
                visualPrompt: "",
                dialogue: "",
                sfx: "",
                keyframeUrl: "",
                videoUrl: "",
                klingTaskId: "",
                status: "draft",
                takes: []
            )
            proj.episodes[epIdx].shots.append(shot)
            selectedShotId = shot.id
        }
    }

    func updateShot(shotId: String, _ update: (inout ShotItem) -> Void) {
        guard let epIdx = currentEpisodeIndex else { return }
        mutateCurrentProject { proj in
            guard let sIdx = proj.episodes[epIdx].shots.firstIndex(where: { $0.id == shotId }) else { return }
            update(&proj.episodes[epIdx].shots[sIdx])
        }
    }

    func deleteShot(shotId: String) {
        guard let epIdx = currentEpisodeIndex else { return }
        mutateCurrentProject { proj in
            proj.episodes[epIdx].shots.removeAll { $0.id == shotId }
        }
        if selectedShotId == shotId {
            selectedShotId = currentEpisode?.shots.first?.id
        }
    }

    func moveShot(from index: Int, delta: Int) {
        guard let epIdx = currentEpisodeIndex else { return }
        mutateCurrentProject { proj in
            let target = index + delta
            guard index >= 0, index < proj.episodes[epIdx].shots.count,
                  target >= 0, target < proj.episodes[epIdx].shots.count else { return }
            let item = proj.episodes[epIdx].shots.remove(at: index)
            proj.episodes[epIdx].shots.insert(item, at: target)
        }
    }

    func bindAssetToSelectedShot(_ asset: AssetItem) {
        guard let shot = selectedShot else { return }
        updateShot(shotId: shot.id) { s in
            if !s.assetIds.contains(asset.id) {
                s.assetIds.append(asset.id)
            }
        }
        showToast("已绑定到 \(shot.code)")
    }

    func recordUpload(_ res: GitHubUploadResult) {
        mutateCurrentProject { proj in
            proj.uploads.insert(
                UploadRecord(
                    id: "up-\(UUID().uuidString.prefix(8).lowercased())",
                    name: res.name,
                    url: res.url,
                    repo: res.repo,
                    branch: res.branch,
                    repoPath: res.repoPath,
                    sha: res.sha,
                    size: res.size,
                    createdAt: Date().timeIntervalSince1970
                ),
                at: 0
            )
        }
    }

    /// Deletes a work asset image both from GitHub repo AND local project records.
    func deleteWorkUpload(_ item: UploadRecord) async {
        let ghCfg = config.github
        do {
            try await GitHubUploadService.shared.deleteFile(
                repo: item.repo,
                branch: item.branch,
                repoPath: item.repoPath,
                sha: item.sha,
                config: ghCfg
            )
            mutateCurrentProject { proj in
                proj.uploads.removeAll { $0.id == item.id }
                for i in proj.assets.indices where proj.assets[i].githubUrl == item.url {
                    proj.assets[i].githubUrl = ""
                    if proj.assets[i].imageUrl == item.url { proj.assets[i].imageUrl = "" }
                }
            }
            showToast("已从 GitHub 仓库删除 \(item.name)")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    func openDomesticKlingWithPrompt(_ promptText: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(promptText, forType: .string)
        if let url = URL(string: "https://app.klingai.com/cn/") {
            NSWorkspace.shared.open(url)
        }
        showToast("已复制提示词并打开国内可灵网页")
    }

    func pickImageFiles(allowMultiple: Bool) -> [URL] {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = allowMultiple
        panel.allowedContentTypes = [.image, .png, .jpeg, .webP, .gif]
        panel.prompt = "选择图片"
        return panel.runModal() == .OK ? panel.urls : []
    }

    // MARK: - Context Builder

    func buildProjectContext() -> String {
        guard let proj = currentProject, let ep = currentEpisode else { return "" }
        let assetsDesc = proj.assets.map { a in
            var parts = ["- [\(a.kind.label)] \(a.name)：\(a.summary)"]
            if !a.githubUrl.isEmpty { parts.append("GitHub图床: \(a.githubUrl)") }
            if !a.klingElementId.isEmpty { parts.append("Element ID: \(a.klingElementId)") }
            return parts.joined(separator: " | ")
        }.joined(separator: "\n")

        let shotDesc: String
        if let s = selectedShot {
            shotDesc = "当前聚焦分镜：\(s.code) \(s.title)（\(s.shotType) / \(s.cameraMove) / \(s.durationSec)s）\n画面词：\(s.visualPrompt)\n首图：\(s.keyframeUrl.isEmpty ? "无" : s.keyframeUrl)"
        } else {
            shotDesc = "当前无选中分镜"
        }

        let bibleSummary = buildWorldBibleContext(proj.worldBible)
        let memoryBlock = buildAIMemoryPromptBlock(proj.aiMemory)

        return """
\(memoryBlock.isEmpty ? "" : "\(memoryBlock)\n\n")当前工作文件夹：\(proj.workspacePath)
目录规范：00_世界观/（含 ai_memory.md 记忆与红线） | 01_剧本/ | 02_角色三视图/ | 03_场景与道具/ | 04_分镜首图/ | 05_视频片段/ | 06_音频与配乐/ | 07_成片导出/
漫剧名：《\(proj.title)》（画幅 \(proj.aspectRatio)）
全局画风：\(proj.visualStyle.isEmpty ? "未设定" : proj.visualStyle)
\(bibleSummary.isEmpty ? "" : "\n【世界观与总剧情设定】\n\(bibleSummary)\n")
当前集数：\(ep.title)（共 \(ep.shots.count) 镜）
资产库：
\(assetsDesc.isEmpty ? "暂无" : assetsDesc)
\(shotDesc)
"""
    }

    func buildAIMemoryPromptBlock(_ mem: ProjectAIMemory) -> String {
        guard !mem.isEmpty else { return "" }
        var lines: [String] = ["【最高优先级创作铁律与 AI 长期记忆（每次生成/改写/起名/出图必须严格遵守，绝不得偏离！）】"]
        let f = mem.forbiddenRules.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = mem.preferredRules.trimmingCharacters(in: .whitespacesAndNewlines)
        let l = mem.longTermMemory.trimmingCharacters(in: .whitespacesAndNewlines)
        if !f.isEmpty {
            lines.append("■ 严禁事项（红线禁忌，绝对禁止出现）：\n\(f)")
        }
        if !p.isEmpty {
            lines.append("■ 固定要求（必须始终坚持）：\n\(p)")
        }
        if !l.isEmpty {
            lines.append("■ 长期项目记忆：\n\(l)")
        }
        return lines.joined(separator: "\n")
    }

    func buildWorldBibleContext(_ bible: WorldBible) -> String {
        guard !bible.isEmpty else { return "" }
        var lines: [String] = []
        if !bible.premise.isEmpty { lines.append("世界观总纲：\(bible.premise)") }
        if !bible.powerRules.isEmpty { lines.append("核心法则：\(bible.powerRules)") }
        if !bible.storyArcs.isEmpty {
            let arcs = bible.storyArcs.map { "\($0.phase)「\($0.title)」：\($0.summary)（铺垫：\($0.foreshadowing)）" }.joined(separator: "；")
            lines.append("总剧情线：\(arcs)")
        }
        if !bible.foreshadowings.isEmpty {
            let fs = bible.foreshadowings.map { "\($0.title)[\($0.setupAt)→\($0.payoffAt)]：\($0.clue)" }.joined(separator: "；")
            lines.append("核心伏笔：\(fs)")
        }
        if !bible.characterRelations.isEmpty {
            let rels = bible.characterRelations.map { "\($0.sourceName)→\($0.targetName)(\($0.relationType))：\($0.description)" }.joined(separator: "；")
            lines.append("人物关系：\(rels)")
        }
        if !bible.factions.isEmpty {
            let facs = bible.factions.map { "\($0.name)(\($0.ideology))：\($0.relations)" }.joined(separator: "；")
            lines.append("组织势力：\(facs)")
        }
        if !bible.cultureRefs.isEmpty {
            let culs = bible.cultureRefs.map { "\($0.origin)-\($0.motif)：\($0.visualElements)" }.joined(separator: "；")
            lines.append("文化考据：\(culs)")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - AI World Bible & Story Arc Generation

    func generateWorldBibleWithAI(idea: String, cultures: String, tone: String) {
        guard let proj = currentProject, !generatingBible else { return }
        generatingBible = true
        bibleError = nil
        bibleStatus = "正在调用 AGY 推演世界观、总剧情线、人物/组织关系与文化考据…"
        let reqId = UUID().uuidString
        activeBibleRequestId = reqId

        let existingContext = buildWorldBibleContext(proj.worldBible)
        let memoryBlock = buildAIMemoryPromptBlock(proj.aiMemory)
        let prompt = """
\(memoryBlock.isEmpty ? "" : "\(memoryBlock)\n\n")你是一名顶级长篇漫剧总策划兼世界观架构师（擅长现代/架空奇幻叙事、神话原型转译与高张力连载剧作）。
请严格遵守上面的【最高优先级创作铁律与 AI 长期记忆】（如有严禁古风、命名风格等红线，必须 100% 彻底执行，不得夹带任何违禁元素），根据用户的核心创意与参考文化，设计并优化一整套**结构化世界观总控设定（Story Bible）**，确保有强戏剧张力、环环相扣的前期铺垫与后期反转回收。

【当前项目】《\(proj.title)》
【用户创意 / 需求】
\(idea)

【参考文化与母题（务必深度融合，而非生硬贴标签）】
\(cultures.isEmpty ? "请结合题材深度融合古希腊神话/悲剧宿命感、东亚志怪器灵美学等高级文化母题" : cultures)

【期望整体基调与风格】
\(tone.isEmpty ? "电影级质感，克制冷峻但情绪张力拉满，适合高水准 AI 漫剧连载" : tone)

\(existingContext.isEmpty ? "" : "【已有设定参考（请在此基础上深化优化）】\n\(existingContext)")

请严格按 JSON Schema 输出完整中文结构化对象：
1. projectTitle / logline / visualStyle（全局画风锁定词）
2. bible.premise（世界观总纲）与 bible.powerRules（核心力量体系与代价规则）
3. bible.storyArcs：4~5 个完整剧情阶段（从开篇铺垫到中段反转再到终局回收），每阶段必须写清核心冲突、本阶段埋设的铺垫（foreshadowing）和后续回收方向（payoff）
4. bible.foreshadowings：4~6 条精妙伏笔清单（含埋设集数、具体视觉/台词线索、回收真相）
5. bible.characterRelations：4~7 条立体人物关系（含表面关系与隐藏张力/秘密）
6. bible.factions：3~5 个核心组织势力（含信条、力量体系、代表成员、组织间结盟/暗战关系）
7. bible.cultureRefs：3~4 条文化考据卡片（拆解文化源流、哲学母题、可直接落地的服装/建筑/符号视觉元素、以及如何融入剧情规则）
8. assets：提炼核心主角/关键反派（写清三视图设定词）与标志性场景。
"""

        let wsURL = workspaceURL
        let model = selectedModel
        let effort = selectedEffort

        Task {
            do {
                let res = try await AgyRunner.shared.runStream(
                    requestId: reqId,
                    prompt: prompt,
                    model: model,
                    effort: effort,
                    conversationId: nil,
                    workingDirectory: wsURL,
                    jsonSchema: AgyRunner.worldBibleSchemaJSON,
                    disableSlashCommands: true
                ) { [weak self] ev in
                    Task { @MainActor in
                        if case .status(let txt) = ev {
                            self?.bibleStatus = txt
                        }
                    }
                }

                self.generatingBible = false
                self.activeBibleRequestId = nil
                self.bibleStatus = ""

                guard !res.cancelled else { return }
                guard let data = res.structuredOutputData else {
                    self.bibleError = "AGY 未返回世界观 JSON（片段：\(res.content.prefix(120))）"
                    return
                }
                let decoded: WorldBibleGenerationResult
                do {
                    decoded = try JSONDecoder().decode(WorldBibleGenerationResult.self, from: data)
                } catch {
                    self.bibleError = "解析世界观对象失败：\(error.localizedDescription)"
                    return
                }

                let now = Date().timeIntervalSince1970
                self.mutateCurrentProject { p in
                    if !decoded.projectTitle.isEmpty { p.title = decoded.projectTitle }
                    if !decoded.logline.isEmpty { p.logline = decoded.logline }
                    if !decoded.visualStyle.isEmpty { p.visualStyle = decoded.visualStyle }
                    p.worldBible = decoded.bible

                    var existingNames = Set(p.assets.map { $0.name.trimmingCharacters(in: .whitespaces).lowercased() })
                    for item in decoded.assets {
                        let key = item.name.trimmingCharacters(in: .whitespaces).lowercased()
                        guard !key.isEmpty, !existingNames.contains(key) else { continue }
                        existingNames.insert(key)
                        p.assets.append(
                            AssetItem(
                                id: "asset-\(UUID().uuidString.prefix(8).lowercased())",
                                kind: AssetKind(rawValue: item.kind) ?? .character,
                                name: item.name,
                                summary: item.summary,
                                prompt: item.prompt,
                                imageUrl: "",
                                githubUrl: "",
                                klingElementId: "",
                                tags: item.tags,
                                createdAt: now
                            )
                        )
                    }

                    p.directorMessages.append(
                        DirectorMessage(
                            id: "bible-\(Int(now))",
                            role: "assistant",
                            content: "已完成《\(p.title)》世界观总控推演并写入 `00_世界观/`：**\(decoded.bible.storyArcs.count) 幕剧情线** · **\(decoded.bible.foreshadowings.count) 条伏笔** · **\(decoded.bible.characterRelations.count) 组人物关系** · **\(decoded.bible.factions.count) 个组织势力** · **\(decoded.bible.cultureRefs.count) 项文化考据**，已自动上卡片呈现。",
                            thinking: "",
                            statusText: "",
                            media: [],
                            attachments: [],
                            streaming: false,
                            error: nil,
                            createdAt: now
                        )
                    )
                }

                self.showWorldBibleSheet = false
                self.activeTab = .bible
                self.showToast("世界观与剧情卡片已生成并写入 00_世界观/")
            } catch {
                self.generatingBible = false
                self.activeBibleRequestId = nil
                self.bibleStatus = ""
                self.bibleError = error.localizedDescription
            }
        }
    }

    func cancelWorldBibleGeneration() {
        if let reqId = activeBibleRequestId {
            AgyRunner.shared.cancel(requestId: reqId)
            activeBibleRequestId = nil
        }
        generatingBible = false
        bibleStatus = ""
    }

    // MARK: - AI Full Script & Project Creation Entry

    func createScriptWithAI(idea: String, genreStyle: String, aspectRatio: String, shotCount: Int, asNewEpisode: Bool) {
        guard let proj = currentProject, !creatingScript else { return }
        creatingScript = true
        createScriptError = nil
        createScriptStatus = "正在调用 AGY 生成世界观、剧本与分镜…"
        let reqId = UUID().uuidString
        activeScriptRequestId = reqId

        let bibleCtx = buildWorldBibleContext(proj.worldBible)
        let memoryBlock = buildAIMemoryPromptBlock(proj.aiMemory)
        let prompt = """
\(memoryBlock.isEmpty ? "" : "\(memoryBlock)\n\n")你是一名专业 AI 漫剧总导演兼编剧。请严格遵守上述【最高优先级创作铁律与 AI 长期记忆】，根据用户的创意与已确立的世界观总设定，直接产出一部可直接投入可灵 AI 生产的完整首集（或新一集）漫剧剧本与分镜。
\(bibleCtx.isEmpty ? "" : "\n【已确立的全剧世界观、剧情线、人物/组织关系、伏笔与文化设定（务必严格遵循并主动埋入对应伏笔！）】\n\(bibleCtx)\n")
用户本集创意与要求：
\(idea)

期望美术风格方向：\(genreStyle.isEmpty ? "根据题材自动匹配高级电影级动漫风格" : genreStyle)
画幅比例：\(aspectRatio)
目标分镜数量：\(shotCount) 个镜头（每镜 5~10 秒，起承转合紧凑，有画面冲击力和短剧爽点/钩子）

请严格按 JSON Schema 返回：
1. projectTitle / logline / visualStyle（全局画风锁定词，明确画风、光影、质感、色调）。
2. episodeTitle 与 script（完整可读剧本正文）。
3. assets：提取核心角色（prompt 要专门写成适合生成正/侧/背三视图的角色设定词）与关键场景。
4. shots：\(shotCount) 个结构化分镜（镜号 S01 起、标题、景别、运镜、时长、assetNames、可直接用于 Kling 生图/视频的高品质 visualPrompt、台词 dialogue、音效 sfx）。
全部用中文输出合法 JSON。
"""

        let wsURL = workspaceURL
        let model = selectedModel
        let effort = selectedEffort
        let existingCount = proj.episodes.count

        Task {
            do {
                let res = try await AgyRunner.shared.runStream(
                    requestId: reqId,
                    prompt: prompt,
                    model: model,
                    effort: effort,
                    conversationId: nil,
                    workingDirectory: wsURL,
                    jsonSchema: AgyRunner.aiScriptCreationSchemaJSON,
                    disableSlashCommands: true
                ) { [weak self] ev in
                    Task { @MainActor in
                        if case .status(let txt) = ev {
                            self?.createScriptStatus = txt
                        }
                    }
                }

                self.creatingScript = false
                self.activeScriptRequestId = nil
                self.createScriptStatus = ""

                guard !res.cancelled else { return }
                guard let data = res.structuredOutputData else {
                    self.createScriptError = "AGY 未返回结构化 JSON（原文片段：\(res.content.prefix(120))）"
                    return
                }
                let decoded: AIScriptCreationResult
                do {
                    decoded = try JSONDecoder().decode(AIScriptCreationResult.self, from: data)
                } catch {
                    self.createScriptError = "解析剧本 JSON 失败：\(error.localizedDescription)"
                    return
                }

                let now = Date().timeIntervalSince1970
                self.mutateCurrentProject { p in
                    if !asNewEpisode || p.visualStyle.isEmpty {
                        if !decoded.projectTitle.isEmpty { p.title = decoded.projectTitle }
                        if !decoded.logline.isEmpty { p.logline = decoded.logline }
                        if !decoded.visualStyle.isEmpty { p.visualStyle = decoded.visualStyle }
                        p.aspectRatio = aspectRatio
                    }

                    var assetIdByName: [String: String] = [:]
                    for a in p.assets {
                        assetIdByName[a.name.trimmingCharacters(in: .whitespaces).lowercased()] = a.id
                    }
                    for item in decoded.assets {
                        let key = item.name.trimmingCharacters(in: .whitespaces).lowercased()
                        guard !key.isEmpty, assetIdByName[key] == nil else { continue }
                        let created = AssetItem(
                            id: "asset-\(UUID().uuidString.prefix(8).lowercased())",
                            kind: AssetKind(rawValue: item.kind) ?? .character,
                            name: item.name,
                            summary: item.summary,
                            prompt: item.prompt,
                            imageUrl: "",
                            githubUrl: "",
                            klingElementId: "",
                            tags: item.tags,
                            createdAt: now
                        )
                        p.assets.append(created)
                        assetIdByName[key] = created.id
                    }

                    let shots: [ShotItem] = decoded.shots.enumerated().map { idx, s in
                        let ids = s.assetNames.compactMap { assetIdByName[$0.trimmingCharacters(in: .whitespaces).lowercased()] }
                        return ShotItem(
                            id: "shot-\(UUID().uuidString.prefix(6).lowercased())-\(idx)",
                            code: s.code.isEmpty ? String(format: "S%02d", idx + 1) : s.code,
                            title: s.title,
                            shotType: s.shotType,
                            cameraMove: s.cameraMove,
                            durationSec: max(1, s.durationSec),
                            assetIds: ids,
                            visualPrompt: s.visualPrompt,
                            dialogue: s.dialogue,
                            sfx: s.sfx,
                            keyframeUrl: "",
                            videoUrl: "",
                            klingTaskId: "",
                            status: "draft",
                            takes: []
                        )
                    }

                    if asNewEpisode {
                        let nextIdx = existingCount + 1
                        let newEp = EpisodeItem(
                            id: String(format: "ep-%02d", nextIdx),
                            index: nextIdx,
                            title: decoded.episodeTitle.isEmpty ? "第 \(nextIdx) 集" : decoded.episodeTitle,
                            script: decoded.script,
                            shots: shots
                        )
                        p.episodes.append(newEp)
                        self.activeEpisodeId = newEp.id
                    } else if let epIdx = self.currentEpisodeIndex, epIdx < p.episodes.count {
                        p.episodes[epIdx].title = decoded.episodeTitle.isEmpty ? p.episodes[epIdx].title : decoded.episodeTitle
                        p.episodes[epIdx].script = decoded.script
                        p.episodes[epIdx].shots = shots
                    } else {
                        let firstEp = EpisodeItem(
                            id: "ep-01",
                            index: 1,
                            title: decoded.episodeTitle.isEmpty ? "第 1 集" : decoded.episodeTitle,
                            script: decoded.script,
                            shots: shots
                        )
                        p.episodes = [firstEp]
                        self.activeEpisodeId = firstEp.id
                    }
                    self.selectedShotId = shots.first?.id
                    p.directorMessages.append(
                        DirectorMessage(
                            id: "ai-script-\(Int(now))",
                            role: "assistant",
                            content: "已生成《\(decoded.projectTitle)》**\(decoded.episodeTitle)**：写入 `01_剧本/`，创建 **\(decoded.assets.count) 个资产锚点** 与 **\(shots.count) 个分镜**。",
                            thinking: "",
                            statusText: "",
                            media: [],
                            attachments: [],
                            streaming: false,
                            error: nil,
                            createdAt: now
                        )
                    )
                }

                self.showAIScriptSheet = false
                self.activeTab = .storyboard
                self.showToast("剧本与分镜已写入工作文件夹")
            } catch {
                self.creatingScript = false
                self.activeScriptRequestId = nil
                self.createScriptStatus = ""
                self.createScriptError = error.localizedDescription
                self.showToast("AI 生成失败：\(error.localizedDescription)")
            }
        }
    }

    func cancelScriptCreation() {
        if let reqId = activeScriptRequestId {
            AgyRunner.shared.cancel(requestId: reqId)
            activeScriptRequestId = nil
        }
        creatingScript = false
        createScriptStatus = ""
    }

    // MARK: - AGY Director Streaming Chat

    func sendDirectorMessage(rawPrompt: String, displayPrompt: String, attachments: [AttachedImage] = []) {
        guard let proj = currentProject, !streamingDirector else { return }
        directorOpen = true
        streamingDirector = true

        let now = Date().timeIntervalSince1970
        let userMsg = DirectorMessage(
            id: "u-\(UUID().uuidString.prefix(8))",
            role: "user",
            content: displayPrompt,
            thinking: "",
            statusText: "",
            media: [],
            attachments: attachments,
            streaming: false,
            error: nil,
            createdAt: now
        )
        let assistantId = "a-\(UUID().uuidString.prefix(8))"
        let assistantMsg = DirectorMessage(
            id: assistantId,
            role: "assistant",
            content: "",
            thinking: "",
            statusText: "正在启动本机 AGY CLI…",
            media: [],
            attachments: [],
            streaming: true,
            error: nil,
            createdAt: now + 0.001
        )

        mutateDirectorChatOnly { p in
            p.directorMessages.append(userMsg)
            p.directorMessages.append(assistantMsg)
        }

        let reqId = UUID().uuidString
        activeChatRequestId = reqId

        // Flush any pending user UI edit before AI runs, then snapshot disk fingerprint to detect AI file edits
        if saveWorkItem != nil {
            flushSaveImmediately()
        }
        let diskFingerprintBeforeAI = ProjectStore.shared.projectFilesFingerprint(workspacePath: proj.workspacePath)

        let composedPrompt = """
【当前 Anima 漫剧工作区上下文】
\(buildProjectContext())
---
你是 Anima 漫剧工作台的 AI 导演助手，统一使用中文回复。
你必须严格遵守上下文最顶部的【最高优先级创作铁律与 AI 长期记忆】，任何剧情、角色名、台词、设定、生图提示词都不得违反红线禁忌。
你当前工作目录就是用户的漫剧工作文件夹，你可以直接读写 `00_世界观/ai_memory.md`（AI 记忆与红线规则）、`anima.json`、`00_世界观/world_bible.json`、`00_世界观/world_bible.md`、`01_剧本/` 等本地文件；当用户要求“记住/禁止/修改提示词规则/更新长期记忆”时，请直接按 `## 严禁事项（红线禁忌）`、`## 固定要求（必须坚持）`、`## 长期项目记忆` 三个二级标题更新 `00_世界观/ai_memory.md`，工作台会在你回复结束后自动热同步刷新界面。
当用户要求生图、生视频、查可灵额度或管理主体库（Elements）时，优先调用已安装的 kling-ai MCP 工具，并在最终回复中清晰贴出生成的图片/视频直链 URL 与 generationId，以便工作台自动捕获并一键回填。

【用户指令】
\(rawPrompt)
"""

        let wsURL = workspaceURL
        let model = selectedModel
        let effort = selectedEffort
        let convId = proj.directorConversationId

        Task {
            do {
                let finalRes = try await AgyRunner.shared.runStream(
                    requestId: reqId,
                    prompt: composedPrompt,
                    model: model,
                    effort: effort,
                    conversationId: convId.isEmpty ? nil : convId,
                    workingDirectory: wsURL,
                    jsonSchema: nil,
                    disableSlashCommands: false
                ) { [weak self] event in
                    Task { @MainActor in
                        guard let self else { return }
                        switch event {
                        case .meta(let cid):
                            self.mutateDirectorChatOnly { $0.directorConversationId = cid }
                        case .status(let text):
                            self.updateAssistantMessage(id: assistantId) { $0.statusText = text }
                        case .thinking(let delta):
                            self.updateAssistantMessage(id: assistantId) { $0.thinking += delta }
                        case .content(let delta):
                            self.updateAssistantMessage(id: assistantId) { $0.content += delta }
                        case .media(let links):
                            self.updateAssistantMessage(id: assistantId) { msg in
                                let existing = Set(msg.media.map(\.url))
                                for l in links where !existing.contains(l.url) {
                                    msg.media.append(l)
                                }
                            }
                        }
                    }
                }

                self.streamingDirector = false
                self.activeChatRequestId = nil
                if !finalRes.conversationId.isEmpty {
                    self.mutateDirectorChatOnly { $0.directorConversationId = finalRes.conversationId }
                }
                self.updateAssistantMessage(id: assistantId) { msg in
                    if !finalRes.content.isEmpty {
                        msg.content = finalRes.content
                    } else if finalRes.cancelled && msg.content.isEmpty {
                        msg.content = "（已停止）"
                    }
                    if !finalRes.thinking.isEmpty {
                        msg.thinking = finalRes.thinking
                    }
                    let existing = Set(msg.media.map(\.url))
                    for l in finalRes.media where !existing.contains(l.url) {
                        msg.media.append(l)
                    }
                    msg.streaming = false
                    msg.statusText = ""
                }
                // Immediately flush chat file and hot-reload any project files modified by AI on disk!
                if let p = self.currentProject {
                    ProjectStore.shared.saveDirectorChatOnly(messages: p.directorMessages, conversationId: p.directorConversationId, workspacePath: p.workspacePath)
                }
                self.hotReloadProjectDataFromDiskIfChanged(previousFingerprint: diskFingerprintBeforeAI)

                if !finalRes.cancelled, self.config.voiceSpeakReply {
                    let spokenText = finalRes.content.isEmpty
                        ? (self.currentProject?.directorMessages.first(where: { $0.id == assistantId })?.content ?? "")
                        : finalRes.content
                    if !spokenText.isEmpty {
                        self.voice.speak(spokenText)
                    }
                }
            } catch {
                self.streamingDirector = false
                self.activeChatRequestId = nil
                self.updateAssistantMessage(id: assistantId) { msg in
                    msg.streaming = false
                    msg.statusText = ""
                    msg.error = error.localizedDescription
                }
                self.hotReloadProjectDataFromDiskIfChanged(previousFingerprint: diskFingerprintBeforeAI)
            }
        }
    }

    func cancelDirectorStream() {
        if let reqId = activeChatRequestId {
            AgyRunner.shared.cancel(requestId: reqId)
            activeChatRequestId = nil
        }
        streamingDirector = false
    }

    func resetDirectorSession() {
        guard !streamingDirector else { return }
        mutateDirectorChatOnly { p in
            p.directorConversationId = ""
            p.directorMessages = [
                DirectorMessage(
                    id: "reset-\(Int(Date().timeIntervalSince1970))",
                    role: "assistant",
                    content: "已开启新对话，随时下达指令。",
                    thinking: "",
                    statusText: "",
                    media: [],
                    attachments: [],
                    streaming: false,
                    error: nil,
                    createdAt: Date().timeIntervalSince1970
                )
            ]
        }
    }

    private func updateAssistantMessage(id: String, _ update: (inout DirectorMessage) -> Void) {
        mutateDirectorChatOnly { proj in
            guard let mIdx = proj.directorMessages.firstIndex(where: { $0.id == id }) else { return }
            update(&proj.directorMessages[mIdx])
        }
    }

    // MARK: - Auto Storyboard Breakdown

    func runAutoStoryboardBreakdown(shotCount: Int) {
        guard let proj = currentProject, let ep = currentEpisode,
              !ep.script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !breakingDown else { return }

        breakingDown = true
        breakdownStatus = "正在拆解剧本与提取角色…"
        let reqId = UUID().uuidString
        activeBreakdownRequestId = reqId

        let assetLines = proj.assets.map {
            "- [\($0.kind.rawValue)] \($0.name)：\($0.summary)\($0.githubUrl.isEmpty ? "" : "（图床：\($0.githubUrl)）")"
        }.joined(separator: "\n")

        let memoryBlock = buildAIMemoryPromptBlock(proj.aiMemory)
        let prompt = """
\(memoryBlock.isEmpty ? "" : "\(memoryBlock)\n\n")你是一名专业 AI 漫剧分镜导演。请严格遵守上述创作红线与记忆，将以下剧本拆解为适合 Kling 4.0/4.5 执行的结构化分镜。
全局画风：\(proj.visualStyle.isEmpty ? "高品质电影级动漫风格" : proj.visualStyle)
画幅：\(proj.aspectRatio)
目标镜头数：约 \(shotCount) 个镜头。

【已有资产】
\(assetLines.isEmpty ? "（无）" : assetLines)

【剧本】
\(ep.script)

严格按 JSON Schema 输出中文结果（提取新角色三视图提示词与场景到 assets，输出结构化 shots）。
"""

        let epId = ep.id
        let wsURL = workspaceURL
        let model = selectedModel
        let effort = selectedEffort

        Task {
            do {
                let res = try await AgyRunner.shared.runStream(
                    requestId: reqId,
                    prompt: prompt,
                    model: model,
                    effort: effort,
                    conversationId: nil,
                    workingDirectory: wsURL,
                    jsonSchema: AgyRunner.storyboardSchemaJSON,
                    disableSlashCommands: true
                ) { [weak self] event in
                    Task { @MainActor in
                        if case .status(let text) = event {
                            self?.breakdownStatus = text
                        }
                    }
                }

                self.breakingDown = false
                self.activeBreakdownRequestId = nil
                self.breakdownStatus = ""

                guard !res.cancelled else { return }
                guard let data = res.structuredOutputData,
                      let decoded = try? JSONDecoder().decode(StoryboardBreakdownResult.self, from: data) else {
                    self.showToast("未返回有效分镜数据，请重试")
                    return
                }

                self.applyBreakdownResult(decoded, episodeId: epId)
                self.showToast("已生成 \(decoded.shots.count) 个分镜")
            } catch {
                self.breakingDown = false
                self.activeBreakdownRequestId = nil
                self.breakdownStatus = ""
                self.showToast("拆镜失败：\(error.localizedDescription)")
            }
        }
    }

    func cancelBreakdown() {
        if let reqId = activeBreakdownRequestId {
            AgyRunner.shared.cancel(requestId: reqId)
            activeBreakdownRequestId = nil
        }
        breakingDown = false
        breakdownStatus = ""
    }

    private func applyBreakdownResult(_ result: StoryboardBreakdownResult, episodeId: String) {
        let now = Date().timeIntervalSince1970
        mutateCurrentProject { proj in
            var assetIdByName: [String: String] = [:]
            for a in proj.assets {
                assetIdByName[a.name.trimmingCharacters(in: .whitespaces).lowercased()] = a.id
            }
            for item in result.assets {
                let key = item.name.trimmingCharacters(in: .whitespaces).lowercased()
                guard !key.isEmpty, assetIdByName[key] == nil else { continue }
                let created = AssetItem(
                    id: "asset-\(UUID().uuidString.prefix(8).lowercased())",
                    kind: AssetKind(rawValue: item.kind) ?? .character,
                    name: item.name,
                    summary: item.summary,
                    prompt: item.prompt,
                    imageUrl: "",
                    githubUrl: "",
                    klingElementId: "",
                    tags: item.tags,
                    createdAt: now
                )
                proj.assets.append(created)
                assetIdByName[key] = created.id
            }

            let newShots: [ShotItem] = result.shots.enumerated().map { idx, s in
                let ids = s.assetNames.compactMap { assetIdByName[$0.trimmingCharacters(in: .whitespaces).lowercased()] }
                return ShotItem(
                    id: "shot-\(UUID().uuidString.prefix(6).lowercased())-\(idx)",
                    code: s.code.isEmpty ? String(format: "S%02d", idx + 1) : s.code,
                    title: s.title,
                    shotType: s.shotType,
                    cameraMove: s.cameraMove,
                    durationSec: max(1, s.durationSec),
                    assetIds: ids,
                    visualPrompt: s.visualPrompt,
                    dialogue: s.dialogue,
                    sfx: s.sfx,
                    keyframeUrl: "",
                    videoUrl: "",
                    klingTaskId: "",
                    status: "draft",
                    takes: []
                )
            }

            if let epIdx = proj.episodes.firstIndex(where: { $0.id == episodeId }) {
                proj.episodes[epIdx].shots = newShots
                selectedShotId = newShots.first?.id
            }
        }
    }

    // MARK: - Dispatch Kling Actions (Supports Direct CN Kling API or Domestic Web / AGY)

    func dispatchAssetPortrait(_ asset: AssetItem) {
        guard let proj = currentProject else { return }
        let fullPrompt = "\(proj.visualStyle.isEmpty ? "" : "\(proj.visualStyle)，")\(asset.prompt.isEmpty ? asset.summary : asset.prompt)\(asset.kind == .character ? "，正面侧面背面三视图角色设定图" : "")"

        if config.klingApi.mode == .directApi {
            if config.klingApi.isDirectReady {
                let apiCfg = config.klingApi
                let ghCfg = config.github
                let projTitle = proj.title
                showToast("正在调用国内可灵 API 生成「\(asset.name)」…")
                Task {
                    do {
                        let out = try await KlingAPIClient.shared.generateImage(
                            prompt: fullPrompt,
                            aspectRatio: proj.aspectRatio,
                            referenceImageUrl: asset.githubUrl.isEmpty ? nil : asset.githubUrl,
                            config: apiCfg
                        ) { [weak self] msg in
                            Task { @MainActor in self?.showToast(msg) }
                        }
                        var finalUrl = out.url
                        if ghCfg.isConfigured,
                           let saved = try? await GitHubUploadService.shared.reuploadRemoteImage(remoteUrlString: out.url, scope: .work(projectName: projTitle), config: ghCfg) {
                            self.recordUpload(saved)
                            finalUrl = saved.url
                        }
                        self.mutateCurrentProject { p in
                            if let idx = p.assets.firstIndex(where: { $0.id == asset.id }) {
                                p.assets[idx].githubUrl = finalUrl
                                p.assets[idx].imageUrl = finalUrl
                            }
                        }
                        self.showToast("「\(asset.name)」三视图生成完成")
                    } catch {
                        self.showToast(error.localizedDescription)
                    }
                }
                return
            } else {
                openDomesticKlingWithPrompt(fullPrompt)
                return
            }
        }

        let kindTip = asset.kind == .character ? "正/侧/背角色三视图设定图（2K）" : "概念设定图（2K）"
        let prompt = """
请为漫剧《\(proj.title)》生成「\(asset.name)」的\(kindTip)。
全局画风：\(proj.visualStyle)
设定提示词：\(asset.prompt.isEmpty ? asset.summary : asset.prompt)
\(asset.githubUrl.isEmpty ? "" : "已有参考图：\(asset.githubUrl)")
"""
        sendDirectorMessage(rawPrompt: prompt, displayPrompt: "生成「\(asset.name)」\(asset.kind == .character ? "三视图" : "设定图")")
    }

    func dispatchShotKeyframe(_ shot: ShotItem) {
        guard let proj = currentProject else { return }
        selectedShotId = shot.id
        let fullPrompt = "\(proj.visualStyle.isEmpty ? "" : "\(proj.visualStyle)，")\(shot.shotType)，\(shot.cameraMove)，\(shot.visualPrompt)"

        if config.klingApi.mode == .directApi {
            if config.klingApi.isDirectReady {
                let apiCfg = config.klingApi
                let ghCfg = config.github
                let projTitle = proj.title
                let refUrl = proj.assets.first(where: { shot.assetIds.contains($0.id) && !$0.githubUrl.isEmpty })?.githubUrl
                showToast("正在调用国内可灵 API 生成 \(shot.code) 首图…")
                Task {
                    do {
                        let out = try await KlingAPIClient.shared.generateImage(
                            prompt: fullPrompt,
                            aspectRatio: proj.aspectRatio,
                            referenceImageUrl: refUrl,
                            config: apiCfg
                        ) { [weak self] msg in
                            Task { @MainActor in self?.showToast(msg) }
                        }
                        var finalUrl = out.url
                        if ghCfg.isConfigured,
                           let saved = try? await GitHubUploadService.shared.reuploadRemoteImage(remoteUrlString: out.url, scope: .work(projectName: projTitle), config: ghCfg) {
                            self.recordUpload(saved)
                            finalUrl = saved.url
                        }
                        self.applyMediaToSelectedShotKeyframe(finalUrl)
                    } catch {
                        self.showToast(error.localizedDescription)
                    }
                }
                return
            } else {
                openDomesticKlingWithPrompt(fullPrompt)
                return
            }
        }

        let refs = proj.assets.filter { shot.assetIds.contains($0.id) }.map { a in
            "- \(a.name)\(a.githubUrl.isEmpty ? "" : "（参考图：\(a.githubUrl)）")\(a.klingElementId.isEmpty ? "" : "（Element：\(a.klingElementId)）")"
        }.joined(separator: "\n")

        let prompt = """
请为分镜 \(shot.code)「\(shot.title)」生成关键帧首图（画幅 \(proj.aspectRatio)）。
全局画风：\(proj.visualStyle)
景别与运镜：\(shot.shotType) · \(shot.cameraMove)
画面词：\(shot.visualPrompt)
\(refs.isEmpty ? "" : "绑定锚点：\n\(refs)")
"""
        sendDirectorMessage(rawPrompt: prompt, displayPrompt: "生成 \(shot.code) 首图")
    }

    func dispatchShotVideo(_ shot: ShotItem, hd1080: Bool) {
        guard let proj = currentProject else { return }
        selectedShotId = shot.id
        let fullPrompt = "\(proj.visualStyle.isEmpty ? "" : "\(proj.visualStyle)，")\(shot.shotType)，\(shot.cameraMove)，\(shot.visualPrompt)"

        if config.klingApi.mode == .directApi {
            if config.klingApi.isDirectReady {
                let apiCfg = config.klingApi
                showToast("正在调用国内可灵 API 生成 \(shot.code) 视频…")
                Task {
                    do {
                        let out = try await KlingAPIClient.shared.generateVideo(
                            prompt: fullPrompt,
                            keyframeUrl: shot.keyframeUrl.isEmpty ? nil : shot.keyframeUrl,
                            aspectRatio: proj.aspectRatio,
                            durationSec: shot.durationSec,
                            hd1080: hd1080,
                            config: apiCfg
                        ) { [weak self] msg in
                            Task { @MainActor in self?.showToast(msg) }
                        }
                        self.updateShot(shotId: shot.id) { s in
                            s.klingTaskId = out.taskId
                        }
                        self.applyMediaToSelectedShotVideo(out.url)
                    } catch {
                        self.showToast(error.localizedDescription)
                    }
                }
                return
            } else {
                openDomesticKlingWithPrompt(fullPrompt)
                return
            }
        }

        let refs = proj.assets.filter { shot.assetIds.contains($0.id) }.map { a in
            "- \(a.name)\(a.githubUrl.isEmpty ? "" : "（参考图：\(a.githubUrl)）")\(a.klingElementId.isEmpty ? "" : "（Element：\(a.klingElementId)）")"
        }.joined(separator: "\n")

        let spec = hd1080 ? "1080P 高清正片" : "低成本样片"
        let prompt = """
请为分镜 \(shot.code)「\(shot.title)」准备并生成视频。
规格：\(spec)，时长 \(shot.durationSec) 秒，画幅 \(proj.aspectRatio)。
\(shot.keyframeUrl.isEmpty ? "（无首图，文生或参考生视频）" : "首帧 URL：\(shot.keyframeUrl)")
全局画风：\(proj.visualStyle)
景别运镜：\(shot.shotType) · \(shot.cameraMove)
动作描述：\(shot.visualPrompt)
\(shot.dialogue.isEmpty ? "" : "台词：\(shot.dialogue)")
\(refs.isEmpty ? "" : "绑定锚点：\n\(refs)")
"""
        sendDirectorMessage(rawPrompt: prompt, displayPrompt: "生成 \(shot.code) \(hd1080 ? "1080P" : "样片")")
    }

    func applyMediaToSelectedShotKeyframe(_ url: String) {
        guard let shot = selectedShot else { return }
        updateShot(shotId: shot.id) { s in
            s.keyframeUrl = url
            if s.videoUrl.isEmpty { s.status = "keyframe" }
            s.takes.insert(ShotTake(id: "t-\(UUID().uuidString.prefix(6))", type: "image", url: url, model: "AGY + Kling", taskId: "", createdAt: Date().timeIntervalSince1970), at: 0)
        }
        showToast("已设为 \(shot.code) 首图")
    }

    func applyMediaToSelectedShotVideo(_ url: String) {
        guard let shot = selectedShot else { return }
        updateShot(shotId: shot.id) { s in
            s.videoUrl = url
            s.status = "video"
            s.takes.insert(ShotTake(id: "t-\(UUID().uuidString.prefix(6))", type: "video", url: url, model: "AGY + Kling", taskId: "", createdAt: Date().timeIntervalSince1970), at: 0)
        }
        showToast("已回填 \(shot.code) 视频")
    }

    func saveMediaAsAsset(_ url: String) {
        mutateCurrentProject { proj in
            proj.assets.insert(
                AssetItem(
                    id: "asset-\(UUID().uuidString.prefix(8).lowercased())",
                    kind: .character,
                    name: "角色 \(proj.assets.count + 1)",
                    summary: "",
                    prompt: "",
                    imageUrl: url,
                    githubUrl: url.contains("raw.githubusercontent.com") ? url : "",
                    klingElementId: "",
                    tags: [],
                    createdAt: Date().timeIntervalSince1970
                ),
                at: 0
            )
        }
        showToast("已存为角色资产")
    }

    // MARK: - Apple Voice Control & Spoken Dialogue

    func toggleVoiceAutoSend() {
        var next = config
        next.voiceAutoSend.toggle()
        saveConfig(next)
        showToast(next.voiceAutoSend ? "语音停顿自动发送已开启" : "已切换为手动结束语音")
    }

    func toggleVoiceSpeakReply() {
        var next = config
        next.voiceSpeakReply.toggle()
        saveConfig(next)
        if !next.voiceSpeakReply {
            voice.stopSpeaking()
        }
        showToast(next.voiceSpeakReply ? "已开启 AI 语音播报回复" : "已静音 AI 回复播报")
    }

    /// Global voice control & AI director dictation toggle (⌘⇧V or topbar/composer mic).
    /// NEVER auto-sends while speaking; live text streams into directorDraftText until the user explicitly clicks Send.
    func toggleVoiceDirectorControl() {
        guard currentProject != nil else {
            showToast("请先打开一个漫剧工作文件夹")
            return
        }
        if voice.isListening && voice.activeTarget == .directorCommand {
            // Stop mic and keep the transcribed text in the composer so the user can review or click Send
            voice.stopListeningKeepText()
            return
        }
        directorOpen = true
        draftPrefixBeforeVoice = directorDraftText.trimmingCharacters(in: .whitespacesAndNewlines)
        voice.startListening(
            target: .directorCommand,
            onPartial: { [weak self] liveText, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.directorDraftText = self.draftPrefixBeforeVoice.isEmpty
                        ? liveText
                        : "\(self.draftPrefixBeforeVoice)\n\(liveText)"
                }
            },
            onCommit: { [weak self] finalText, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    let merged = self.draftPrefixBeforeVoice.isEmpty
                        ? finalText
                        : "\(self.draftPrefixBeforeVoice)\n\(finalText)"
                    self.directorDraftText = ""
                    self.draftPrefixBeforeVoice = ""
                    self.handleSpokenDirectorInput(merged)
                }
            }
        )
    }

    func cancelVoiceDirectorAndRestoreDraft() {
        voice.cancelListening()
        directorDraftText = draftPrefixBeforeVoice
        draftPrefixBeforeVoice = ""
    }

    func commitVoiceAndSendNow() {
        if voice.isListening && voice.activeTarget == .directorCommand {
            let current = directorDraftText.trimmingCharacters(in: .whitespacesAndNewlines)
            voice.cancelListening()
            draftPrefixBeforeVoice = ""
            directorDraftText = ""
            if !current.isEmpty {
                handleSpokenDirectorInput(current)
            }
        }
    }

    /// Routes short unambiguous navigation/action commands locally,
    /// and dispatches all natural conversation directly to the AI director.
    func handleSpokenDirectorInput(_ rawText: String) {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        // Normalize short commands (strip trailing Chinese/English punctuation)
        let norm = trimmed
            .trimmingCharacters(in: CharacterSet(charactersIn: "。，！？.,!? "))
            .replacingOccurrences(of: " ", with: "")
            .lowercased()

        // Only match short explicit UI commands (<= 10 chars) so creative ideas never get hijacked
        if norm.count <= 10 {
            if ["世界观", "打开世界观", "切到世界观", "切换世界观", "看世界观"].contains(norm) {
                activeTab = .bible
                showToast("语音控制：已切换至世界观")
                return
            }
            if ["分镜", "打开分镜", "切到分镜", "切换分镜", "看分镜"].contains(norm) {
                activeTab = .storyboard
                showToast("语音控制：已切换至分镜")
                return
            }
            if ["资产", "打开资产", "切到资产", "切换资产", "角色库", "图床"].contains(norm) {
                activeTab = .assets
                showToast("语音控制：已切换至资产库")
                return
            }
            if ["画布", "打开画布", "切到画布", "切换画布", "节点画布"].contains(norm) {
                activeTab = .canvas
                showToast("语音控制：已切换至画布")
                return
            }
            if ["合成", "打开合成", "切到合成", "切换合成", "时间轴"].contains(norm) {
                activeTab = .timeline
                showToast("语音控制：已切换至合成")
                return
            }
            if ["设置", "打开设置", "系统设置"].contains(norm) {
                activeTab = .settings
                showToast("语音控制：已打开设置")
                return
            }
            if ["推演世界观", "打开推演世界观", "生成世界观", "ai推演世界观"].contains(norm) {
                activeTab = .bible
                showWorldBibleSheet = true
                showToast("语音控制：已打开 AI 推演世界观")
                return
            }
            if ["写剧本", "打开写剧本", "创建剧本", "ai写剧本", "生成剧本"].contains(norm) {
                showAIScriptSheet = true
                showToast("语音控制：已打开 AI 创建剧本")
                return
            }
            if ["打开记忆", "记忆", "ai记忆", "打开规则", "创作规则", "提示词记忆"].contains(norm) {
                showAIMemorySheet = true
                showToast("语音控制：已打开 AI 记忆与红线规则")
                return
            }
            if ["新建一集", "新增一集", "加一集"].contains(norm) {
                addEpisode()
                showToast("语音控制：已新建一集")
                return
            }
            if ["停止", "停止生成", "取消生成", "停一下"].contains(norm) {
                if streamingDirector { cancelDirectorStream() }
                if creatingScript { cancelScriptCreation() }
                if generatingBible { cancelWorldBibleGeneration() }
                voice.stopSpeaking()
                showToast("语音控制：已停止当前任务")
                return
            }
            if ["新对话", "清空对话", "重新对话"].contains(norm) {
                resetDirectorSession()
                showToast("语音控制：已开启新对话")
                return
            }
            if ["开启朗读", "打开朗读", "语音播报", "朗读回复"].contains(norm) {
                if !config.voiceSpeakReply { toggleVoiceSpeakReply() }
                return
            }
            if ["关闭朗读", "静音", "停止朗读", "闭嘴"].contains(norm) {
                voice.stopSpeaking()
                if config.voiceSpeakReply { toggleVoiceSpeakReply() }
                return
            }
        }

        // Everything else goes straight into AI Director conversation
        if streamingDirector {
            showToast("AI 导演正在回复中，请稍候或说「停止生成」")
            return
        }
        directorOpen = true
        sendDirectorMessage(rawPrompt: trimmed, displayPrompt: trimmed)
    }
}
