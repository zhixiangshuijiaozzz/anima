import Foundation

struct AgyStreamFinalResult: Sendable {
    let cancelled: Bool
    let content: String
    let thinking: String
    let conversationId: String
    let structuredOutputData: Data?
    let media: [MediaLink]
}

enum AgyStreamEvent: Sendable {
    case meta(conversationId: String)
    case status(String)
    case thinking(String)
    case content(String)
    case media([MediaLink])
}

final class AgyRunner: @unchecked Sendable {
    static let shared = AgyRunner()

    private let lock = NSLock()
    private var activeProcesses: [String: Process] = [:]

    private init() {}

    static let worldBibleSchemaJSON: String = #"""
{
  "type": "object",
  "properties": {
    "projectTitle": { "type": "string", "description": "漫剧正式剧名" },
    "logline": { "type": "string", "description": "一句话高概念梗概" },
    "visualStyle": { "type": "string", "description": "全剧统一的视觉画风锁定词" },
    "bible": {
      "type": "object",
      "properties": {
        "premise": { "type": "string", "description": "世界观总纲、时代背景与核心矛盾" },
        "powerRules": { "type": "string", "description": "核心力量体系、代价与规则约束" },
        "storyArcs": {
          "type": "array",
          "description": "整体剧情大纲（按起/承/转/合/终局 4~5 个阶段展开，含铺垫与反转）",
          "items": {
            "type": "object",
            "properties": {
              "phase": { "type": "string" },
              "title": { "type": "string" },
              "summary": { "type": "string" },
              "conflict": { "type": "string" },
              "foreshadowing": { "type": "string" },
              "payoff": { "type": "string" }
            },
            "required": ["phase", "title", "summary", "conflict", "foreshadowing", "payoff"],
            "additionalProperties": false
          }
        },
        "foreshadowings": {
          "type": "array",
          "description": "贯穿全剧的核心伏笔与铺垫清单（3~6条）",
          "items": {
            "type": "object",
            "properties": {
              "title": { "type": "string" },
              "setupAt": { "type": "string" },
              "clue": { "type": "string" },
              "payoffAt": { "type": "string" },
              "status": { "type": "string", "enum": ["planned", "planted", "resolved"] }
            },
            "required": ["title", "setupAt", "clue", "payoffAt", "status"],
            "additionalProperties": false
          }
        },
        "characterRelations": {
          "type": "array",
          "description": "主要人物之间的关系网与隐藏张力（4~8条）",
          "items": {
            "type": "object",
            "properties": {
              "sourceName": { "type": "string" },
              "targetName": { "type": "string" },
              "relationType": { "type": "string" },
              "description": { "type": "string" },
              "secretTension": { "type": "string" }
            },
            "required": ["sourceName", "targetName", "relationType", "description", "secretTension"],
            "additionalProperties": false
          }
        },
        "factions": {
          "type": "array",
          "description": "核心组织、阵营与彼此关系（3~5个）",
          "items": {
            "type": "object",
            "properties": {
              "name": { "type": "string" },
              "ideology": { "type": "string" },
              "powerSystem": { "type": "string" },
              "keyMembers": { "type": "array", "items": { "type": "string" } },
              "relations": { "type": "string" }
            },
            "required": ["name", "ideology", "powerSystem", "keyMembers", "relations"],
            "additionalProperties": false
          }
        },
        "cultureRefs": {
          "type": "array",
          "description": "文化考据与母题融合（如古希腊神话悲剧结构、东亚神话器灵、建筑服饰图腾等 3~4条）",
          "items": {
            "type": "object",
            "properties": {
              "origin": { "type": "string" },
              "motif": { "type": "string" },
              "visualElements": { "type": "string" },
              "storyIntegration": { "type": "string" }
            },
            "required": ["origin", "motif", "visualElements", "storyIntegration"],
            "additionalProperties": false
          }
        }
      },
      "required": ["premise", "powerRules", "storyArcs", "foreshadowings", "characterRelations", "factions", "cultureRefs"],
      "additionalProperties": false
    },
    "assets": {
      "type": "array",
      "description": "核心人物（含三视图设定词）与关键场景",
      "items": {
        "type": "object",
        "properties": {
          "kind": { "type": "string", "enum": ["character", "scene", "prop"] },
          "name": { "type": "string" },
          "summary": { "type": "string" },
          "prompt": { "type": "string" },
          "tags": { "type": "array", "items": { "type": "string" } }
        },
        "required": ["kind", "name", "summary", "prompt", "tags"],
        "additionalProperties": false
      }
    }
  },
  "required": ["projectTitle", "logline", "visualStyle", "bible", "assets"],
  "additionalProperties": false
}
"""#

    static let aiScriptCreationSchemaJSON: String = #"""
{
  "type": "object",
  "properties": {
    "projectTitle": { "type": "string", "description": "漫剧正式剧名" },
    "logline": { "type": "string", "description": "一句话核心梗概与主线冲突" },
    "visualStyle": { "type": "string", "description": "统一全片的全局美术画风锁定词（画风、打光、色彩、材质）" },
    "episodeTitle": { "type": "string", "description": "本集标题，如 第 1 集 · XXX" },
    "script": { "type": "string", "description": "本集完整剧本正文（包含场景、动作、台词与情绪推进）" },
    "assets": {
      "type": "array",
      "description": "本剧核心角色（含适合生成正/侧/背三视图的设定词）与核心场景",
      "items": {
        "type": "object",
        "properties": {
          "kind": { "type": "string", "enum": ["character", "scene", "prop"] },
          "name": { "type": "string" },
          "summary": { "type": "string" },
          "prompt": { "type": "string" },
          "tags": { "type": "array", "items": { "type": "string" } }
        },
        "required": ["kind", "name", "summary", "prompt", "tags"],
        "additionalProperties": false
      }
    },
    "shots": {
      "type": "array",
      "description": "本集结构化分镜列表",
      "items": {
        "type": "object",
        "properties": {
          "code": { "type": "string" },
          "title": { "type": "string" },
          "shotType": { "type": "string" },
          "cameraMove": { "type": "string" },
          "durationSec": { "type": "integer" },
          "assetNames": { "type": "array", "items": { "type": "string" } },
          "visualPrompt": { "type": "string" },
          "dialogue": { "type": "string" },
          "sfx": { "type": "string" }
        },
        "required": ["code", "title", "shotType", "cameraMove", "durationSec", "assetNames", "visualPrompt", "dialogue", "sfx"],
        "additionalProperties": false
      }
    }
  },
  "required": ["projectTitle", "logline", "visualStyle", "episodeTitle", "script", "assets", "shots"],
  "additionalProperties": false
}
"""#

    static let storyboardSchemaJSON: String = #"""
{
  "type": "object",
  "properties": {
    "summary": { "type": "string", "description": "本次拆镜的导演思路简述" },
    "assets": {
      "type": "array",
      "description": "从剧本中提取的新角色/场景/道具资产（已有资产无需重复）",
      "items": {
        "type": "object",
        "properties": {
          "kind": { "type": "string", "enum": ["character", "scene", "prop"] },
          "name": { "type": "string" },
          "summary": { "type": "string" },
          "prompt": { "type": "string" },
          "tags": { "type": "array", "items": { "type": "string" } }
        },
        "required": ["kind", "name", "summary", "prompt", "tags"],
        "additionalProperties": false
      }
    },
    "shots": {
      "type": "array",
      "description": "结构化分镜列表",
      "items": {
        "type": "object",
        "properties": {
          "code": { "type": "string", "description": "镜号如 S01, S02" },
          "title": { "type": "string" },
          "shotType": { "type": "string", "description": "景别如 大远景/中景/特写" },
          "cameraMove": { "type": "string", "description": "运镜如 缓慢推轨/环绕/手持" },
          "durationSec": { "type": "integer", "description": "时长秒数如 5 或 10" },
          "assetNames": { "type": "array", "items": { "type": "string" } },
          "visualPrompt": { "type": "string", "description": "可直接用于 Kling 生图/生视频的高品质画面提示词" },
          "dialogue": { "type": "string" },
          "sfx": { "type": "string" }
        },
        "required": ["code", "title", "shotType", "cameraMove", "durationSec", "assetNames", "visualPrompt", "dialogue", "sfx"],
        "additionalProperties": false
      }
    }
  },
  "required": ["summary", "assets", "shots"],
  "additionalProperties": false
}
"""#

    func findExecutable(candidates: [String]) -> String? {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        var expanded: [String] = []
        for c in candidates {
            if c.hasPrefix("~/") {
                expanded.append(home + String(c.dropFirst(1)))
            } else {
                expanded.append(c)
            }
        }
        for path in expanded where path.contains("/") {
            if fm.isExecutableFile(atPath: path) {
                return path
            }
        }
        let envPaths = (ProcessInfo.processInfo.environment["PATH"] ?? "")
            .split(separator: ":")
            .map(String.init)
        let extraDirs = [home + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin"]
        let allDirs = envPaths + extraDirs
        for name in expanded where !name.contains("/") {
            for dir in allDirs {
                let full = (dir as NSString).appendingPathComponent(name)
                if fm.isExecutableFile(atPath: full) {
                    return full
                }
            }
        }
        return nil
    }

    func findAgyBin() -> String? {
        findExecutable(candidates: ["~/.local/bin/agy", "/opt/homebrew/bin/agy", "/usr/local/bin/agy", "agy"])
    }

    func findFfmpegBin() -> String? {
        findExecutable(candidates: ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/usr/bin/ffmpeg", "ffmpeg"])
    }

    private func buildEnvironment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let extra = [
            "\(home)/.local/bin",
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin"
        ].joined(separator: ":")
        let existing = env["PATH"] ?? ""
        env["PATH"] = existing.isEmpty ? extra : "\(extra):\(existing)"
        return env
    }

    private func runSimple(executable: String, arguments: [String]) async -> (Int32, String, String) {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: executable)
                proc.arguments = arguments
                proc.environment = self.buildEnvironment()

                let outPipe = Pipe()
                let errPipe = Pipe()
                proc.standardOutput = outPipe
                proc.standardError = errPipe

                do {
                    try proc.run()
                    let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                    let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    proc.waitUntilExit()
                    let outStr = String(data: outData, encoding: .utf8) ?? ""
                    let errStr = String(data: errData, encoding: .utf8) ?? ""
                    continuation.resume(returning: (proc.terminationStatus, outStr, errStr))
                } catch {
                    continuation.resume(returning: (-1, "", error.localizedDescription))
                }
            }
        }
    }

    func diagnoseEnvironment() async -> EnvDiagnostics {
        var diag = EnvDiagnostics()
        if let agyPath = findAgyBin() {
            diag.agyInstalled = true
            diag.agyPath = agyPath
            let (_, stdout, _) = await runSimple(executable: agyPath, arguments: ["plugin", "list"])
            var plugins: [AgyPluginInfo] = []
            for rawLine in stdout.components(separatedBy: .newlines) {
                let line = rawLine.trimmingCharacters(in: .whitespaces)
                guard line.hasPrefix("- ") else { continue }
                let rest = String(line.dropFirst(2))
                if let openParen = rest.firstIndex(of: "("), let closeParen = rest.lastIndex(of: ")"), openParen < closeParen {
                    let name = rest[..<openParen].trimmingCharacters(in: .whitespaces)
                    let meta = String(rest[rest.index(after: openParen)..<closeParen]).trimmingCharacters(in: .whitespaces)
                    let enabled = meta.lowercased().contains("enabled")
                    plugins.append(AgyPluginInfo(name: name, meta: meta, enabled: enabled))
                    if name.lowercased().contains("kling") && enabled {
                        diag.klingEnabled = true
                    }
                }
            }
            diag.plugins = plugins
        }

        if let ffPath = findFfmpegBin() {
            diag.ffmpegInstalled = true
            diag.ffmpegPath = ffPath
            let (_, stdout, _) = await runSimple(executable: ffPath, arguments: ["-version"])
            diag.ffmpegVersion = stdout.components(separatedBy: .newlines).first ?? "已安装"
        }

        return diag
    }

    func fetchModels() async -> [AgyModelInfo] {
        guard let agyPath = findAgyBin() else { return [] }
        let (code, stdout, _) = await runSimple(executable: agyPath, arguments: ["models"])
        guard code == 0 else { return [] }
        var models: [AgyModelInfo] = []
        for rawLine in stdout.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard trimmed.contains("\t") else { continue }
            let parts = trimmed.split(separator: "\t", maxSplits: 1)
            if parts.count == 2 {
                models.append(AgyModelInfo(id: String(parts[0]).trimmingCharacters(in: .whitespaces), name: String(parts[1]).trimmingCharacters(in: .whitespaces)))
            }
        }
        return models
    }

    func cancel(requestId: String) {
        lock.lock()
        let proc = activeProcesses.removeValue(forKey: requestId)
        lock.unlock()
        if let proc, proc.isRunning {
            proc.terminate()
        }
    }

    func runStream(
        requestId: String,
        prompt: String,
        model: String?,
        effort: String?,
        conversationId: String?,
        workingDirectory: URL? = nil,
        jsonSchema: String?,
        disableSlashCommands: Bool,
        onEvent: @escaping @Sendable (AgyStreamEvent) -> Void
    ) async throws -> AgyStreamFinalResult {
        guard let agyPath = findAgyBin() else {
            throw NSError(domain: "Anima", code: 1, userInfo: [NSLocalizedDescriptionKey: "未在本机检测到 agy CLI（期望路径 ~/.local/bin/agy）"])
        }

        let tmpBase = FileManager.default.temporaryDirectory.appendingPathComponent("AnimaCLI", isDirectory: true)
        try? FileManager.default.createDirectory(at: tmpBase, withIntermediateDirectories: true)

        var cleanupFiles: [URL] = []
        var addDirs: [String] = []

        var promptArg = prompt
        if prompt.count > 16_000 {
            let promptFile = tmpBase.appendingPathComponent("prompt-\(UUID().uuidString).txt")
            try prompt.write(to: promptFile, atomically: true, encoding: .utf8)
            cleanupFiles.append(promptFile)
            addDirs.append(tmpBase.path)
            promptArg = "请先读取完整指令文件 `\(promptFile.path)`（UTF-8），严格遵循其中的要求完成任务并直接输出最终结果，不要提及临时文件。"
        }

        var schemaPath: String? = nil
        if let schema = jsonSchema {
            let sFile = tmpBase.appendingPathComponent("schema-\(UUID().uuidString).json")
            try schema.write(to: sFile, atomically: true, encoding: .utf8)
            cleanupFiles.append(sFile)
            schemaPath = sFile.path
        }

        var args: [String] = [
            "--mode", "auto",
            "--dangerously-skip-permissions",
            "--print-timeout", "600s",
            "--output-format", "stream-json"
        ]
        if disableSlashCommands {
            args.append("--disable-slash-commands")
        }
        if let cid = conversationId, !cid.isEmpty {
            args.append(contentsOf: ["--conversation", cid])
        }
        if let m = model, !m.isEmpty {
            args.append(contentsOf: ["--model", m])
        }
        // Only pass --effort when the chosen model ID doesn't already encode an effort tier (e.g. gemini-4-neon-high)
        if let ef = effort, !ef.isEmpty, !Self.modelAlreadySpecifiesEffort(model) {
            args.append(contentsOf: ["--effort", ef])
        }
        if let sp = schemaPath {
            args.append(contentsOf: ["--json-schema", sp])
        }
        for d in addDirs {
            args.append(contentsOf: ["--add-dir", d])
        }
        args.append("--print=\(promptArg)")

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: agyPath)
                proc.arguments = args
                proc.environment = self.buildEnvironment()
                proc.currentDirectoryURL = workingDirectory ?? ProjectStore.shared.appConfigDir

                let stdoutPipe = Pipe()
                let stderrPipe = Pipe()
                proc.standardOutput = stdoutPipe
                proc.standardError = stderrPipe
                proc.standardInput = FileHandle.nullDevice

                self.lock.lock()
                self.activeProcesses[requestId] = proc
                self.lock.unlock()

                let stateLock = NSLock()
                var fullContent = ""
                var fullThinking = ""
                var finalConversationId = conversationId ?? ""
                var structuredData: Data? = nil
                var cliError: String? = nil
                var seenToolSteps: [Int: String] = [:]
                var pendingBuffer = Data()
                var stderrAcc = ""
                let hasSchema = jsonSchema != nil

                func processLine(_ line: String) {
                    let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    guard let data = trimmed.data(using: .utf8),
                          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                        if !trimmed.hasPrefix("Reading prompt") {
                            stateLock.lock()
                            fullThinking += trimmed + "\n"
                            stateLock.unlock()
                            onEvent(.thinking(trimmed + "\n"))
                        }
                        return
                    }

                    if let cid = obj["conversation_id"] as? String, !cid.isEmpty {
                        stateLock.lock()
                        let changed = finalConversationId != cid
                        finalConversationId = cid
                        stateLock.unlock()
                        if changed { onEvent(.meta(conversationId: cid)) }
                    }

                    guard let eventType = obj["event"] as? String else {
                        if let so = obj["structured_output"],
                           let soData = try? JSONSerialization.data(withJSONObject: so) {
                            stateLock.lock()
                            structuredData = soData
                            stateLock.unlock()
                        }
                        if let resp = obj["response"] as? String, !resp.isEmpty {
                            stateLock.lock()
                            if fullContent.isEmpty { fullContent = resp }
                            stateLock.unlock()
                        }
                        if let st = obj["status"] as? String, st.uppercased() == "ERROR",
                           let err = obj["error"] as? String {
                            stateLock.lock()
                            cliError = err
                            stateLock.unlock()
                        }
                        return
                    }

                    switch eventType {
                    case "init":
                        onEvent(.status("AGY 已就绪，正在分析任务…"))

                    case "step_update":
                        guard let su = obj["step_update"] as? [String: Any] else { return }
                        if let cid = su["conversation_id"] as? String, !cid.isEmpty {
                            stateLock.lock()
                            let changed = finalConversationId != cid
                            finalConversationId = cid
                            stateLock.unlock()
                            if changed { onEvent(.meta(conversationId: cid)) }
                        }
                        if let td = su["thinking_delta"] as? String, !td.isEmpty {
                            stateLock.lock()
                            fullThinking += td
                            stateLock.unlock()
                            onEvent(.thinking(td))
                        }

                        let stepType = su["step_type"] as? String ?? ""
                        let state = su["state"] as? String ?? ""
                        let stepIndex = su["step_index"] as? Int ?? -1

                        if stepType == "thought" {
                            onEvent(.status("AGY 正在深度构思…"))
                            if let delta = su["text_delta"] as? String, !delta.isEmpty {
                                stateLock.lock()
                                fullThinking += delta
                                stateLock.unlock()
                                onEvent(.thinking(delta))
                            }
                        } else if stepType == "agent_response" {
                            if state == "ACTIVE" {
                                onEvent(.status(hasSchema ? "AGY 正在组装结构化分镜…" : "AGY 正在输出回复…"))
                            }
                            if let delta = su["text_delta"] as? String, !delta.isEmpty {
                                stateLock.lock()
                                fullContent += delta
                                stateLock.unlock()
                                if !hasSchema {
                                    onEvent(.content(delta))
                                }
                            }
                        } else if stepType == "tool" || stepType == "tool_call" {
                            let toolName = (su["tool_name"] as? String) ?? (su["name"] as? String) ?? "tool"
                            let detail = Self.extractToolDetail(from: su)
                            let statusLabel = detail.isEmpty
                                ? "AGY 正在调用 \(toolName)…"
                                : "AGY 正在调用 \(toolName)：\(detail.prefix(64))"
                            onEvent(.status(statusLabel))

                            let logLine = detail.isEmpty
                                ? "[工具] \(toolName)\n"
                                : "[工具] \(toolName) · \(detail.prefix(140))\n"
                            stateLock.lock()
                            let prev = seenToolSteps[stepIndex]
                            let shouldLog = prev == nil || (!detail.isEmpty && (prev?.count ?? 0) < logLine.count)
                            if shouldLog {
                                seenToolSteps[stepIndex] = logLine
                                fullThinking += logLine
                            }
                            stateLock.unlock()
                            if shouldLog {
                                onEvent(.thinking(logLine))
                            }

                            if let rawBytes = try? JSONSerialization.data(withJSONObject: su),
                               let rawStr = String(data: rawBytes, encoding: .utf8) {
                                let links = Self.extractMediaLinks(from: rawStr)
                                if !links.isEmpty {
                                    onEvent(.media(links))
                                }
                            }
                        } else if stepType == "checkpoint" {
                            onEvent(.status("AGY 正在规划下一步…"))
                        }

                    case "result":
                        guard let res = obj["result"] as? [String: Any] else { return }
                        if let cid = res["conversation_id"] as? String, !cid.isEmpty {
                            stateLock.lock()
                            finalConversationId = cid
                            stateLock.unlock()
                        }
                        if let so = res["structured_output"],
                           let soData = try? JSONSerialization.data(withJSONObject: so) {
                            stateLock.lock()
                            structuredData = soData
                            stateLock.unlock()
                        }
                        if let resp = res["response"] as? String, !resp.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            stateLock.lock()
                            if fullContent.isEmpty || resp.count > fullContent.count {
                                fullContent = resp
                            }
                            stateLock.unlock()
                        }
                        if let st = res["status"] as? String,
                           ["error", "failed"].contains(st.lowercased()) {
                            let msg = (res["error"] as? String) ?? "AGY 执行返回错误"
                            stateLock.lock()
                            cliError = msg
                            stateLock.unlock()
                        }

                    case "error":
                        if let err = obj["error"] as? String {
                            stateLock.lock()
                            cliError = err
                            stateLock.unlock()
                        }

                    default:
                        break
                    }
                }

                // Read stderr concurrently
                let stderrGroup = DispatchGroup()
                stderrGroup.enter()
                DispatchQueue.global(qos: .utility).async {
                    let handle = stderrPipe.fileHandleForReading
                    while true {
                        let chunk = handle.availableData
                        if chunk.isEmpty { break }
                        if let text = String(data: chunk, encoding: .utf8) {
                            let clean = text.replacingOccurrences(of: #"\u{001B}\[[0-9;]*m"#, with: "", options: .regularExpression)
                            stateLock.lock()
                            stderrAcc += clean
                            stateLock.unlock()
                            let trimmed = clean.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !trimmed.isEmpty && !trimmed.contains("ExperimentalWarning") {
                                stateLock.lock()
                                fullThinking += trimmed + "\n"
                                stateLock.unlock()
                                onEvent(.thinking(trimmed + "\n"))
                            }
                        }
                    }
                    stderrGroup.leave()
                }

                do {
                    try proc.run()
                } catch {
                    self.lock.lock()
                    self.activeProcesses.removeValue(forKey: requestId)
                    self.lock.unlock()
                    for f in cleanupFiles { try? FileManager.default.removeItem(at: f) }
                    continuation.resume(throwing: NSError(domain: "Anima", code: 2, userInfo: [NSLocalizedDescriptionKey: "启动 agy 失败：\(error.localizedDescription)"]))
                    return
                }

                let outHandle = stdoutPipe.fileHandleForReading
                while true {
                    let chunk = outHandle.availableData
                    if chunk.isEmpty { break }
                    pendingBuffer.append(chunk)
                    while let nlIdx = pendingBuffer.firstIndex(of: 0x0A) {
                        let lineData = pendingBuffer.subdata(in: 0..<nlIdx)
                        pendingBuffer.removeSubrange(0...nlIdx)
                        if let lineStr = String(data: lineData, encoding: .utf8) {
                            processLine(lineStr)
                        }
                    }
                }
                if !pendingBuffer.isEmpty, let rem = String(data: pendingBuffer, encoding: .utf8) {
                    processLine(rem)
                }

                proc.waitUntilExit()
                stderrGroup.wait()

                self.lock.lock()
                let wasRemoved = self.activeProcesses.removeValue(forKey: requestId) == nil
                self.lock.unlock()
                for f in cleanupFiles { try? FileManager.default.removeItem(at: f) }

                let cancelled = wasRemoved || proc.terminationReason == .uncaughtSignal

                if hasSchema && structuredData == nil && !fullContent.isEmpty {
                    structuredData = Self.extractJsonDataFromText(fullContent)
                }

                if !cancelled, let err = cliError, fullContent.isEmpty && structuredData == nil {
                    continuation.resume(throwing: NSError(domain: "Anima", code: 3, userInfo: [NSLocalizedDescriptionKey: err]))
                    return
                }
                if !cancelled && proc.terminationStatus != 0 && fullContent.isEmpty && structuredData == nil {
                    let msg = stderrAcc.trimmingCharacters(in: .whitespacesAndNewlines)
                    continuation.resume(throwing: NSError(domain: "Anima", code: Int(proc.terminationStatus), userInfo: [NSLocalizedDescriptionKey: msg.isEmpty ? "agy 退出异常（code \(proc.terminationStatus)）" : String(msg.prefix(400))]))
                    return
                }

                let media = Self.extractMediaLinks(from: fullContent + "\n" + fullThinking)
                continuation.resume(returning: AgyStreamFinalResult(
                    cancelled: cancelled,
                    content: fullContent.trimmingCharacters(in: .whitespacesAndNewlines),
                    thinking: fullThinking.trimmingCharacters(in: .whitespacesAndNewlines),
                    conversationId: finalConversationId,
                    structuredOutputData: structuredData,
                    media: media
                ))
            }
        }
    }

    private static func modelAlreadySpecifiesEffort(_ model: String?) -> Bool {
        guard let m = model?.lowercased(), !m.isEmpty else { return false }
        let suffixes = ["-none", "-low", "-medium", "-high", "-xhigh", "-max"]
        return suffixes.contains { m.hasSuffix($0) }
    }

    private static func extractToolDetail(from su: [String: Any]) -> String {
        let keys = ["command", "CommandLine", "path", "file_path", "prompt", "query", "url", "description", "model", "generationId"]
        func pick(_ dict: [String: Any]) -> String {
            for k in keys {
                if let s = dict[k] as? String {
                    let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { return t }
                }
            }
            return ""
        }
        for box in ["tool_input", "input", "args", "arguments", "params"] {
            if let sub = su[box] as? [String: Any] {
                let f = pick(sub)
                if !f.isEmpty { return f }
            } else if let s = su[box] as? String, let data = s.data(using: .utf8),
                      let sub = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                let f = pick(sub)
                if !f.isEmpty { return f }
            }
        }
        return pick(su)
    }

    private static func extractJsonDataFromText(_ text: String) -> Data? {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```json") {
            cleaned = String(cleaned.dropFirst(7))
        } else if cleaned.hasPrefix("```") {
            cleaned = String(cleaned.dropFirst(3))
        }
        if cleaned.hasSuffix("```") {
            cleaned = String(cleaned.dropLast(3))
        }
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        if let d = cleaned.data(using: .utf8),
           (try? JSONSerialization.jsonObject(with: d)) != nil {
            return d
        }
        if let first = cleaned.firstIndex(of: "{"), let last = cleaned.lastIndex(of: "}"), first < last {
            let sub = String(cleaned[first...last])
            if let d = sub.data(using: .utf8),
               (try? JSONSerialization.jsonObject(with: d)) != nil {
                return d
            }
        }
        return nil
    }

    static func extractMediaLinks(from text: String) -> [MediaLink] {
        guard !text.isEmpty else { return [] }
        let pattern = #"https?://[^\s<>"'`)\]]+"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        var seen = Set<String>()
        var results: [MediaLink] = []

        for match in regex.matches(in: text, range: range) {
            guard let r = Range(match.range, in: text) else { continue }
            var url = String(text[r])
            while let last = url.last, [")", ".", ",", ";", "'", "\"", "`", "]"].contains(String(last)) {
                url.removeLast()
            }
            guard !url.isEmpty, !seen.contains(url) else { continue }
            let lower = url.lowercased()
            let isVideo = lower.range(of: #"\.(mp4|mov|webm|m4v)(\?|$)"#, options: .regularExpression) != nil
                || lower.contains("/video/")
            let isImage = lower.range(of: #"\.(png|jpg|jpeg|webp|gif|avif)(\?|$)"#, options: .regularExpression) != nil
                || lower.contains("raw.githubusercontent.com")
            if isVideo || isImage {
                seen.insert(url)
                results.append(MediaLink(url: url, type: isVideo ? "video" : "image"))
            }
        }
        return results
    }
}
