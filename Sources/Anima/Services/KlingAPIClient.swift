import CryptoKit
import Foundation

struct KlingGenerationOutput: Sendable {
    let taskId: String
    let url: String
}

/// Native Kling Open Platform REST API Client (CN Beijing default: https://api-beijing.klingai.com).
/// Generates HS256 JWT tokens natively with Apple CryptoKit and supports direct image/video generation & polling.
final class KlingAPIClient {
    static let shared = KlingAPIClient()
    private init() {}

    func makeJWT(accessKey: String, secretKey: String, validSeconds: Int = 1800) throws -> String {
        let now = Int(Date().timeIntervalSince1970)
        let header: [String: Any] = ["alg": "HS256", "typ": "JWT"]
        let payload: [String: Any] = [
            "iss": accessKey.trimmingCharacters(in: .whitespacesAndNewlines),
            "exp": now + validSeconds,
            "nbf": now - 5
        ]
        let headerData = try JSONSerialization.data(withJSONObject: header)
        let payloadData = try JSONSerialization.data(withJSONObject: payload)
        let signingInput = "\(base64UrlEncode(headerData)).\(base64UrlEncode(payloadData))"
        let key = SymmetricKey(data: Data(secretKey.trimmingCharacters(in: .whitespacesAndNewlines).utf8))
        let signature = HMAC<SHA256>.authenticationCode(for: Data(signingInput.utf8), using: key)
        return "\(signingInput).\(base64UrlEncode(Data(signature)))"
    }

    func testConnection(config: KlingAPIConfig) async throws -> String {
        let json = try await apiRequest(method: "GET", path: "/v1/videos/text2video?pageNum=1&pageSize=1", body: nil, config: config)
        let code = (json["code"] as? Int) ?? 0
        if code == 0 {
            return "连接成功（国内可灵节点鉴权通过）"
        }
        let msg = (json["message"] as? String) ?? "code \(code)"
        throw NSError(domain: "Anima", code: code, userInfo: [NSLocalizedDescriptionKey: "接口返回异常：\(msg)"])
    }

    /// Direct CN Kling Image Generation (/v1/images/generations) + Polling
    func generateImage(
        prompt: String,
        aspectRatio: String,
        referenceImageUrl: String?,
        config: KlingAPIConfig,
        onProgress: @escaping @Sendable (String) -> Void
    ) async throws -> KlingGenerationOutput {
        var payload: [String: Any] = [
            "model_name": "kling-v2",
            "prompt": prompt,
            "aspect_ratio": aspectRatio,
            "n": 1
        ]
        if let ref = referenceImageUrl, !ref.isEmpty {
            payload["image"] = ref
        }
        onProgress("正在向国内可灵 API 提交生图任务…")
        let createResp = try await apiRequest(method: "POST", path: "/v1/images/generations", body: payload, config: config)
        guard let dataObj = createResp["data"] as? [String: Any],
              let taskId = dataObj["task_id"] as? String, !taskId.isEmpty else {
            let msg = (createResp["message"] as? String) ?? "提交生图任务未返回 task_id"
            throw NSError(domain: "Anima", code: 500, userInfo: [NSLocalizedDescriptionKey: msg])
        }

        // Poll until succeed/failed (up to ~3 minutes)
        for attempt in 1...60 {
            try await Task.sleep(nanoseconds: 3_000_000_000)
            onProgress("可灵生图渲染中…（第 \(attempt) 次轮询）")
            let pollResp = try await apiRequest(method: "GET", path: "/v1/images/generations/\(taskId)", body: nil, config: config)
            guard let pData = pollResp["data"] as? [String: Any] else { continue }
            let status = (pData["task_status"] as? String ?? "").lowercased()
            if status == "succeed" {
                if let taskResult = pData["task_result"] as? [String: Any],
                   let images = taskResult["images"] as? [[String: Any]],
                   let url = images.first?["url"] as? String, !url.isEmpty {
                    return KlingGenerationOutput(taskId: taskId, url: url)
                }
                throw NSError(domain: "Anima", code: 502, userInfo: [NSLocalizedDescriptionKey: "任务成功但未返回图片 URL"])
            } else if status == "failed" {
                let reason = (pData["task_status_msg"] as? String) ?? "可灵生图任务失败"
                throw NSError(domain: "Anima", code: 500, userInfo: [NSLocalizedDescriptionKey: reason])
            }
        }
        throw NSError(domain: "Anima", code: 504, userInfo: [NSLocalizedDescriptionKey: "可灵生图超时，任务 ID：\(taskId)"])
    }

