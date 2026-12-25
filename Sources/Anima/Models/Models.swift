import Foundation

enum ActivityTab: String, CaseIterable, Identifiable {
    case bible
    case storyboard
    case assets
    case canvas
    case timeline
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bible: return "世界观"
        case .storyboard: return "分镜"
        case .assets: return "资产"
        case .canvas: return "画布"
        case .timeline: return "合成"
        case .settings: return "设置"
        }
    }

    var systemImage: String {
        switch self {
        case .bible: return "book.pages"
        case .storyboard: return "film.stack"
        case .assets: return "photo.on.rectangle.angled"
        case .canvas: return "point.3.connected.trianglepath.dotted"
        case .timeline: return "timeline.selection"
        case .settings: return "gearshape"
        }
    }
}

enum AssetKind: String, Codable, CaseIterable, Identifiable {
    case character
    case scene
    case prop

    var id: String { rawValue }

    var label: String {
        switch self {
        case .character: return "角色"
        case .scene: return "场景"
        case .prop: return "道具"
        }
    }

    var systemImage: String {
        switch self {
        case .character: return "person.crop.rectangle"
        case .scene: return "mountain.2"
        case .prop: return "cube"
        }
    }

    var folderName: String {
        switch self {
        case .character: return "02_角色三视图"
        case .scene, .prop: return "03_场景与道具"
        }
    }
}

struct AssetItem: Identifiable, Codable, Equatable {
    var id: String
    var kind: AssetKind
    var name: String
    var summary: String
    var prompt: String
    var imageUrl: String
    var githubUrl: String
    var localRelPath: String = ""
    var klingElementId: String
    var tags: [String]
    var createdAt: Double

    var displayImageUrl: String {
        if !githubUrl.isEmpty { return githubUrl }
        if !imageUrl.isEmpty { return imageUrl }
        return ""
    }
}

struct ShotTake: Identifiable, Codable, Equatable {
    var id: String
    var type: String // "image" | "video"
    var url: String
    var model: String
    var taskId: String
    var createdAt: Double
}

struct ShotItem: Identifiable, Codable, Equatable {
    var id: String
    var code: String
    var title: String
    var shotType: String
    var cameraMove: String
    var durationSec: Int
    var assetIds: [String]
    var visualPrompt: String
    var dialogue: String
    var sfx: String
    var keyframeUrl: String
    var videoUrl: String
    var klingTaskId: String
    var status: String // "draft" | "keyframe" | "video" | "approved"
    var takes: [ShotTake]
}

struct EpisodeItem: Identifiable, Codable, Equatable {
    var id: String
    var index: Int
    var title: String
    var script: String
    var shots: [ShotItem]
}

struct UploadRecord: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var url: String
    var repo: String = "anima"
    var branch: String = "main"
    var repoPath: String
    var sha: String = ""
    var size: Int
    var createdAt: Double
}

struct ExportRecord: Identifiable, Codable, Equatable {
    var id: String
    var fileName: String
    var localPath: String
    var srtPath: String
    var clipCount: Int
    var sizeBytes: Int64
    var createdAt: Double
}

struct MediaLink: Identifiable, Codable, Equatable, Hashable {
    var id: String { url }
    var url: String
    var type: String // "image" | "video"
}

struct AttachedImage: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var remoteUrl: String
    var localPath: String
    var uploading: Bool
    var error: String?
}

struct DirectorMessage: Identifiable, Codable, Equatable {
    var id: String
    var role: String // "user" | "assistant"
    var content: String
    var thinking: String
    var statusText: String
    var media: [MediaLink]
    var attachments: [AttachedImage]
    var streaming: Bool
    var error: String?
    var createdAt: Double
}

// MARK: - Story Bible / Worldbuilding Structured Objects

struct StoryArcItem: Identifiable, Codable, Equatable {
    var id: String
    var phase: String        // 如：第一幕 · 觉醒 / 序章
    var title: String
    var summary: String
    var conflict: String
    var foreshadowing: String // 本阶段埋设的铺垫/伏笔
    var payoff: String        // 后续回收或反转方向

    enum CodingKeys: String, CodingKey { case id, phase, title, summary, conflict, foreshadowing, payoff }

