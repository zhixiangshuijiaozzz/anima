import SwiftUI

struct PipelineCanvasView: View {
    @ObservedObject var state: AppState
    @State private var zoom: CGFloat = 1.0

    var body: some View {
        let p = state.palette
        VStack(spacing: 0) {
            if let proj = state.currentProject, let ep = state.currentEpisode {
                let readyVideos = ep.shots.filter { !$0.videoUrl.isEmpty }.count

                HStack(spacing: 8) {
                    Text("节点画布")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(p.ink)
                    Text("\(proj.assets.count) 锚点 · \(ep.shots.count) 镜 · \(readyVideos) 成片")
                        .font(.system(size: 13))
                        .foregroundStyle(p.muted)
                    Spacer()
                    HStack(spacing: 4) {
                        GlassIconButton(systemImage: "minus", palette: p, size: 22, iconSize: 10) {
                            zoom = max(0.7, zoom - 0.1)
                        }
                        Text("\(Int(zoom * 100))%")
                            .font(.system(size: 12.5))
                            .foregroundStyle(p.secondary)
                            .frame(width: 36)
                        GlassIconButton(systemImage: "plus", palette: p, size: 22, iconSize: 10) {
                            zoom = min(1.3, zoom + 0.1)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                Divider().overlay(p.edge)

                ScrollView([.horizontal, .vertical]) {
                    HStack(alignment: .top, spacing: 20) {
                        // Script Node
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Label("剧本", systemImage: "doc.text")
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(p.solid)
                                Spacer()
                                Text(proj.aspectRatio)
                                    .font(.system(size: 12))
                                    .foregroundStyle(p.muted)
                            }
                            Text(ep.title)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(p.ink)
                            Text(ep.script.isEmpty ? "暂无剧本" : ep.script)
                                .font(.system(size: 13))
                                .foregroundStyle(p.secondary)
                                .lineLimit(4)
                            GlassPillButton(title: "编辑", palette: p, compact: true) {
                                state.activeTab = .storyboard
                            }
                        }
                        .padding(12)
                        .frame(width: 220)
                        .background(p.subtle)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(p.accentEdge, lineWidth: 0.8))

                        Image(systemName: "arrow.right")
                            .font(.system(size: 14))
                            .foregroundStyle(p.muted)
                            .padding(.top, 42)

                        // Anchors Column
                        VStack(alignment: .leading, spacing: 7) {
                            Text("锚点").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(p.muted)
                            ForEach(proj.assets) { asset in
                                let linked = state.selectedShot?.assetIds.contains(asset.id) == true
                                HStack(spacing: 8) {
                                    RemoteThumbView(urlString: asset.displayImageUrl, fallbackIcon: asset.kind.systemImage, palette: p)
                                        .frame(width: 30, height: 30)
                                        .clipShape(RoundedRectangle(cornerRadius: 7))
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(asset.name)
                                            .font(.system(size: 13.5, weight: .medium))
                                            .foregroundStyle(p.ink)
                                            .lineLimit(1)
                                        Text(asset.githubUrl.isEmpty ? asset.kind.label : "已锁定")
                                            .font(.system(size: 12))
                                            .foregroundStyle(asset.githubUrl.isEmpty ? p.muted : p.positive)
                                    }
                                    Spacer()
                                }
                                .padding(7)
                                .frame(width: 190)
                                .background(p.subtle)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(linked ? p.accentEdge : p.edge, lineWidth: linked ? 1 : 0.6))
                            }
                        }

                        Image(systemName: "arrow.right")
                            .font(.system(size: 14))
                            .foregroundStyle(p.muted)
                            .padding(.top, 42)

                        // Shots Column
                        VStack(alignment: .leading, spacing: 7) {
                            Text("分镜").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(p.muted)
                            ForEach(ep.shots) { shot in
                                let active = state.selectedShot?.id == shot.id
                                HStack(spacing: 8) {
                                    Text(shot.code)
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(p.solid)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(p.selected)
                                        .clipShape(Capsule())
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(shot.title)
                                            .font(.system(size: 13.5, weight: .medium))
                                            .foregroundStyle(p.ink)
                                            .lineLimit(1)
                                        HStack(spacing: 6) {
                                            Circle().fill(shot.keyframeUrl.isEmpty ? p.muted.opacity(0.35) : p.solid).frame(width: 5, height: 5)
                                            Circle().fill(shot.videoUrl.isEmpty ? p.muted.opacity(0.35) : p.positive).frame(width: 5, height: 5)
                                            Text("\(shot.durationSec)s").font(.system(size: 12)).foregroundStyle(p.muted)
                                        }
                                    }
                                    Spacer()
                                    GlassIconButton(systemImage: "sparkles", palette: p, size: 22, iconSize: 10, helpText: "AI 生图") {
                                        state.dispatchShotKeyframe(shot)
                                    }
                                    GlassIconButton(systemImage: "film", palette: p, accent: p.solid, size: 22, iconSize: 10, helpText: "1080P 视频") {
                                        state.dispatchShotVideo(shot, hd1080: true)
                                    }
                                }
                                .padding(8)
                                .frame(width: 260)
                                .background(p.subtle)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(active ? p.accentEdge : p.edge, lineWidth: active ? 1.1 : 0.6))
                                .onTapGesture { state.selectedShotId = shot.id }
                            }
                        }

                        Image(systemName: "arrow.right")
                            .font(.system(size: 14))
                            .foregroundStyle(p.muted)
                            .padding(.top, 42)

                        // Export Node
                        VStack(alignment: .leading, spacing: 8) {
                            Label("合成", systemImage: "checkmark.seal.fill")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(p.positive)
                            Text("\(readyVideos) / \(ep.shots.count) 镜头就绪")
                                .font(.system(size: 13.5))
                                .foregroundStyle(p.ink)
                            GlassPillButton(title: "前往合成", palette: p, prominent: true, compact: true) {
                                state.activeTab = .timeline
                            }
                        }
                        .padding(12)
                        .frame(width: 190)
                        .background(p.subtle)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(p.positive.opacity(0.4), lineWidth: 0.8))
                    }
                    .padding(20)
                    .scaleEffect(zoom, anchor: .topLeading)
                }
            }
        }
        .animaCard(p)
    }
}
