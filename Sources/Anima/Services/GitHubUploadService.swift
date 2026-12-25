import AppKit
import Foundation

enum GitHubUploadScope: Sendable {
    /// AI chat attachments -> stored in previous chat repo (e.g. antigravity-i)
    case chat
    /// Project work assets (character turnarounds, scenes, keyframes) -> stored in new works repo (e.g. anima)
    case work(projectName: String)
}

struct GitHubUploadResult: Sendable {
    let url: String
    let repo: String
    let branch: String
    let repoPath: String
    let sha: String
    let name: String
    let size: Int
}

final class GitHubUploadService {
    static let shared = GitHubUploadService()
    private init() {}

    static let attachmentsStartMarker = "<!-- AGY_ATTACHMENTS_START -->"
    static let attachmentsEndMarker = "<!-- AGY_ATTACHMENTS_END -->"

    func formatAttachmentsMarkdown(_ items: [AttachedImage]) -> String {
        let ready = items.filter { !$0.uploading && !$0.remoteUrl.isEmpty }
        guard !ready.isEmpty else { return "" }
        let lines = ready.map { item in
            let clean = item.name
                .replacingOccurrences(of: "[", with: "_")
                .replacingOccurrences(of: "]", with: "_")
                .replacingOccurrences(of: "(", with: "_")
                .replacingOccurrences(of: ")", with: "_")
            return "![\(clean)](\(item.remoteUrl))"
        }
        return "\n\n\(Self.attachmentsStartMarker)\n\(lines.joined(separator: "\n"))\n\(Self.attachmentsEndMarker)"
    }

    func uploadLocalFile(url: URL, scope: GitHubUploadScope, config: GitHubStorageConfig) async throws -> GitHubUploadResult {
        let rawData = try Data(contentsOf: url)
        let ext = url.pathExtension.lowercased()
        let fileName = url.lastPathComponent
        let compressed = compressIfNeeded(data: rawData, ext: ext)
        return try await uploadData(data: compressed.data, fileName: fileName, extOverride: compressed.ext, scope: scope, config: config)
    }

    func uploadImage(_ image: NSImage, suggestedName: String = "clipboard.png", scope: GitHubUploadScope, config: GitHubStorageConfig) async throws -> GitHubUploadResult {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else {
            throw NSError(domain: "Anima", code: 10, userInfo: [NSLocalizedDescriptionKey: "无法读取图片数据"])
        }
        let pngData = rep.representation(using: .png, properties: [:]) ?? tiff
        let compressed = compressIfNeeded(data: pngData, ext: "png")
        return try await uploadData(data: compressed.data, fileName: suggestedName, extOverride: compressed.ext, scope: scope, config: config)
    }