    /// Direct CN Kling Video Generation (/v1/videos/image2video or /v1/videos/text2video) + Polling
    func generateVideo(
        prompt: String,
        keyframeUrl: String?,
        aspectRatio: String,
        durationSec: Int,
        hd1080: Bool,
        config: KlingAPIConfig,
        onProgress: @escaping @Sendable (String) -> Void
    ) async throws -> KlingGenerationOutput {
        let hasFrame = !(keyframeUrl ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let path = hasFrame ? "/v1/videos/image2video" : "/v1/videos/text2video"
        let durStr = durationSec >= 8 ? "10" : "5"

        var payload: [String: Any] = [
            "model_name": "kling-v2-master",
            "prompt": prompt,
            "mode": hd1080 ? "pro" : "std",
            "duration": durStr
        ]
        if hasFrame, let frame = keyframeUrl {
            payload["image"] = frame
        } else {
            payload["aspect_ratio"] = aspectRatio
        }

        onProgress("正在向国内可灵 API 提交\(hasFrame ? "图生视频" : "文生视频")任务…")
        let createResp = try await apiRequest(method: "POST", path: path, body: payload, config: config)
        guard let dataObj = createResp["data"] as? [String: Any],
              let taskId = dataObj["task_id"] as? String, !taskId.isEmpty else {
            let msg = (createResp["message"] as? String) ?? "提交视频任务未返回 task_id"
            throw NSError(domain: "Anima", code: 500, userInfo: [NSLocalizedDescriptionKey: msg])
        }

        // Poll until succeed/failed (up to ~8 minutes)
        for attempt in 1...120 {
            try await Task.sleep(nanoseconds: 4_000_000_000)
            onProgress("可灵视频渲染中（\(taskId.prefix(8))）… 第 \(attempt) 次轮询")
            let pollResp = try await apiRequest(method: "GET", path: "\(path)/\(taskId)", body: nil, config: config)
            guard let pData = pollResp["data"] as? [String: Any] else { continue }
            let status = (pData["task_status"] as? String ?? "").lowercased()
            if status == "succeed" {
                if let taskResult = pData["task_result"] as? [String: Any],
                   let videos = taskResult["videos"] as? [[String: Any]],
                   let url = videos.first?["url"] as? String, !url.isEmpty {
                    return KlingGenerationOutput(taskId: taskId, url: url)
                }
                throw NSError(domain: "Anima", code: 502, userInfo: [NSLocalizedDescriptionKey: "任务成功但未返回视频 URL"])
            } else if status == "failed" {
                let reason = (pData["task_status_msg"] as? String) ?? "可灵视频任务失败"
                throw NSError(domain: "Anima", code: 500, userInfo: [NSLocalizedDescriptionKey: reason])
            }
        }
        throw NSError(domain: "Anima", code: 504, userInfo: [NSLocalizedDescriptionKey: "视频生成轮询超时，任务 ID：\(taskId)"])
    }

    private func apiRequest(method: String, path: String, body: [String: Any]?, config: KlingAPIConfig) async throws -> [String: Any] {
        guard config.isDirectReady else {
            throw NSError(domain: "Anima", code: 400, userInfo: [NSLocalizedDescriptionKey: "请先在「设置 → 国内可灵 API」填写 AccessKey 与 SecretKey"])
        }
        let token = try makeJWT(accessKey: config.accessKey, secretKey: config.secretKey)
        let base = config.baseUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard let url = URL(string: "\(base)\(path)") else {
            throw NSError(domain: "Anima", code: 400, userInfo: [NSLocalizedDescriptionKey: "API 地址无效"])
        }

        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 30
        if let body {
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse else {
            throw NSError(domain: "Anima", code: 500, userInfo: [NSLocalizedDescriptionKey: "无有效 HTTP 响应"])
        }
        let parsed = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        guard (200...299).contains(http.statusCode) else {
            let msg = (parsed["message"] as? String) ?? "HTTP \(http.statusCode)"
            throw NSError(domain: "Anima", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "可灵 API 错误：\(msg)"])
        }
        if let code = parsed["code"] as? Int, code != 0 {
            let msg = (parsed["message"] as? String) ?? "code \(code)"
            throw NSError(domain: "Anima", code: code, userInfo: [NSLocalizedDescriptionKey: "可灵 API 返回失败：\(msg)"])
        }
        return parsed
    }

    private func base64UrlEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
