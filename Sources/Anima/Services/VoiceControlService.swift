import AppKit
import AVFoundation
import Foundation
import Speech
import SwiftUI

enum VoiceListenTarget: Equatable {
    case directorCommand
    case worldBibleIdea
    case scriptIdea
}

/// Native macOS Apple Speech Recognition (SFSpeechRecognizer + AVAudioEngine)
/// and Speech Synthesis (AVSpeechSynthesizer) service.
/// Designed to NEVER interrupt or auto-send while the user is thinking/pausing;
/// text streams live into the input box until the user explicitly clicks Send or Stop.
@MainActor
final class VoiceControlService: NSObject, ObservableObject {
    @Published var isListening: Bool = false
    @Published var activeTarget: VoiceListenTarget? = nil
    @Published var liveTranscript: String = ""
    @Published var statusText: String = ""
    @Published var errorMessage: String? = nil
    @Published var audioLevel: CGFloat = 0.0
    @Published var isSpeaking: Bool = false
    @Published var permissionDenied: Bool = false

    private var speechRecognizer: SFSpeechRecognizer?
    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?

    /// Accumulated confirmed segments if Apple Speech splits a long pause into multiple utterances
    private var accumulatedText: String = ""
    private var currentSegmentText: String = ""
    private var onLiveTextUpdate: ((String, VoiceListenTarget) -> Void)?
    private var onCommitSend: ((String, VoiceListenTarget) -> Void)?
    private var isRestartingSegment: Bool = false

    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        self.speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN")) ?? SFSpeechRecognizer()
        self.synthesizer.delegate = self
    }

    var fullTranscript: String {
        let a = accumulatedText.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = currentSegmentText.trimmingCharacters(in: .whitespacesAndNewlines)
        if a.isEmpty { return b }
        if b.isEmpty { return a }
        return "\(a)\(b)"
    }

    // MARK: - Listening Lifecycle

    func startListening(
        target: VoiceListenTarget,
        onPartial: ((String, VoiceListenTarget) -> Void)? = nil,
        onCommit: ((String, VoiceListenTarget) -> Void)? = nil
    ) {
        stopSpeaking()
        errorMessage = nil
        permissionDenied = false
        accumulatedText = ""
        currentSegmentText = ""
        liveTranscript = ""
        onLiveTextUpdate = onPartial
        onCommitSend = onCommit

        Task {
            let granted = await requestPermissions()
            guard granted else { return }
            self.beginRecognitionSession(target: target, isResume: false)
        }
    }

    /// Stops microphone and keeps transcript in the input field (does NOT auto-send)
    func stopListeningKeepText() {
        let capturedTarget = activeTarget
        let text = fullTranscript
        isRestartingSegment = false
        teardownAudioAndTask()

        isListening = false
        activeTarget = nil
        audioLevel = 0
        statusText = ""

        if let capturedTarget, !text.isEmpty {
            onLiveTextUpdate?(text, capturedTarget)
        }
        accumulatedText = ""
        currentSegmentText = ""
        liveTranscript = ""
    }

    /// Stops microphone and explicitly commits/sends (ONLY called when user clicks Send)
    func stopAndCommit() {
        let capturedTarget = activeTarget
        let text = fullTranscript
        let commitCb = onCommitSend
        isRestartingSegment = false
        teardownAudioAndTask()

        isListening = false
        activeTarget = nil
        audioLevel = 0
        statusText = ""
        accumulatedText = ""
        currentSegmentText = ""
        liveTranscript = ""

        if let capturedTarget, !text.isEmpty {
            commitCb?(text, capturedTarget)
        }
    }

    /// Cancels current listening session and clears current spoken transcript
    func cancelListening() {
        isRestartingSegment = false
        teardownAudioAndTask()
        isListening = false
        activeTarget = nil
        audioLevel = 0
        statusText = ""
        accumulatedText = ""
        currentSegmentText = ""
        liveTranscript = ""
    }

    func openSystemPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Permissions

    private func requestPermissions() async -> Bool {
        let speechStatus: SFSpeechRecognizerAuthorizationStatus = await withCheckedContinuation { cont in
            let current = SFSpeechRecognizer.authorizationStatus()
            if current == .notDetermined {
                SFSpeechRecognizer.requestAuthorization { status in
                    cont.resume(returning: status)
                }
            } else {
                cont.resume(returning: current)
            }
        }

        guard speechStatus == .authorized else {
            permissionDenied = true
            errorMessage = "未授权 Apple 语音识别权限，请在「系统设置 → 隐私与安全性 → 语音识别」中允许 Anima。"
            return false
        }

        let micGranted: Bool = await withCheckedContinuation { cont in
            switch AVCaptureDevice.authorizationStatus(for: .audio) {
            case .authorized:
                cont.resume(returning: true)
            case .notDetermined:
                AVCaptureDevice.requestAccess(for: .audio) { ok in
                    cont.resume(returning: ok)
                }
            default:
                cont.resume(returning: false)
            }
        }

        guard micGranted else {
            permissionDenied = true
            errorMessage = "未授权麦克风权限，请在「系统设置 → 隐私与安全性 → 麦克风」中允许 Anima。"
            return false
        }

        return true
    }

    // MARK: - Recognition Engine (Continuous without auto-interrupt)

    private func beginRecognitionSession(target: VoiceListenTarget, isResume: Bool) {
        teardownAudioAndTask()

        guard let recognizer = speechRecognizer ?? SFSpeechRecognizer(locale: Locale(identifier: "zh-CN")) ?? SFSpeechRecognizer() else {
            errorMessage = "当前系统不支持中文语音识别。"
            isListening = false
            activeTarget = nil
            return
        }
        guard recognizer.isAvailable else {
            errorMessage = "Apple 语音识别暂时不可用，请检查系统听写或网络状态。"
            isListening = false
            activeTarget = nil
            return
        }

        let engine = AVAudioEngine()
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if #available(macOS 13.0, *) {
            request.addsPunctuation = true
        }
        request.requiresOnDeviceRecognition = false

        let inputNode = engine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        guard recordingFormat.channelCount > 0, recordingFormat.sampleRate > 0 else {
            errorMessage = "未检测到可用的麦克风输入设备。"
            isListening = false
            activeTarget = nil
            return
        }

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
            request.append(buffer)
            let rms = Self.computeRMS(buffer: buffer)
            Task { @MainActor [weak self] in
                guard let self, self.isListening else { return }
                let smoothed = (self.audioLevel * 0.55) + (rms * 0.45)
                self.audioLevel = min(1.0, max(0.05, smoothed))
            }
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            inputNode.removeTap(onBus: 0)
            errorMessage = "无法启动麦克风：\(error.localizedDescription)"
            isListening = false
            activeTarget = nil
            return
        }

        self.audioEngine = engine
        self.recognitionRequest = request
        self.activeTarget = target
        self.isListening = true
        self.isRestartingSegment = false
        if !isResume {
            self.currentSegmentText = ""
            self.liveTranscript = fullTranscript
        }
        self.statusText = target == .directorCommand
            ? "聆听中… 说完请点「发送」"
            : "口述中… 实时填入输入框"

        self.recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor [weak self] in
                guard let self, self.isListening, !self.isRestartingSegment else { return }

                if let result {
                    let seg = result.bestTranscription.formattedString
                    if !seg.isEmpty {
                        self.currentSegmentText = seg
                        let combined = self.fullTranscript
                        self.liveTranscript = combined
                        if let t = self.activeTarget {
                            self.onLiveTextUpdate?(combined, t)
                        }
                    }

                    // If Apple Speech auto-finalizes after a long pause, lock current text and seamlessly keep listening!
                    // NEVER auto-send without user clicking Send.
                    if result.isFinal, let t = self.activeTarget {
                        self.accumulatedText = self.fullTranscript
                        self.currentSegmentText = ""
                        self.isRestartingSegment = true
                        Task { @MainActor [weak self] in
                            try? await Task.sleep(nanoseconds: 120_000_000)
                            guard let self, self.isListening, self.activeTarget == t else { return }
                            self.beginRecognitionSession(target: t, isResume: true)
                        }
                        return
                    }
                }

                if let error {
                    let nsErr = error as NSError
                    // Ignore manual cancellation (216/203) or Apple silence timeout (1110): seamlessly keep listening!
                    if nsErr.code == 1110, let t = self.activeTarget {
                        self.accumulatedText = self.fullTranscript
                        self.currentSegmentText = ""
                        self.isRestartingSegment = true
                        Task { @MainActor [weak self] in
                            try? await Task.sleep(nanoseconds: 180_000_000)
                            guard let self, self.isListening, self.activeTarget == t else { return }
                            self.beginRecognitionSession(target: t, isResume: true)
                        }
                        return
                    }
                    if nsErr.code != 216 && nsErr.code != 203 {
                        self.errorMessage = "语音识别中断：\(error.localizedDescription)"
                        self.stopListeningKeepText()
                    }
                }
            }
        }
    }

    private func teardownAudioAndTask() {
        if let engine = audioEngine {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
        }
        audioEngine = nil

        recognitionRequest?.endAudio()
        recognitionRequest = nil

        recognitionTask?.cancel()
        recognitionTask = nil
    }

    private nonisolated static func computeRMS(buffer: AVAudioPCMBuffer) -> CGFloat {
        guard let channelData = buffer.floatChannelData?[0] else { return 0 }
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<frameLength {
            let sample = channelData[i]
            sum += sample * sample
        }
        let rms = sqrt(sum / Float(frameLength))
        return CGFloat(min(1.0, max(0.0, rms * 6.5)))
    }

    // MARK: - Apple Native TTS (Optional AI Reply Playback)

    func speak(_ text: String) {
        let cleaned = cleanMarkdownForSpeech(text)
        guard !cleaned.isEmpty else { return }
        stopSpeaking()
        let utterance = AVSpeechUtterance(string: cleaned)
        utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 1.05
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    func stopSpeaking() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
    }

    private func cleanMarkdownForSpeech(_ raw: String) -> String {
        var s = raw
        s = s.replacingOccurrences(of: "```[\\s\\S]*?```", with: "（代码略）", options: .regularExpression)
        s = s.replacingOccurrences(of: "https?://\\S+", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "[#*`>_~|\\[\\]]", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count > 260 {
            return String(trimmed.prefix(260)) + "。"
        }
        return trimmed
    }
}

extension VoiceControlService: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.isSpeaking = false
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.isSpeaking = false
        }
    }
}