    init(id: String = "arc-\(UUID().uuidString.prefix(6).lowercased())", phase: String = "", title: String = "", summary: String = "", conflict: String = "", foreshadowing: String = "", payoff: String = "") {
        self.id = id; self.phase = phase; self.title = title; self.summary = summary
        self.conflict = conflict; self.foreshadowing = foreshadowing; self.payoff = payoff
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? "arc-\(UUID().uuidString.prefix(6).lowercased())"
        phase = try c.decodeIfPresent(String.self, forKey: .phase) ?? ""
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        conflict = try c.decodeIfPresent(String.self, forKey: .conflict) ?? ""
        foreshadowing = try c.decodeIfPresent(String.self, forKey: .foreshadowing) ?? ""
        payoff = try c.decodeIfPresent(String.self, forKey: .payoff) ?? ""
    }
}

struct ForeshadowingItem: Identifiable, Codable, Equatable {
    var id: String
    var title: String
    var setupAt: String      // 埋设时机（如 第1集开篇）
    var clue: String         // 具体画面/台词/物件线索
    var payoffAt: String     // 预计回收时机与真相
    var status: String       // "planned" | "planted" | "resolved"

    enum CodingKeys: String, CodingKey { case id, title, setupAt, clue, payoffAt, status }

    init(id: String = "fs-\(UUID().uuidString.prefix(6).lowercased())", title: String = "", setupAt: String = "", clue: String = "", payoffAt: String = "", status: String = "planned") {
        self.id = id; self.title = title; self.setupAt = setupAt; self.clue = clue; self.payoffAt = payoffAt; self.status = status
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? "fs-\(UUID().uuidString.prefix(6).lowercased())"
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        setupAt = try c.decodeIfPresent(String.self, forKey: .setupAt) ?? ""
        clue = try c.decodeIfPresent(String.self, forKey: .clue) ?? ""
        payoffAt = try c.decodeIfPresent(String.self, forKey: .payoffAt) ?? ""
        status = try c.decodeIfPresent(String.self, forKey: .status) ?? "planned"
    }
}

struct CharacterRelationItem: Identifiable, Codable, Equatable {
    var id: String
    var sourceName: String
    var targetName: String
    var relationType: String // 师徒 / 宿敌 / 契约 / 血缘 / 暗恋 / 背叛
    var description: String
    var secretTension: String

    enum CodingKeys: String, CodingKey { case id, sourceName, targetName, relationType, description, secretTension }

    init(id: String = "rel-\(UUID().uuidString.prefix(6).lowercased())", sourceName: String = "", targetName: String = "", relationType: String = "", description: String = "", secretTension: String = "") {
        self.id = id; self.sourceName = sourceName; self.targetName = targetName
        self.relationType = relationType; self.description = description; self.secretTension = secretTension
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? "rel-\(UUID().uuidString.prefix(6).lowercased())"
        sourceName = try c.decodeIfPresent(String.self, forKey: .sourceName) ?? ""
        targetName = try c.decodeIfPresent(String.self, forKey: .targetName) ?? ""
        relationType = try c.decodeIfPresent(String.self, forKey: .relationType) ?? ""
        description = try c.decodeIfPresent(String.self, forKey: .description) ?? ""
        secretTension = try c.decodeIfPresent(String.self, forKey: .secretTension) ?? ""
    }
}

struct FactionItem: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var ideology: String     // 核心信条与立场
    var powerSystem: String  // 掌握的力量/武器/能力体系
    var keyMembers: [String]
    var relations: String    // 与其他组织的结盟/敌对/制约关系

    enum CodingKeys: String, CodingKey { case id, name, ideology, powerSystem, keyMembers, relations }

    init(id: String = "fac-\(UUID().uuidString.prefix(6).lowercased())", name: String = "", ideology: String = "", powerSystem: String = "", keyMembers: [String] = [], relations: String = "") {
        self.id = id; self.name = name; self.ideology = ideology
        self.powerSystem = powerSystem; self.keyMembers = keyMembers; self.relations = relations
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? "fac-\(UUID().uuidString.prefix(6).lowercased())"
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        ideology = try c.decodeIfPresent(String.self, forKey: .ideology) ?? ""
        powerSystem = try c.decodeIfPresent(String.self, forKey: .powerSystem) ?? ""
        keyMembers = try c.decodeIfPresent([String].self, forKey: .keyMembers) ?? []
        relations = try c.decodeIfPresent(String.self, forKey: .relations) ?? ""
    }
}

