import SwiftUI

/// Minimalist monochrome waveform visualizer driven by live microphone RMS level.
struct VoiceWaveformBars: View {
    let level: CGFloat
    let color: Color
    let active: Bool

    private let multipliers: [CGFloat] = [0.45, 0.82, 1.0, 0.72, 0.42]

    var body: some View {
        HStack(spacing: 2.5) {
            ForEach(0..<multipliers.count, id: \.self) { idx in
                let h = active ? max(4, min(18, 4 + level * 16 * multipliers[idx])) : 4
                Capsule()
                    .fill(color)
                    .frame(width: 2.5, height: h)
                    .animation(.easeOut(duration: 0.08), value: level)
            }
        }
        .frame(height: 18)
    }
}

/// Floating bottom HUD pill shown only while listening for director voice control or displaying a voice permission error.
/// NEVER auto-sends: user always clicks Send (↑) or Stop Mic to keep text in the input box.
struct VoiceFloatingHUD: View {
    @ObservedObject var state: AppState
    @ObservedObject var voice: VoiceControlService

    var body: some View {
        let p = state.palette
        let showListening = voice.isListening && voice.activeTarget == .directorCommand
        let showError = !voice.isListening && voice.errorMessage != nil
        let displayText = state.directorDraftText.trimmingCharacters(in: .whitespacesAndNewlines)

        if showListening || showError {
            HStack(spacing: 12) {
                if showListening {
                    ZStack {
                        Circle()
                            .fill(p.danger.opacity(0.18))
                            .frame(width: 32, height: 32)
                        VoiceWaveformBars(level: voice.audioLevel, color: p.danger, active: true)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(displayText.isEmpty ? "正在聆听… 放心慢慢说，说完点右侧「发送」" : displayText)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(displayText.isEmpty ? p.secondary : p.ink)
                            .lineLimit(2)

                        HStack(spacing: 8) {
                            Text("Apple 语音 · 实时写入输入框，不会自动打断")
                                .font(.system(size: 11.5))
                                .foregroundStyle(p.muted)
                            Text("⌘⇧V 停麦")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(p.muted)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(p.subtle)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                    }
                    .frame(minWidth: 240, maxWidth: 440, alignment: .leading)

                    GlassIconButton(
                        systemImage: "mic.slash",
                        palette: p,
                        size: 28,
                        iconSize: 12,
                        helpText: "停止收音（文字保留在输入框，稍后手动点发送）"
                    ) {
                        voice.stopListeningKeepText()
                    }

                    GlassIconButton(
                        systemImage: "xmark",
                        palette: p,
                        size: 28,
                        iconSize: 11.5,
                        helpText: "取消并清空本次口述"
                    ) {
                        state.cancelVoiceDirectorAndRestoreDraft()
                    }

                    Button {
                        state.commitVoiceAndSendNow()
                    } label: {
                        HStack(spacing: 4) {
                            Text("发送")
                                .font(.system(size: 12.5, weight: .semibold))
                            Image(systemName: "arrow.up")
                                .font(.system(size: 11.5, weight: .bold))
                        }
                        .foregroundStyle(displayText.isEmpty ? p.muted : p.onSolid)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(displayText.isEmpty ? p.soft : p.solid)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(displayText.isEmpty)
                    .help("停止收音并发送")
                } else if let err = voice.errorMessage {
                    Image(systemName: "mic.slash")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(p.danger)

                    Text(err)
                        .font(.system(size: 13))
                        .foregroundStyle(p.ink)
                        .lineLimit(2)
                        .frame(maxWidth: 380, alignment: .leading)

                    if voice.permissionDenied {
                        GlassPillButton(title: "系统设置", systemImage: "gear", palette: p, prominent: true, compact: true) {
                            voice.openSystemPrivacySettings()
                        }
                    }

                    GlassIconButton(systemImage: "xmark", palette: p, size: 24, iconSize: 11) {
                        voice.errorMessage = nil
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                ZStack {
                    VisualEffectView(material: p.isDark ? .hudWindow : .popover, blendingMode: .withinWindow)
                    p.elevated
                }
            )
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [p.glassHighlightTop, p.edge],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
            )
            .shadow(color: Color.black.opacity(p.isDark ? 0.50 : 0.16), radius: 24, y: 10)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .animation(.spring(response: 0.28, dampingFraction: 0.84), value: showListening)
        }
    }
}

/// Inline dictation pill button for text editors inside sheets (WorldBible / Script creation).
struct VoiceDictationChip: View {
    @ObservedObject var voice: VoiceControlService
    let target: VoiceListenTarget
    let palette: AnimaPalette
    @Binding var text: String

    @State private var baseTextBeforeDictation: String = ""

    private var isActive: Bool {
        voice.isListening && voice.activeTarget == target
    }

    var body: some View {
        Button {
            if isActive {
                voice.stopListeningKeepText()
            } else {
                baseTextBeforeDictation = text.trimmingCharacters(in: .whitespacesAndNewlines)
                voice.startListening(
                    target: target,
                    onPartial: { partial, _ in
                        text = baseTextBeforeDictation.isEmpty ? partial : "\(baseTextBeforeDictation)\n\(partial)"
                    },
                    onCommit: nil
                )
            }
        } label: {
            HStack(spacing: 6) {
                if isActive {
                    VoiceWaveformBars(level: voice.audioLevel, color: palette.danger, active: true)
                        .scaleEffect(0.78)
                    Text("停止收音")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.danger)
                } else {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.secondary)
                    Text("Apple 语音口述")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4.5)
            .background(isActive ? palette.dangerSoft : palette.soft)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(isActive ? "点击停止语音口述（保留全部已说内容）" : "使用 Apple 原生语音直接口述填入，不会自动提交")
        .onDisappear {
            if isActive {
                voice.stopListeningKeepText()
            }
        }
    }
}