    func reuploadRemoteImage(remoteUrlString: String, scope: GitHubUploadScope, config: GitHubStorageConfig) async throws -> GitHubUploadResult {
        guard let remoteUrl = URL(string: remoteUrlString) else {
            throw NSError(domain: "Anima", code: 11, userInfo: [NSLocalizedDescriptionKey: "无效的远程图片地址"])
        }
        let (data, resp) = try await URLSession.shared.data(from: remoteUrl)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(domain: "Anima", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "拉取远程图片失败（HTTP \(http.statusCode)）"])
        }
        let mime = (resp as? HTTPURLResponse)?.mimeType?.lowercased() ?? ""
        let ext = mime.contains("jpeg") ? "jpg" : mime.contains("webp") ? "webp" : "png"
        let fileName = "kling_\(Int(Date().timeIntervalSince1970)).\(ext)"
        let compressed = compressIfNeeded(data: data, ext: ext)
        return try await uploadData(data: compressed.data, fileName: fileName, extOverride: compressed.ext, scope: scope, config: config)
    }

    func testUpload(scope: GitHubUploadScope, config: GitHubStorageConfig) async throws -> GitHubUploadResult {
        let tinyBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
        guard let data = Data(base64Encoded: tinyBase64) else {
            throw NSError(domain: "Anima", code: 12, userInfo: [NSLocalizedDescriptionKey: "构建测试图片失败"])
        }
        return try await uploadData(data: data, fileName: "anima_ping.png", extOverride: "png", scope: scope, config: config)
    }

    func uploadData(data: Data, fileName: String, extOverride: String? = nil, scope: GitHubUploadScope, config: GitHubStorageConfig) async throws -> GitHubUploadResult {
        let owner = config.owner.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = config.token.trimmingCharacters(in: .whitespacesAndNewlines)
        let branch = config.branch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "main" : config.branch.trimmingCharacters(in: .whitespacesAndNewlines)

        let targetRepo: String
        let prefix: String
        switch scope {
        case .chat:
            targetRepo = config.repo.trimmingCharacters(in: .whitespacesAndNewlines)
            prefix = config.pathPrefix
        case .work(let projectName):
            let wr = config.worksRepo.trimmingCharacters(in: .whitespacesAndNewlines)
            targetRepo = wr.isEmpty ? config.repo.trimmingCharacters(in: .whitespacesAndNewlines) : wr
            let safeProj = sanitizeFolderName(projectName)
            let wp = config.worksPathPrefix.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            prefix = [wp, safeProj].filter { !$0.isEmpty }.joined(separator: "/")
        }

        guard !owner.isEmpty, !targetRepo.isEmpty, !token.isEmpty else {
            throw NSError(domain: "Anima", code: 401, userInfo: [NSLocalizedDescriptionKey: "请先在「设置 → GitHub 图床」中配置仓库与 Token"])
        }

        let repoPath = generateDailyPath(fileName: fileName, extOverride: extOverride, prefix: prefix)
        let encodedPath = encodeRepoPath(repoPath)
        let endpoint = "https://api.github.com/repos/\(owner)/\(targetRepo)/contents/\(encodedPath)"

        guard let apiUrl = URL(string: endpoint) else {
            throw NSError(domain: "Anima", code: 400, userInfo: [NSLocalizedDescriptionKey: "GitHub 接口地址无效"])
        }

        let payload: [String: Any] = [
            "message": "Anima upload: \(fileName)",
            "content": data.base64EncodedString(),
            "branch": branch
        ]

        var request = URLRequest(url: apiUrl)
        request.httpMethod = "PUT"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (respData, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw NSError(domain: "Anima", code: 500, userInfo: [NSLocalizedDescriptionKey: "无有效 HTTP 响应"])
        }
        guard (200...299).contains(http.statusCode) else {
            var errMsg = "HTTP \(http.statusCode)"
            if let json = try? JSONSerialization.jsonObject(with: respData) as? [String: Any],
               let msg = json["message"] as? String {
                errMsg = msg
            }
            throw NSError(domain: "Anima", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "上传 GitHub 失败：\(errMsg)"])
        }

        var sha = ""
        if let json = try? JSONSerialization.jsonObject(with: respData) as? [String: Any],
           let content = json["content"] as? [String: Any],
           let s = content["sha"] as? String {
            sha = s
        }

        let publicUrl = buildPublicUrl(owner: owner, repo: targetRepo, branch: branch, repoPath: encodedPath, cdnBase: config.cdnBase)
        return GitHubUploadResult(url: publicUrl, repo: targetRepo, branch: branch, repoPath: repoPath, sha: sha, name: fileName, size: data.count)
    }

    /// Permanently deletes an uploaded work image from GitHub repository via Contents API.
    func deleteFile(repo: String, branch: String, repoPath: String, sha: String?, config: GitHubStorageConfig) async throws {
        let owner = config.owner.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = config.token.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetRepo = repo.isEmpty ? config.worksRepo : repo
        let targetBranch = branch.isEmpty ? (config.branch.isEmpty ? "main" : config.branch) : branch

        guard !owner.isEmpty, !targetRepo.isEmpty, !token.isEmpty, !repoPath.isEmpty else {
            throw NSError(domain: "Anima", code: 400, userInfo: [NSLocalizedDescriptionKey: "缺少删除所需的 GitHub 路径或 Token"])
        }

        let encodedPath = encodeRepoPath(repoPath)
        let endpoint = "https://api.github.com/repos/\(owner)/\(targetRepo)/contents/\(encodedPath)"
        guard let apiUrl = URL(string: endpoint) else {
            throw NSError(domain: "Anima", code: 400, userInfo: [NSLocalizedDescriptionKey: "删除路径无效"])
        }

        // Resolve latest SHA if absent
        var resolvedSha = sha ?? ""
        if resolvedSha.isEmpty {
            var getReq = URLRequest(url: URL(string: "\(endpoint)?ref=\(targetBranch)") ?? apiUrl)
            getReq.httpMethod = "GET"
            getReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            getReq.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            let (gData, gResp) = try await URLSession.shared.data(for: getReq)
            if let gHttp = gResp as? HTTPURLResponse, gHttp.statusCode == 404 {
                return // Already deleted on GitHub
            }
            if let json = try? JSONSerialization.jsonObject(with: gData) as? [String: Any],
               let s = json["sha"] as? String {
                resolvedSha = s
            }
        }

        guard !resolvedSha.isEmpty else {
            throw NSError(domain: "Anima", code: 404, userInfo: [NSLocalizedDescriptionKey: "无法获取远端文件 SHA，可能已被删除"])
        }

        var delReq = URLRequest(url: apiUrl)
        delReq.httpMethod = "DELETE"
        delReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        delReq.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        delReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        delReq.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        delReq.httpBody = try JSONSerialization.data(withJSONObject: [
            "message": "Anima delete asset: \(repoPath)",
            "sha": resolvedSha,
            "branch": targetBranch
        ])

        let (respData, response) = try await URLSession.shared.data(for: delReq)
        guard let http = response as? HTTPURLResponse else {
            throw NSError(domain: "Anima", code: 500, userInfo: [NSLocalizedDescriptionKey: "无有效删除响应"])
        }
        guard (200...299).contains(http.statusCode) || http.statusCode == 404 else {
            var errMsg = "HTTP \(http.statusCode)"
            if let json = try? JSONSerialization.jsonObject(with: respData) as? [String: Any],
               let msg = json["message"] as? String {
                errMsg = msg
            }
            throw NSError(domain: "Anima", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "删除 GitHub 文件失败：\(errMsg)"])
        }
    }

    private func encodeRepoPath(_ path: String) -> String {
        path.split(separator: "/")
            .map { String($0).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String($0) }
            .joined(separator: "/")
    }

    private func sanitizeFolderName(_ name: String) -> String {
        let cleaned = name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"[^\p{Han}a-zA-Z0-9_-]"#, with: "-", options: .regularExpression)
        return cleaned.isEmpty ? "project" : String(cleaned.prefix(32))
    }

    private func buildPublicUrl(owner: String, repo: String, branch: String, repoPath: String, cdnBase: String) -> String {
        let cdn = cdnBase.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cdn.isEmpty && repo == "antigravity-i" {
            let trimmed = cdn.hasSuffix("/") ? String(cdn.dropLast()) : cdn
            return "\(trimmed)/\(repoPath)"
        }
        return "https://raw.githubusercontent.com/\(owner)/\(repo)/\(branch)/\(repoPath)"
    }

    private func generateDailyPath(fileName: String, extOverride: String?, prefix: String) -> String {
        let dfDay = DateFormatter()
        dfDay.dateFormat = "yyyy-MM-dd"
        let dfTime = DateFormatter()
        dfTime.dateFormat = "HHmmss"
        let now = Date()
        let rand = UUID().uuidString.prefix(6).lowercased()

        let rawExt = extOverride ?? (fileName as NSString).pathExtension
        let safeExt = rawExt.filter { $0.isLetter || $0.isNumber }.lowercased()
        let ext = safeExt.isEmpty ? "png" : safeExt

        let cleanPrefix = prefix.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        let parts = [cleanPrefix, "images", dfDay.string(from: now), "\(dfTime.string(from: now))_\(rand).\(ext)"]
            .filter { !$0.isEmpty }
        return parts.joined(separator: "/")
    }

    private func compressIfNeeded(data: Data, ext: String) -> (data: Data, ext: String) {
        if ext == "gif" || ext == "svg" { return (data, ext) }
        guard let nsImage = NSImage(data: data),
              let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return (data, ext.isEmpty ? "png" : ext)
        }
        let maxW = 2048
        let origW = cgImage.width
        let origH = cgImage.height

        if origW <= maxW && data.count <= 2_500_000 {
            return (data, ext.isEmpty ? "png" : ext)
        }

        let targetW = min(origW, maxW)
        let targetH = Int(Double(origH) * (Double(targetW) / Double(max(1, origW))))
        guard let ctx = CGContext(
            data: nil,
            width: targetW,
            height: targetH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return (data, ext.isEmpty ? "png" : ext)
        }
        ctx.interpolationQuality = .high
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
        guard let resized = ctx.makeImage() else {
            return (data, ext.isEmpty ? "png" : ext)
        }
        let rep = NSBitmapImageRep(cgImage: resized)
        if ext == "jpg" || ext == "jpeg" {
            if let jpg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.88]), jpg.count < data.count {
                return (jpg, "jpg")
            }
        }
        if let png = rep.representation(using: .png, properties: [:]), png.count < data.count {
            return (png, "png")
        }
        if let jpg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.86]), jpg.count < data.count {
            return (jpg, "jpg")
        }
        return (data, ext.isEmpty ? "png" : ext)
    }
}