struct CultureRefItem: Identifiable, Codable, Equatable {
    var id: String
    var origin: String       // 如：古希腊悲剧 / 东亚志怪 / 青铜礼器
    var motif: String        // 核心母题与哲学意象
    var visualElements: String // 可落地的服装、建筑、纹样、符号元素
    var storyIntegration: String // 如何融入本剧剧情与规则

    enum CodingKeys: String, CodingKey { case id, origin, motif, visualElements, storyIntegration }

    init(id: String = "cul-\(UUID().uuidString.prefix(6).lowercased())", origin: String = "", motif: String = "", visualElements: String = "", storyIntegration: String = "") {
        self.id = id; self.origin = origin; self.motif = motif
        self.visualElements = visualElements; self.storyIntegration = storyIntegration
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? "cul-\(UUID().uuidString.prefix(6).lowercased())"
        origin = try c.decodeIfPresent(String.self, forKey: .origin) ?? ""
        motif = try c.decodeIfPresent(String.self, forKey: .motif) ?? ""
        visualElements = try c.decodeIfPresent(String.self, forKey: .visualElements) ?? ""
        storyIntegration = try c.decodeIfPresent(String.self, forKey: .storyIntegration) ?? ""
    }
}

struct WorldBible: Codable, Equatable {
    var premise: String = ""                 // 世界观总纲与法则
    var powerRules: String = ""              // 核心力量/血肉/器灵规则
    var storyArcs: [StoryArcItem] = []
    var foreshadowings: [ForeshadowingItem] = []
    var characterRelations: [CharacterRelationItem] = []
    var factions: [FactionItem] = []
    var cultureRefs: [CultureRefItem] = []

    var isEmpty: Bool {
        premise.isEmpty && storyArcs.isEmpty && foreshadowings.isEmpty &&
        characterRelations.isEmpty && factions.isEmpty && cultureRefs.isEmpty
    }

    enum CodingKeys: String, CodingKey {
        case premise, powerRules, storyArcs, foreshadowings, characterRelations, factions, cultureRefs
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        premise = try c.decodeIfPresent(String.self, forKey: .premise) ?? ""
        powerRules = try c.decodeIfPresent(String.self, forKey: .powerRules) ?? ""
        storyArcs = try c.decodeIfPresent([StoryArcItem].self, forKey: .storyArcs) ?? []
        foreshadowings = try c.decodeIfPresent([ForeshadowingItem].self, forKey: .foreshadowings) ?? []
        characterRelations = try c.decodeIfPresent([CharacterRelationItem].self, forKey: .characterRelations) ?? []
        factions = try c.decodeIfPresent([FactionItem].self, forKey: .factions) ?? []
        cultureRefs = try c.decodeIfPresent([CultureRefItem].self, forKey: .cultureRefs) ?? []
    }
}

struct WorldBibleGenerationResult: Codable {
    var projectTitle: String
    var logline: String
    var visualStyle: String
    var bible: WorldBible
    var assets: [StoryboardBreakdownResult.ExtractedAsset]

    enum CodingKeys: String, CodingKey { case projectTitle, logline, visualStyle, bible, assets }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        projectTitle = try c.decodeIfPresent(String.self, forKey: .projectTitle) ?? ""
        logline = try c.decodeIfPresent(String.self, forKey: .logline) ?? ""
        visualStyle = try c.decodeIfPresent(String.self, forKey: .visualStyle) ?? ""
        bible = try c.decodeIfPresent(WorldBible.self, forKey: .bible) ?? WorldBible()
        assets = try c.decodeIfPresent([StoryboardBreakdownResult.ExtractedAsset].self, forKey: .assets) ?? []
    }
}

