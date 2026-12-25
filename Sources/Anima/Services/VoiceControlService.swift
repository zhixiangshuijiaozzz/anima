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
    private var silenceTimer: Timer?
    private var onFinalResult: ((String, VoiceListenTarget) -> Void)?
    private var onPartialResult: ((String, VoiceListenTarget) -> Void)?
    private var autoSubmitOnSilence: Bool = true
    private var hasDeliveredCurrentSession: Bool = false

    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        self.speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN")) ?? SFSpeechRecognizer()
        self.synthesizer.delegate = self
    }

    // MARK: - Listening Lifecycle

    func toggleListening(
        target: VoiceListenTarget,
        autoSubmit: Bool = true,
        onPartial: ((String, VoiceListenTarget) -> Void)? = nil,
        onFinal: @escaping (String, VoiceListenTarget) -> Void
    ) {
        if isListening {
            if activeTarget == target {
                stopListening(commit: true)
            } else {
                stopListening(commit: false)
                startListening(target: target, autoSubmit: autoSubmit, onPartial: onPartial, onFinal: onFinal)
            }
        } else {
            startListening(target: target, autoSubmit: autoSubmit, onPartial: onPartial, onFinal: onFinal)
        }
    }

    func startListening(
        target: VoiceListenTarget,
        autoSubmit: Bool = true,
        onPartial: ((String, VoiceListenTarget) -> Void)? = nil,
        onFinal: @escaping (String, VoiceListenTarget) -> Void
    ) {
        stopSpeaking()
        errorMessage = nil
        permissionDenied = false
        autoSubmitOnSilence = autoSubmit
        onPartialResult = onPartial
        onFinalResult = onFinal
        hasDeliveredCurrentSession = false

        Task {
            let granted = await requestPermissions()
            guard granted else { return }
            self.beginRecognitionSession(target: target)
        }
    }

    func stopListening(commit: Bool) {
        silenceTimer?.invalidate()
        silenceTimer = nil

        let capturedText = liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        let capturedTarget = activeTarget
        let callback = onFinalResult

        teardownAudioAndTask()

        isListening = false
        activeTarget = nil
        audioLevel = 0
        statusText = ""

        if commit, !hasDeliveredCurrentSession, !capturedText.isEmpty, let capturedTarget {
            hasDeliveredCurrentSession = true
            liveTranscript = ""
            callback?(capturedText, capturedTarget)
        } else {
            liveTranscript = ""
        }
    }

    func cancelListening() {
        stopListening(commit: false)
    }

    func openSystemPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Permissions

    private func requestPermissions() async -> Bool {
        // 1. Speech Recognition authorization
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

        // 2. Microphone authorization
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

    // MARK: - Recognition Engine

    private func beginRecognitionSession(target: VoiceListenTarget) {
        teardownAudioAndTask()

        guard let recognizer = speechRecognizer ?? SFSpeechRecognizer(locale: Locale(identifier: "zh-CN")) ?? SFSpeechRecognizer() else {
            errorMessage = "当前系统不支持中文语音识别。"
            return
        }
        guard recognizer.isAvailable else {
            errorMessage = "Apple 语音识别暂时不可用，请检查系统听写或网络状态。"
            return
        }

        let engine = AVAudioEngine()
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if #available(macOS 13.0, *) {
            request.addsPunctuation = true
        }
        // Let Apple Speech choose the best available engine (on-device when downloaded, Apple server fallback for domain nouns)
        request.requiresOnDeviceRecognition = false

        let inputNode = engine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        guard recordingFormat.channelCount > 0, recordingFormat.sampleRate > 0 else {
            errorMessage = "未检测到可用的麦克风输入设备。"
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
            return
        }

        self.audioEngine = engine
        self.recognitionRequest = request
        self.activeTarget = target
        self.liveTranscript = ""
        self.isListening = true
        self.statusText = target == .directorCommand
            ? (autoSubmitOnSilence ? "聆听中… 说完停顿自动发送" : "聆听中… 点击完成发送")
            : "口述中… 实时填入输入框"

        self.recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let result {
                    let text = result.bestTranscription.formattedString
                    if !text.isEmpty {
                        self.liveTranscript = text
                        if let t = self.activeTarget {
                            self.onPartialResult?(text, t)
                        }
                        if self.autoSubmitOnSilence && self.activeTarget == .directorCommand {
                            self.resetSilenceTimer()
                        }
                    }
                    if result.isFinal {
                        self.stopListening(commit: true)
                        return
                    }
                }

                if let error {
                    // Ignore cancellation noise when user manually stops
                    if self.isListening {
                        let nsErr = error as NSError
                        // Code 1110 = no speech detected; 216/203 = cancelled
                        if nsErr.code == 1110 {
                            self.stopListening(commit: !self.liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        } else if nsErr.code != 216 && nsErr.code != 203 {
                            self.errorMessage = "语音识别中断：\(error.localizedDescription)"
                            self.stopListening(commit: !self.liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }
            }
        }
    }

    private func resetSilenceTimer() {
        silenceTimer?.invalidate()
        silenceTimer = Timer.scheduledTimer(withTimeInterval: 1.75, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isListening else { return }
                if !self.liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self.stopListening(commit: true)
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
        // Scale typical voice RMS (0.01 - 0.18) to 0...1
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
        // Strip code blocks and URLs so TTS stays natural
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
