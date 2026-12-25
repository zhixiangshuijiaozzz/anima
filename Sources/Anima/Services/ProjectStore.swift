import Foundation

/// Folder-based Workspace Store:
/// Every project lives transparently inside the user's chosen directory:
///   <workspace>/
///   ├── anima.json                (Project metadata, visual style, assets & episodes index)
///   ├── 01_剧本/                  (ep01_script.md, ep01_storyboard.json)
///   ├── 02_角色三视图/            (Character turnaround sheets & portrait references)
///   ├── 03_场景与道具/            (Scene concepts & key prop sheets)
///   ├── 04_分镜首图/              (Shot keyframes)
///   ├── 05_视频片段/              (Shot drafts & HD clips)
///   ├── 06_音频与配乐/            (Voiceovers, BGM & SFX)
///   ├── 07_成片导出/              (Final composed MP4 & SRT)
///   └── .anima/                   (uploads.json, director_chat.json)
final class ProjectStore {
    static let shared = ProjectStore()

    static let standardSubfolders: [String] = [
        "00_世界观",
        "01_剧本",
        "02_角色三视图",
        "03_场景与道具",
        "04_分镜首图",
        "05_视频片段",
        "06_音频与配乐",
        "07_成片导出",
        ".anima"
    ]

    let appConfigDir: URL
    let configFile: URL

    private let encoder: JSONEncoder = {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return enc
    }()