struct DramaProject: Identifiable, Codable, Equatable {
    var id: String
    var workspacePath: String
    var title: String
    var logline: String
    var visualStyle: String
    var aspectRatio: String // "16:9" | "9:16" | "1:1"
    var createdAt: Double
    var updatedAt: Double
    var worldBible: WorldBible
    var assets: [AssetItem]
    var episodes: [EpisodeItem]
    var uploads: [UploadRecord]
    var exports: [ExportRecord]
    var directorConversationId: String
    var directorMessages: [DirectorMessage]

    enum CodingKeys: String, CodingKey {
        case id, workspacePath, title, logline, visualStyle, aspectRatio, createdAt, updatedAt
        case worldBible, assets, episodes, uploads, exports, directorConversationId, directorMessages
    }

    init(
        id: String,
        workspacePath: String,
        title: String,
        logline: String,
        visualStyle: String,
        aspectRatio: String,
        createdAt: Double,
        updatedAt: Double,
        worldBible: WorldBible = WorldBible(),
        assets: [AssetItem],
        episodes: [EpisodeItem],
        uploads: [UploadRecord],
        exports: [ExportRecord],
        directorConversationId: String,
        directorMessages: [DirectorMessage]
    ) {
        self.id = id; self.workspacePath = workspacePath; self.title = title; self.logline = logline
        self.visualStyle = visualStyle; self.aspectRatio = aspectRatio; self.createdAt = createdAt; self.updatedAt = updatedAt
        self.worldBible = worldBible; self.assets = assets; self.episodes = episodes; self.uploads = uploads
        self.exports = exports; self.directorConversationId = directorConversationId; self.directorMessages = directorMessages
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? "ws-\(UUID().uuidString.prefix(8).lowercased())"
        workspacePath = try c.decodeIfPresent(String.self, forKey: .workspacePath) ?? ""
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "未命名作品"
        logline = try c.decodeIfPresent(String.self, forKey: .logline) ?? ""
        visualStyle = try c.decodeIfPresent(String.self, forKey: .visualStyle) ?? ""
        aspectRatio = try c.decodeIfPresent(String.self, forKey: .aspectRatio) ?? "16:9"
        createdAt = try c.decodeIfPresent(Double.self, forKey: .createdAt) ?? Date().timeIntervalSince1970
        updatedAt = try c.decodeIfPresent(Double.self, forKey: .updatedAt) ?? Date().timeIntervalSince1970
        worldBible = try c.decodeIfPresent(WorldBible.self, forKey: .worldBible) ?? WorldBible()
        assets = try c.decodeIfPresent([AssetItem].self, forKey: .assets) ?? []
        episodes = try c.decodeIfPresent([EpisodeItem].self, forKey: .episodes) ?? []
        uploads = try c.decodeIfPresent([UploadRecord].self, forKey: .uploads) ?? []
        exports = try c.decodeIfPresent([ExportRecord].self, forKey: .exports) ?? []
        directorConversationId = try c.decodeIfPresent(String.self, forKey: .directorConversationId) ?? ""
        directorMessages = try c.decodeIfPresent([DirectorMessage].self, forKey: .directorMessages) ?? []
    }

    var totalShots: Int {
        episodes.reduce(0) { $0 + $1.shots.count }
    }

    var totalVideos: Int {
        episodes.reduce(0) { $0 + $1.shots.filter { !$0.videoUrl.isEmpty }.count }
    }
}

struct WorkspaceRecord: Identifiable, Codable, Equatable, Hashable {
    var id: String { path }
    var path: String
    var title: String
    var lastOpenedAt: Double
}

struct GitHubStorageConfig: Codable, Equatable {
    var owner: String = "zhixiangshuijiaozzz"
    /// Chat attachments repository (keeps existing antigravity-i repo)
    var repo: String = "antigravity-i"
    /// Work assets repository (new anima repo, supports deleting uploaded images)
    var worksRepo: String = "anima"
    var branch: String = "main"
    var token: String = ""
    var pathPrefix: String = "chat"
    var worksPathPrefix: String = "works"
    var cdnBase: String = ""

    var isConfigured: Bool {
        !owner.trimmingCharacters(in: .whitespaces).isEmpty &&
        !repo.trimmingCharacters(in: .whitespaces).isEmpty &&
        !token.trimmingCharacters(in: .whitespaces).isEmpty
    }

