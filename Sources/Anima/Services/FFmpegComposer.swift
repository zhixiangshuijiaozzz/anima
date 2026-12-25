import Foundation

struct ClipInput: Sendable {
    let videoUrl: String
    let dialogue: String
    let durationSec: Int
}

final class FFmpegComposer {
    static let shared = FFmpegComposer()
    private init() {}

    func compose(
        workspacePath: String,
        episodeTitle: String,
        aspectRatio: String,
        clips: [ClipInput]
    ) async throws -> ExportRecord {
        guard let ffmpegPath = AgyRunner.shared.findFfmpegBin() else {
            throw NSError(domain: "Anima", code: 20, userInfo: [NSLocalizedDescriptionKey: "未检测到本机 FFmpeg，请先运行 brew install ffmpeg"])
        }
        guard !clips.isEmpty else {
            throw NSError(domain: "Anima", code: 21, userInfo: [NSLocalizedDescriptionKey: "至少需要 1 个带视频的分镜才能合成"])
        }

        let exportDir = URL(fileURLWithPath: workspacePath, isDirectory: true)
            .appendingPathComponent("07_成片导出", isDirectory: true)
        let workId = "export_\(Int(Date().timeIntervalSince1970))_\(UUID().uuidString.prefix(4).lowercased())"
        let tmpDir = exportDir.appendingPathComponent(".tmp_\(workId)", isDirectory: true)

        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let (targetW, targetH): (Int, Int) = {
            switch aspectRatio {
            case "9:16": return (720, 1280)
            case "1:1": return (1080, 1080)
            default: return (1280, 720)
            }
        }()

        var normalizedPaths: [String] = []
        var srtEntries: [String] = []
        var cursorSec: Double = 0

        for (idx, clip) in clips.enumerated() {
            let localSrc = try await resolveLocalVideoPath(clip.videoUrl, tmpDir: tmpDir, index: idx)
            let normPath = tmpDir.appendingPathComponent(String(format: "norm_%03d.mp4", idx)).path
            let hasAudio = await probeHasAudio(ffmpegPath: ffmpegPath, filePath: localSrc)

            let vf = "scale=\(targetW):\(targetH):force_original_aspect_ratio=decrease,pad=\(targetW):\(targetH):(ow-iw)/2:(oh-ih)/2:black,setsar=1,fps=30"
            let args: [String] = hasAudio
                ? [
                    "-y", "-i", localSrc,
                    "-vf", vf,
                    "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p",
                    "-c:a", "aac", "-ar", "44100", "-ac", "2",
                    normPath
                ]
                : [
                    "-y", "-i", localSrc,
                    "-f", "lavfi", "-i", "anullsrc=channel_layout=stereo:sample_rate=44100",
                    "-shortest",
                    "-vf", vf,
                    "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p",
                    "-c:a", "aac", "-ar", "44100", "-ac", "2",
                    normPath
                ]

            let (code, errText) = await runProcess(executable: ffmpegPath, arguments: args)
            guard code == 0 else {
                throw NSError(domain: "Anima", code: Int(code), userInfo: [NSLocalizedDescriptionKey: "转码分镜 #\(idx + 1) 失败：\(errText.suffix(240))"])
            }
            normalizedPaths.append(normPath)

            let dur = Double(max(1, clip.durationSec))
            let dlg = clip.dialogue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !dlg.isEmpty {
                srtEntries.append("\(srtEntries.count + 1)\n\(formatSrtTime(cursorSec)) --> \(formatSrtTime(cursorSec + dur))\n\(dlg)\n")
            }
            cursorSec += dur
        }

        let listFile = tmpDir.appendingPathComponent("concat.txt")
        let listContent = normalizedPaths
            .map { "file '\($0.replacingOccurrences(of: "'", with: "'\\''"))'" }
            .joined(separator: "\n")
        try listContent.write(to: listFile, atomically: true, encoding: .utf8)

        let cleanTitle = episodeTitle
            .replacingOccurrences(of: #"[^\p{Han}a-zA-Z0-9_-]"#, with: "_", options: .regularExpression)
            .prefix(28)
        let outName = "\(cleanTitle.isEmpty ? "anima" : String(cleanTitle))_\(workId).mp4"
        let outURL = exportDir.appendingPathComponent(outName)

        let (concatCode, concatErr) = await runProcess(
            executable: ffmpegPath,
            arguments: ["-y", "-f", "concat", "-safe", "0", "-i", listFile.path, "-c", "copy", outURL.path]
        )
        guard concatCode == 0 else {
            throw NSError(domain: "Anima", code: Int(concatCode), userInfo: [NSLocalizedDescriptionKey: "拼接成片失败：\(concatErr.suffix(240))"])
        }

        var srtPath = ""
        if !srtEntries.isEmpty {
            let srtURL = exportDir.appendingPathComponent(outName.replacingOccurrences(of: ".mp4", with: ".srt"))
            try srtEntries.joined(separator: "\n").write(to: srtURL, atomically: true, encoding: .utf8)
            srtPath = srtURL.path
        }

        let attrs = try FileManager.default.attributesOfItem(atPath: outURL.path)
        let fileSize = (attrs[.size] as? NSNumber)?.int64Value ?? 0

        return ExportRecord(
            id: workId,
            fileName: outName,
            localPath: outURL.path,
            srtPath: srtPath,
            clipCount: clips.count,
            sizeBytes: fileSize,
            createdAt: Date().timeIntervalSince1970
        )
    }

    private func resolveLocalVideoPath(_ urlStr: String, tmpDir: URL, index: Int) async throws -> String {
        if urlStr.hasPrefix("file://"), let u = URL(string: urlStr), FileManager.default.fileExists(atPath: u.path) {
            return u.path
        }
        if FileManager.default.fileExists(atPath: urlStr) {
            return urlStr
        }
        guard let remote = URL(string: urlStr), ["http", "https"].contains(remote.scheme?.lowercased() ?? "") else {
            throw NSError(domain: "Anima", code: 22, userInfo: [NSLocalizedDescriptionKey: "不支持的视频路径：\(urlStr)"])
        }
        let (data, resp) = try await URLSession.shared.data(from: remote)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(domain: "Anima", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "下载视频分镜失败（HTTP \(http.statusCode)）"])
        }
        let target = tmpDir.appendingPathComponent("dl_\(index).mp4")
        try data.write(to: target)
        return target.path
    }

    private func probeHasAudio(ffmpegPath: String, filePath: String) async -> Bool {
        let (_, stderr) = await runProcess(executable: ffmpegPath, arguments: ["-i", filePath, "-hide_banner"])
        return stderr.range(of: #"Stream #\d+:\d+.*Audio:"#, options: .regularExpression) != nil
    }

    private func runProcess(executable: String, arguments: [String]) async -> (Int32, String) {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: executable)
                proc.arguments = arguments
                let errPipe = Pipe()
                proc.standardOutput = FileHandle.nullDevice
                proc.standardError = errPipe
                do {
                    try proc.run()
                    let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    proc.waitUntilExit()
                    continuation.resume(returning: (proc.terminationStatus, String(data: errData, encoding: .utf8) ?? ""))
                } catch {
                    continuation.resume(returning: (-1, error.localizedDescription))
                }
            }
        }
    }

    private func formatSrtTime(_ sec: Double) -> String {
        let totalMs = max(0, Int((sec * 1000).rounded()))
        let h = totalMs / 3_600_000
        let m = (totalMs % 3_600_000) / 60_000
        let s = (totalMs % 60_000) / 1000
        let ms = totalMs % 1000
        return String(format: "%02d:%02d:%02d,%03d", h, m, s, ms)
    }
}
