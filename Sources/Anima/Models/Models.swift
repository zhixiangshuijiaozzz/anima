import Foundation

enum ActivityTab: String, CaseIterable, Identifiable {
    case storyboard
    case assets
    case canvas
    case timeline
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .storyboard: return "分镜"
        case .assets: return "资产"
        case .canvas: return "画布"
        case .timeline: return "合成"
        case .settings: return "设置"
        }
    }

    var systemImage: String {
        switch self {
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

struct DramaProject: Identifiable, Codable, Equatable {
    var id: String
    var workspacePath: String
    var title: String
    var logline: String
    var visualStyle: String
    var aspectRatio: String // "16:9" | "9:16" | "1:1"
    var createdAt: Double
    var updatedAt: Double
    var assets: [AssetItem]
    var episodes: [EpisodeItem]
    var uploads: [UploadRecord]
    var exports: [ExportRecord]
    var directorConversationId: String
    var directorMessages: [DirectorMessage]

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
    var lastWorkspacePath: String = ""
    var recentWorkspaces: [WorkspaceRecord] = []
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