    init(
        owner: String = "zhixiangshuijiaozzz",
        repo: String = "antigravity-i",
        worksRepo: String = "anima",
        branch: String = "main",
        token: String = "",
        pathPrefix: String = "chat",
        worksPathPrefix: String = "works",
        cdnBase: String = ""
    ) {
        self.owner = owner
        self.repo = repo
        self.worksRepo = worksRepo
        self.branch = branch
        self.token = token
        self.pathPrefix = pathPrefix
        self.worksPathPrefix = worksPathPrefix
        self.cdnBase = cdnBase
    }

    enum CodingKeys: String, CodingKey {
        case owner, repo, worksRepo, branch, token, pathPrefix, worksPathPrefix, cdnBase
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        owner = try c.decodeIfPresent(String.self, forKey: .owner) ?? "zhixiangshuijiaozzz"
        repo = try c.decodeIfPresent(String.self, forKey: .repo) ?? "antigravity-i"
        worksRepo = try c.decodeIfPresent(String.self, forKey: .worksRepo) ?? "anima"
        branch = try c.decodeIfPresent(String.self, forKey: .branch) ?? "main"
        token = try c.decodeIfPresent(String.self, forKey: .token) ?? ""
        pathPrefix = try c.decodeIfPresent(String.self, forKey: .pathPrefix) ?? "chat"
        worksPathPrefix = try c.decodeIfPresent(String.self, forKey: .worksPathPrefix) ?? "works"
        cdnBase = try c.decodeIfPresent(String.self, forKey: .cdnBase) ?? ""
    }
}

enum KlingConnectionMode: String, Codable, CaseIterable, Identifiable {
    case directApi = "direct_api"
    case agyMcp = "agy_mcp"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .directApi: return "国内可灵 API 直连"
        case .agyMcp: return "AGY CLI 调度"
        }
    }
}

struct KlingAPIConfig: Codable, Equatable {
    var mode: KlingConnectionMode = .directApi
    var baseUrl: String = "https://api-beijing.klingai.com"
    var accessKey: String = ""
    var secretKey: String = ""

    var isDirectReady: Bool {
        !baseUrl.trimmingCharacters(in: .whitespaces).isEmpty &&
        !accessKey.trimmingCharacters(in: .whitespaces).isEmpty &&
        !secretKey.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

struct AgyConfig: Codable, Equatable {
    var defaultModel: String = "gemini-4-neon-high"
    var defaultEffort: String = "medium"
}

struct AppConfig: Codable, Equatable {
    var github: GitHubStorageConfig = GitHubStorageConfig()
    var agy: AgyConfig = AgyConfig()
    var klingApi: KlingAPIConfig = KlingAPIConfig()
    var isDarkMode: Bool = true
    var voiceAutoSend: Bool = true
    var voiceSpeakReply: Bool = false
    var lastWorkspacePath: String = ""
    var recentWorkspaces: [WorkspaceRecord] = []

    enum CodingKeys: String, CodingKey {
        case github, agy, klingApi, isDarkMode, voiceAutoSend, voiceSpeakReply, lastWorkspacePath, recentWorkspaces
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        github = try c.decodeIfPresent(GitHubStorageConfig.self, forKey: .github) ?? GitHubStorageConfig()
        agy = try c.decodeIfPresent(AgyConfig.self, forKey: .agy) ?? AgyConfig()
        klingApi = try c.decodeIfPresent(KlingAPIConfig.self, forKey: .klingApi) ?? KlingAPIConfig()
        isDarkMode = try c.decodeIfPresent(Bool.self, forKey: .isDarkMode) ?? true
        voiceAutoSend = try c.decodeIfPresent(Bool.self, forKey: .voiceAutoSend) ?? true
        voiceSpeakReply = try c.decodeIfPresent(Bool.self, forKey: .voiceSpeakReply) ?? false
        lastWorkspacePath = try c.decodeIfPresent(String.self, forKey: .lastWorkspacePath) ?? ""
        recentWorkspaces = try c.decodeIfPresent([WorkspaceRecord].self, forKey: .recentWorkspaces) ?? []
    }
}

struct AgyModelInfo: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
}

struct AgyPluginInfo: Identifiable, Hashable, Sendable {
    var id: String { name }
    let name: String
    let meta: String
    let enabled: Bool
}

struct EnvDiagnostics: Sendable {
    var agyInstalled: Bool = false
    var agyPath: String = ""
    var plugins: [AgyPluginInfo] = []
    var klingEnabled: Bool = false
    var ffmpegInstalled: Bool = false
    var ffmpegPath: String = ""
    var ffmpegVersion: String = ""
}

// MARK: - AI Structured Schemas (Breakdown & Full Script Creation, tolerant decoding)

struct StoryboardBreakdownResult: Codable {
    var summary: String
    var assets: [ExtractedAsset]
    var shots: [ExtractedShot]