    private let decoder = JSONDecoder()

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        self.appConfigDir = appSupport.appendingPathComponent("Anima", isDirectory: true)
        self.configFile = appConfigDir.appendingPathComponent("config.json")
        try? FileManager.default.createDirectory(at: appConfigDir, withIntermediateDirectories: true)
    }

    func loadConfig() -> AppConfig {
        try? FileManager.default.createDirectory(at: appConfigDir, withIntermediateDirectories: true)
        guard let data = try? Data(contentsOf: configFile),
              let cfg = try? decoder.decode(AppConfig.self, from: data) else {
            let def = AppConfig()
            saveConfig(def)
            return def
        }
        return cfg
    }

    func saveConfig(_ config: AppConfig) {
        try? FileManager.default.createDirectory(at: appConfigDir, withIntermediateDirectories: true)
        if let data = try? encoder.encode(config) {
            try? data.write(to: configFile, options: .atomic)
        }
    }

    /// Ensures the standard folder layout exists inside the selected workspace directory.
    func ensureWorkspaceLayout(at root: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        for sub in Self.standardSubfolders {
            try fm.createDirectory(at: root.appendingPathComponent(sub, isDirectory: true), withIntermediateDirectories: true)
        }
        let readmeURL = root.appendingPathComponent("README.md")
        if !fm.fileExists(atPath: readmeURL.path) {
            let doc = """
# \(root.lastPathComponent) · Anima 漫剧工作区

本文件夹由 **Anima** 管理，所有剧本、三视图、分镜和视频均透明保存在以下目录中（AGY CLI 也会直接在此目录下读写）：

- `anima.json`：项目总配置（剧名、画幅、全局画风锁、资产与集数索引）
- `01_剧本/`：每集剧本 Markdown（`ep01_script.md`）与结构化分镜表（`ep01_storyboard.json`）
- `02_角色三视图/`：主角/配角的正侧背三视图、定妆照与服装参考
- `03_场景与道具/`：场景概念图、光影氛围参考与关键道具设定
- `04_分镜首图/`：按集/镜号归档的分镜关键帧首图
- `05_视频片段/`：可灵生成的样片与 1080P 动态分镜片段
- `06_音频与配乐/`：配音、旁白、BGM 与音效素材
- `07_成片导出/`：FFmpeg 合成导出的完整 MP4 与 `.srt` 字幕
"""
            try? doc.write(to: readmeURL, atomically: true, encoding: .utf8)
        }
    }

    /// Opens an existing workspace folder or initializes a clean empty workspace (NO fake sample data!).
    func openOrInitializeWorkspace(at root: URL) throws -> DramaProject {
        try ensureWorkspaceLayout(at: root)
        let manifestURL = root.appendingPathComponent("anima.json")
        let fm = FileManager.default

        if fm.fileExists(atPath: manifestURL.path),
           let data = try? Data(contentsOf: manifestURL),
           var proj = try? decoder.decode(DramaProject.self, from: data) {
            proj.workspacePath = root.path
            // Sync any external edits made to 01_剧本/epXX_script.md by AI or user
            proj = syncExternalEpisodeFiles(proj, root: root)
            // Load auxiliary .anima metadata
            let dotDir = root.appendingPathComponent(".anima", isDirectory: true)
            if let uData = try? Data(contentsOf: dotDir.appendingPathComponent("uploads.json")),
               let uploads = try? decoder.decode([UploadRecord].self, from: uData) {
                proj.uploads = uploads
            }
            if let cData = try? Data(contentsOf: dotDir.appendingPathComponent("director_chat.json")),
               var msgs = try? decoder.decode([DirectorMessage].self, from: cData) {
                for i in msgs.indices { msgs[i].streaming = false }
                proj.directorMessages = msgs
            }
            if let metaData = try? Data(contentsOf: dotDir.appendingPathComponent("director_meta.json")),
               let meta = try? JSONSerialization.jsonObject(with: metaData) as? [String: String],
               let cid = meta["conversationId"], !cid.isEmpty {
                proj.directorConversationId = cid
            }
            if let bData = try? Data(contentsOf: root.appendingPathComponent("00_世界观/world_bible.json")),
               let loadedBible = try? decoder.decode(WorldBible.self, from: bData),
               !loadedBible.isEmpty {
                proj.worldBible = loadedBible
            }
            // Load AI memory from 00_世界观/ai_memory.md if present (allows AI CLI or user to directly edit memory file)
            if let mdMem = loadAIMemoryMarkdown(at: root) {
                proj.aiMemory = mdMem
            }
            return proj
        }

        // Brand-new clean workspace: zero fake characters, zero fake scripts, zero fake shots
        let now = Date().timeIntervalSince1970
        let folderName = root.lastPathComponent
        let clean = DramaProject(
            id: "ws-\(UUID().uuidString.prefix(8).lowercased())",
            workspacePath: root.path,
            title: folderName,
            logline: "",
            visualStyle: "",
            aspectRatio: "16:9",
            createdAt: now,
            updatedAt: now,
            assets: [],
            episodes: [
                EpisodeItem(
                    id: "ep-01",
                    index: 1,
                    title: "第 1 集",
                    script: "",
                    shots: []
                )
            ],
            uploads: [],
            exports: [],
            directorConversationId: "",
            directorMessages: [
                DirectorMessage(
                    id: "init-\(Int(now))",
                    role: "assistant",
                    content: "已连接工作文件夹 `\(folderName)`。你可以点「AI 写剧本」生成设定与分镜，或直接在这里下达指令。",
                    thinking: "",
                    statusText: "",
                    media: [],
                    attachments: [],
                    streaming: false,
                    error: nil,
                    createdAt: now
                )
            ]
        )
        saveWorkspace(clean)
        return clean
    }

    func saveWorkspace(_ project: DramaProject) {
        guard !project.workspacePath.isEmpty else { return }
        let root = URL(fileURLWithPath: project.workspacePath, isDirectory: true)
        try? ensureWorkspaceLayout(at: root)

        var copy = project
        copy.updatedAt = Date().timeIntervalSince1970

        // 1. Save main anima.json (without bloating chat logs into main manifest)
        var manifestCopy = copy
        manifestCopy.directorMessages = []
        manifestCopy.uploads = []
        if let data = try? encoder.encode(manifestCopy) {
            try? data.write(to: root.appendingPathComponent("anima.json"), options: .atomic)
        }

        // 1.5 Save 00_世界观/world_bible.json, world_bible.md & ai_memory.md
        let bibleDir = root.appendingPathComponent("00_世界观", isDirectory: true)
        if !copy.worldBible.isEmpty {
            if let bData = try? encoder.encode(copy.worldBible) {
                try? bData.write(to: bibleDir.appendingPathComponent("world_bible.json"), options: .atomic)
            }
            let md = renderWorldBibleMarkdown(title: copy.title, logline: copy.logline, visualStyle: copy.visualStyle, bible: copy.worldBible)
            try? md.write(to: bibleDir.appendingPathComponent("world_bible.md"), atomically: true, encoding: .utf8)
        }
        let memURL = bibleDir.appendingPathComponent("ai_memory.md")
        if !copy.aiMemory.isEmpty || FileManager.default.fileExists(atPath: memURL.path) {
            let memMD = renderAIMemoryMarkdown(copy.aiMemory)
            try? memMD.write(to: memURL, atomically: true, encoding: .utf8)
        }

        // 2. Write readable per-episode Markdown scripts & JSON storyboards in 01_剧本/
        let scriptDir = root.appendingPathComponent("01_剧本", isDirectory: true)
        for ep in copy.episodes {
            let prefix = String(format: "ep%02d", ep.index)
            let mdURL = scriptDir.appendingPathComponent("\(prefix)_script.md")
            let mdBody = "# \(ep.title)\n\n\(ep.script)"
            try? mdBody.write(to: mdURL, atomically: true, encoding: .utf8)

            let sbURL = scriptDir.appendingPathComponent("\(prefix)_storyboard.json")
            if let sbData = try? encoder.encode(ep.shots) {
                try? sbData.write(to: sbURL, options: .atomic)
            }
        }

        // 3. Save .anima/ auxiliary metadata
        let dotDir = root.appendingPathComponent(".anima", isDirectory: true)
        if let uData = try? encoder.encode(copy.uploads) {
            try? uData.write(to: dotDir.appendingPathComponent("uploads.json"), options: .atomic)
        }
        saveDirectorChatOnly(messages: copy.directorMessages, conversationId: copy.directorConversationId, workspacePath: copy.workspacePath)
    }

    /// Saves ONLY director chat history & conversation ID inside `.anima/`.
    /// NEVER touches `anima.json`, `00_世界观/`, or `01_剧本/` so AI tool edits on disk are never overwritten!
    func saveDirectorChatOnly(messages: [DirectorMessage], conversationId: String, workspacePath: String) {
        guard !workspacePath.isEmpty else { return }
        let dotDir = URL(fileURLWithPath: workspacePath, isDirectory: true).appendingPathComponent(".anima", isDirectory: true)
        try? FileManager.default.createDirectory(at: dotDir, withIntermediateDirectories: true)
        if let cData = try? encoder.encode(messages) {
            try? cData.write(to: dotDir.appendingPathComponent("director_chat.json"), options: .atomic)
        }
        if let mData = try? JSONSerialization.data(withJSONObject: ["conversationId": conversationId], options: [.prettyPrinted]) {
            try? mData.write(to: dotDir.appendingPathComponent("director_meta.json"), options: .atomic)
        }
    }

    /// Computes a lightweight modification fingerprint across key project files so Anima automatically
    /// detects and hot-reloads any edits made on disk by the AI Director CLI.
    func projectFilesFingerprint(workspacePath: String) -> String {
        guard !workspacePath.isEmpty else { return "" }
        let root = URL(fileURLWithPath: workspacePath, isDirectory: true)
        let fm = FileManager.default
        var candidates: [URL] = [
            root.appendingPathComponent("anima.json"),
            root.appendingPathComponent("00_世界观/world_bible.json"),
            root.appendingPathComponent("00_世界观/ai_memory.md")
        ]
        let scriptDir = root.appendingPathComponent("01_剧本", isDirectory: true)
        if let items = try? fm.contentsOfDirectory(at: scriptDir, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey]) {
            candidates.append(contentsOf: items.sorted { $0.lastPathComponent < $1.lastPathComponent })
        }
        return candidates.compactMap { url -> String? in
            guard let attrs = try? fm.attributesOfItem(atPath: url.path) else { return nil }
            let mtime = (attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
            return "\(url.lastPathComponent):\(Int64(mtime * 1000)):\(size)"
        }.joined(separator: "|")
    }

    /// Copies a user-picked local image into the appropriate workspace subfolder so all media stays organized inside the workspace.
    func copyAssetIntoWorkspace(sourceURL: URL, workspacePath: String, subfolder: String, preferredName: String? = nil) -> String? {
        guard !workspacePath.isEmpty else { return nil }
        let dir = URL(fileURLWithPath: workspacePath, isDirectory: true).appendingPathComponent(subfolder, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let ext = sourceURL.pathExtension.isEmpty ? "png" : sourceURL.pathExtension
        let base = (preferredName ?? sourceURL.deletingPathExtension().lastPathComponent)
            .replacingOccurrences(of: #"[^\p{Han}a-zA-Z0-9_-]"#, with: "_", options: .regularExpression)
        let fileName = "\(base)_\(Int(Date().timeIntervalSince1970)).\(ext)"
        let dest = dir.appendingPathComponent(fileName)
        if sourceURL.path == dest.path { return "\(subfolder)/\(fileName)" }
        do {
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.copyItem(at: sourceURL, to: dest)
            return "\(subfolder)/\(fileName)"
        } catch {
            return nil
        }
    }

    private func renderAIMemoryMarkdown(_ mem: ProjectAIMemory) -> String {
        """
# AI 创作记忆与红线规则

> 本文件由 Anima 工作台与 AI 导演共同维护；每次推演世界观、写剧本、拆镜、对话与生图都会作为最高优先级铁律注入。

## 严禁事项（红线禁忌）
\(mem.forbiddenRules.trimmingCharacters(in: .whitespacesAndNewlines))

## 固定要求（必须坚持）
\(mem.preferredRules.trimmingCharacters(in: .whitespacesAndNewlines))

## 长期项目记忆
\(mem.longTermMemory.trimmingCharacters(in: .whitespacesAndNewlines))
"""
    }

    private func loadAIMemoryMarkdown(at root: URL) -> ProjectAIMemory? {
        let url = root.appendingPathComponent("00_世界观/ai_memory.md")
        guard let raw = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n")
        func extractSection(_ header: String) -> String {
            guard let startRange = normalized.range(of: "## \(header)") else { return "" }
            let afterHeader = normalized[startRange.upperBound...]
            let lines = afterHeader.components(separatedBy: "\n").dropFirst()
            var collected: [String] = []
            for line in lines {
                if line.trimmingCharacters(in: .whitespaces).hasPrefix("## ") { break }
                collected.append(line)
            }
            return collected.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let f = extractSection("严禁事项（红线禁忌）")
        let p = extractSection("固定要求（必须坚持）")
        let l = extractSection("长期项目记忆")
        if f.isEmpty && p.isEmpty && l.isEmpty {
            // If AI wrote plain unstructured markdown, keep it safely in longTermMemory
            let fallback = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
            return fallback.isEmpty ? nil : ProjectAIMemory(longTermMemory: fallback)
        }
        return ProjectAIMemory(forbiddenRules: f, preferredRules: p, longTermMemory: l)
    }

    private func renderWorldBibleMarkdown(title: String, logline: String, visualStyle: String, bible: WorldBible) -> String {
        var lines: [String] = ["# 《\(title)》世界观与总剧情设定", ""]
        if !logline.isEmpty { lines.append("> \(logline)\n") }
        if !visualStyle.isEmpty { lines.append("**全局画风锁**：\(visualStyle)\n") }
        if !bible.premise.isEmpty { lines.append("## 世界观总纲\n\n\(bible.premise)\n") }
        if !bible.powerRules.isEmpty { lines.append("## 核心法则与力量体系\n\n\(bible.powerRules)\n") }
        if !bible.storyArcs.isEmpty {
            lines.append("## 整体剧情线")
            for a in bible.storyArcs {
                lines.append("\n### \(a.phase) · \(a.title)\n- 梗概：\(a.summary)\n- 冲突：\(a.conflict)\n- 铺垫伏笔：\(a.foreshadowing)\n- 反转/回收：\(a.payoff)")
            }
            lines.append("")
        }
        if !bible.foreshadowings.isEmpty {
            lines.append("## 伏笔与铺垫表")
            for f in bible.foreshadowings {
                lines.append("- **\(f.title)** [\(f.status)]：埋设于「\(f.setupAt)」→ 线索：\(f.clue) → 回收：\(f.payoffAt)")
            }
            lines.append("")
        }
        if !bible.characterRelations.isEmpty {
            lines.append("## 人物关系")
            for r in bible.characterRelations {
                lines.append("- **\(r.sourceName) → \(r.targetName)**（\(r.relationType)）：\(r.description)｜暗线张力：\(r.secretTension)")
            }
            lines.append("")
        }
        if !bible.factions.isEmpty {
            lines.append("## 组织势力")
            for fac in bible.factions {
                lines.append("\n### \(fac.name)\n- 信条：\(fac.ideology)\n- 力量体系：\(fac.powerSystem)\n- 核心成员：\(fac.keyMembers.joined(separator: "、"))\n- 势力关系：\(fac.relations)")
            }
            lines.append("")
        }
        if !bible.cultureRefs.isEmpty {
            lines.append("## 文化考据与视觉转译")
            for c in bible.cultureRefs {
                lines.append("\n### \(c.origin) · \(c.motif)\n- 视觉元素：\(c.visualElements)\n- 剧情融入：\(c.storyIntegration)")
            }
        }
        return lines.joined(separator: "\n")
    }

    private func syncExternalEpisodeFiles(_ proj: DramaProject, root: URL) -> DramaProject {
        var next = proj
        let scriptDir = root.appendingPathComponent("01_剧本", isDirectory: true)
        for idx in next.episodes.indices {
            let prefix = String(format: "ep%02d", next.episodes[idx].index)
            let mdURL = scriptDir.appendingPathComponent("\(prefix)_script.md")
            if let raw = try? String(contentsOf: mdURL, encoding: .utf8) {
                let lines = raw.components(separatedBy: .newlines)
                if let first = lines.first, first.hasPrefix("# ") {
                    let body = lines.dropFirst().joined(separator: "\n").trimmingCharacters(in: .newlines)
                    if !body.isEmpty { next.episodes[idx].script = body }
                } else if !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    next.episodes[idx].script = raw
                }
            }
            let sbURL = scriptDir.appendingPathComponent("\(prefix)_storyboard.json")
            if let sbData = try? Data(contentsOf: sbURL),
               let shots = try? decoder.decode([ShotItem].self, from: sbData),
               !shots.isEmpty {
                next.episodes[idx].shots = shots
            }
        }
        return next
    }
}
