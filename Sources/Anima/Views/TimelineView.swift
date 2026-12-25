import AppKit
import AVKit
import SwiftUI

struct TimelineView: View {
    @ObservedObject var state: AppState
    @State private var excludedIds: Set<String> = []
    @State private var composing: Bool = false
    @State private var composeError: String? = nil
    @State private var selectedExportId: String? = nil

    var body: some View {
        let p = state.palette
        VStack(spacing: 0) {
            if let proj = state.currentProject, let ep = state.currentEpisode {
                let selectedClips = ep.shots.filter { !$0.videoUrl.isEmpty && !excludedIds.contains($0.id) }
                let totalSec = selectedClips.reduce(0) { $0 + max(1, $1.durationSec) }
                let activeExport = proj.exports.first(where: { $0.id == selectedExportId }) ?? proj.exports.first

                HStack(spacing: 8) {
                    Text("时间轴")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(p.ink)
                    Text("\(selectedClips.count) 镜 · \(totalSec)s · \(proj.aspectRatio)")
                        .font(.system(size: 12.5))
                        .foregroundStyle(p.muted)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(p.subtle)
                        .clipShape(Capsule())
                    Spacer()

                    GlassPillButton(
                        title: composing ? "合成中…" : "合成 MP4",
                        systemImage: "play.fill",
                        palette: p,
                        prominent: true,
                        compact: true,
                        disabled: selectedClips.isEmpty || !state.env.ffmpegInstalled,
                        loading: composing
                    ) {
                        runCompose(project: proj, episode: ep, clips: selectedClips)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)

                Divider().overlay(p.edge)

                if let err = composeError {
                    HStack {
                        Text(err).font(.system(size: 13)).foregroundStyle(p.danger)
                        Spacer()
                        GlassIconButton(systemImage: "xmark", palette: p, accent: p.danger, size: 20, iconSize: 9.5) {
                            composeError = nil
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(p.dangerSoft)
                }

                HSplitView {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(Array(ep.shots.enumerated()), id: \.element.id) { idx, shot in
                                let hasVid = !shot.videoUrl.isEmpty
                                let included = hasVid && !excludedIds.contains(shot.id)
                                HStack(spacing: 9) {
                                    Button {
                                        if excludedIds.contains(shot.id) { excludedIds.remove(shot.id) }
                                        else { excludedIds.insert(shot.id) }
                                    } label: {
                                        Image(systemName: included ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 16))
                                            .foregroundStyle(hasVid ? (included ? p.solid : p.muted) : p.muted.opacity(0.35))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(!hasVid)

                                    RemoteThumbView(urlString: shot.keyframeUrl, fallbackIcon: hasVid ? "film" : "video.slash", palette: p)
                                        .frame(width: 60, height: 36)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))

                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 5) {
                                            Text(shot.code)
                                                .font(.system(size: 12, weight: .bold))
                                                .foregroundStyle(p.solid)
                                            Text(shot.title)
                                                .font(.system(size: 13.5, weight: .medium))
                                                .foregroundStyle(p.ink)
                                                .lineLimit(1)
                                            Text("\(shot.durationSec)s")
                                                .font(.system(size: 12))
                                                .foregroundStyle(p.muted)
                                        }
                                        Text(shot.dialogue.isEmpty ? "无台词" : shot.dialogue)
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(p.secondary)
                                            .lineLimit(1)
                                    }

                                    Spacer()

                                    HStack(spacing: 2) {
                                        GlassIconButton(systemImage: "chevron.up", palette: p, size: 20, iconSize: 9.5, disabled: idx == 0) {
                                            state.moveShot(from: idx, delta: -1)
                                        }
                                        GlassIconButton(systemImage: "chevron.down", palette: p, size: 20, iconSize: 9.5, disabled: idx == ep.shots.count - 1) {
                                            state.moveShot(from: idx, delta: 1)
                                        }
                                    }
                                }
                                .padding(8)
                                .background(p.subtle.opacity(included ? 1 : 0.45))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(p.edge, lineWidth: 0.6))
                            }
                        }
                        .padding(12)
                    }
                    .frame(minWidth: 300)

                    VStack(alignment: .leading, spacing: 10) {
                        ZStack {
                            Color.black.opacity(0.45)
                            if let exp = activeExport, FileManager.default.fileExists(atPath: exp.localPath) {
                                InlineVideoBox(url: URL(fileURLWithPath: exp.localPath))
                            } else {
                                Image(systemName: "film")
                                    .font(.system(size: 24))
                                    .foregroundStyle(p.muted.opacity(0.5))
                            }
                        }
                        .frame(height: 190)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(p.edge, lineWidth: 0.6))

                        if let exp = activeExport {
                            HStack(spacing: 6) {
                                GlassPillButton(title: "Finder", systemImage: "folder", palette: p, prominent: true, compact: true) {
                                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: exp.localPath)])
                                }
                                if !exp.srtPath.isEmpty {
                                    GlassPillButton(title: "SRT", systemImage: "captions.bubble", palette: p, compact: true) {
                                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: exp.srtPath)])
                                    }
                                }
                            }
                        }

                        ScrollView {
                            LazyVStack(spacing: 5) {
                                ForEach(proj.exports) { exp in
                                    let active = activeExport?.id == exp.id
                                    Button {
                                        selectedExportId = exp.id
                                    } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(exp.fileName)
                                                    .font(.system(size: 13, weight: .medium))
                                                    .foregroundStyle(p.ink)
                                                    .lineLimit(1)
                                                Text("\(exp.clipCount) 镜 · \(formatBytes(exp.sizeBytes))")
                                                    .font(.system(size: 12))
                                                    .foregroundStyle(p.muted)
                                            }
                                            Spacer()
                                        }
                                        .padding(8)
                                        .background(active ? p.selected : p.subtle)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(12)
                    .frame(minWidth: 250)
                }
            }
        }
        .animaCard(p)
    }

    private func runCompose(project: DramaProject, episode: EpisodeItem, clips: [ShotItem]) {
        composing = true
        composeError = nil
        let inputs = clips.map { ClipInput(videoUrl: $0.videoUrl, dialogue: $0.dialogue, durationSec: $0.durationSec) }
        Task {
            do {
                let rec = try await FFmpegComposer.shared.compose(
                    workspacePath: project.workspacePath,
                    episodeTitle: episode.title,
                    aspectRatio: project.aspectRatio,
                    clips: inputs
                )
                state.mutateCurrentProject { $0.exports.insert(rec, at: 0) }
                selectedExportId = rec.id
                state.showToast("已合成：\(rec.fileName)")
            } catch {
                composeError = error.localizedDescription
            }
            composing = false
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let mb = Double(bytes) / (1024 * 1024)
        if mb < 1 { return String(format: "%.1f KB", Double(bytes) / 1024) }
        return String(format: "%.2f MB", mb)
    }
}