    enum CodingKeys: String, CodingKey { case summary, assets, shots }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        assets = try c.decodeIfPresent([ExtractedAsset].self, forKey: .assets) ?? []
        shots = try c.decodeIfPresent([ExtractedShot].self, forKey: .shots) ?? []
    }

    struct ExtractedAsset: Codable {
        var kind: String
        var name: String
        var summary: String
        var prompt: String
        var tags: [String]

        enum CodingKeys: String, CodingKey { case kind, name, summary, prompt, tags }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? "character"
            name = try c.decodeIfPresent(String.self, forKey: .name) ?? "未命名"
            summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
            prompt = try c.decodeIfPresent(String.self, forKey: .prompt) ?? ""
            tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        }
    }

    struct ExtractedShot: Codable {
        var code: String
        var title: String
        var shotType: String
        var cameraMove: String
        var durationSec: Int
        var assetNames: [String]
        var visualPrompt: String
        var dialogue: String
        var sfx: String

        enum CodingKeys: String, CodingKey { case code, title, shotType, cameraMove, durationSec, assetNames, visualPrompt, dialogue, sfx }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            code = try c.decodeIfPresent(String.self, forKey: .code) ?? ""
            title = try c.decodeIfPresent(String.self, forKey: .title) ?? "新镜头"
            shotType = try c.decodeIfPresent(String.self, forKey: .shotType) ?? "中景"
            cameraMove = try c.decodeIfPresent(String.self, forKey: .cameraMove) ?? "缓慢推轨"
            if let i = try? c.decodeIfPresent(Int.self, forKey: .durationSec) {
                durationSec = i
            } else if let d = try? c.decodeIfPresent(Double.self, forKey: .durationSec) {
                durationSec = Int(d.rounded())
            } else {
                durationSec = 5
            }
            assetNames = try c.decodeIfPresent([String].self, forKey: .assetNames) ?? []
            visualPrompt = try c.decodeIfPresent(String.self, forKey: .visualPrompt) ?? ""
            dialogue = try c.decodeIfPresent(String.self, forKey: .dialogue) ?? ""
            sfx = try c.decodeIfPresent(String.self, forKey: .sfx) ?? ""
        }
    }
}

struct AIScriptCreationResult: Codable {
    var projectTitle: String
    var logline: String
    var visualStyle: String
    var episodeTitle: String
    var script: String
    var assets: [StoryboardBreakdownResult.ExtractedAsset]
    var shots: [StoryboardBreakdownResult.ExtractedShot]

    enum CodingKeys: String, CodingKey { case projectTitle, logline, visualStyle, episodeTitle, script, assets, shots }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        projectTitle = try c.decodeIfPresent(String.self, forKey: .projectTitle) ?? ""
        logline = try c.decodeIfPresent(String.self, forKey: .logline) ?? ""
        visualStyle = try c.decodeIfPresent(String.self, forKey: .visualStyle) ?? ""
        episodeTitle = try c.decodeIfPresent(String.self, forKey: .episodeTitle) ?? "第 1 集"
        script = try c.decodeIfPresent(String.self, forKey: .script) ?? ""
        assets = try c.decodeIfPresent([StoryboardBreakdownResult.ExtractedAsset].self, forKey: .assets) ?? []
        shots = try c.decodeIfPresent([StoryboardBreakdownResult.ExtractedShot].self, forKey: .shots) ?? []
    }
}
