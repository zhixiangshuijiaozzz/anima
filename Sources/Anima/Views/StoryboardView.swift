import AVKit
import SwiftUI

struct StoryboardView: View {
    @ObservedObject var state: AppState
    @AppStorage("anima.scriptAreaHeight") private var scriptAreaHeight: Double = 96
    @AppStorage("anima.styleBoxWidth") private var styleBoxWidth: Double = 240
    @State private var shotCount: Int = 6
    @State private var scriptExpanded: Bool = true
    @State private var scriptPreviewMode: Bool = false
    @State private var uploadingShotId: String? = nil
    @State private var uploadError: String? = nil

    private let ratioOptions: [GlassOption<String>] = [
        GlassOption(id: "16:9", label: "16:9", subtitle: "横屏漫剧", icon: "rectangle"),
        GlassOption(id: "9:16", label: "9:16", subtitle: "竖屏短剧", icon: "rectangle.portrait"),
        GlassOption(id: "1:1", label: "1:1", subtitle: "方形", icon: "square")
    ]

    var body: some View {
        let p = state.palette
        VStack(spacing: 0) {
            if let proj = state.currentProject,
               let epIdx = state.currentEpisodeIndex,
               epIdx < proj.episodes.count {
                let ep = proj.episodes[epIdx]

                // Compact Frameless Toolbar
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        TextField(
                            "集数标题",
                            text: Binding(
                                get: { state.currentEpisode?.title ?? "" },
                                set: { val in
                                    state.mutateCurrentProject { p in
                                        if epIdx < p.episodes.count { p.episodes[epIdx].title = val }
                                    }
                                }
                            )
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: 15.5, weight: .semibold))
                        .foregroundStyle(p.ink)
                        .frame(minWidth: 110, maxWidth: 220)

                        GlassDropdown(
                            selection: Binding(
                                get: { state.currentProject?.aspectRatio ?? "16:9" },
                                set: { val in state.mutateCurrentProject { $0.aspectRatio = val } }
                            ),
                            options: ratioOptions,
                            palette: p,
                            compact: true,
                            maxWidth: 86,
                            popoverWidth: 165
                        )

                        Spacer(minLength: 4)

                        GlassIconButton(
                            systemImage: scriptExpanded ? "doc.text.fill" : "doc.text",
                            palette: p,
                            active: scriptExpanded,
                            size: 25,
                            iconSize: 11.5,
                            helpText: scriptExpanded ? "收起剧本" : "展开剧本"
                        ) {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                scriptExpanded.toggle()
                            }
                        }

                        GlassStepper(value: $shotCount, range: 2...20, palette: p, suffix: "镜")
                            .help("目标拆镜数量")

                        if state.breakingDown {
                            GlassPillButton(
                                title: "停止",
                                systemImage: "stop.fill",
                                palette: p,
                                destructive: true,
                                compact: true
                            ) {
                                state.cancelBreakdown()
                            }
                        } else {
                            GlassPillButton(
                                title: "拆镜",
                                systemImage: "wand.and.stars",
                                palette: p,
                                prominent: true,
                                compact: true,
                                disabled: ep.script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                                helpText: "AGY 智能拆解剧本"
                            ) {
                                state.runAutoStoryboardBreakdown(shotCount: shotCount)
                            }
                        }

                        GlassIconButton(
                            systemImage: "plus",
                            palette: p,
                            accent: p.ink,
                            size: 25,
                            iconSize: 12,
                            helpText: "新增分镜"
                        ) {
                            state.addShot()
                        }
                    }

                    if state.breakingDown {
                        HStack(spacing: 7) {
                            ProgressView().controlSize(.mini)
                            Text(state.breakdownStatus.isEmpty ? "正在拆镜…" : state.breakdownStatus)
                                .font(.system(size: 13))
                                .foregroundStyle(p.ink)
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(p.selected)
                        .clipShape(Capsule())
                    }

                    if let err = uploadError {
                        HStack(spacing: 8) {
                            Text(err)
                                .font(.system(size: 13))
                                .foregroundStyle(p.danger)
                                .lineLimit(1)
                            Spacer()
                            GlassPillButton(title: "设置", palette: p, compact: true) {
                                state.activeTab = .settings
                            }
                            GlassIconButton(systemImage: "xmark", palette: p, accent: p.danger, size: 20, iconSize: 9.5) {
                                uploadError = nil
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(p.dangerSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }

                    if scriptExpanded {
                        VStack(spacing: 0) {
                            HStack(alignment: .top, spacing: 0) {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text("本集剧情 / 剧本")
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .foregroundStyle(p.muted)
                                            .padding(.leading, 2)
                                        Spacer()
                                        if ep.script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                            Button {
                                                state.showAIScriptSheet = true
                                            } label: {
                                                HStack(spacing: 3) {
                                                    Image(systemName: "sparkles").font(.system(size: 10))
                                                    Text("AI 生成本集剧情").font(.system(size: 11.5, weight: .medium))
                                                }
                                                .foregroundStyle(p.ink)
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 2)
                                                .background(p.soft)
                                                .clipShape(Capsule())
                                            }
                                            .buttonStyle(.plain)
                                        } else {
                                            Button {
                                                scriptPreviewMode.toggle()
                                            } label: {
                                                Text(scriptPreviewMode ? "编辑剧本" : "阅读排版")
                                                    .font(.system(size: 11.5, weight: .medium))
                                                    .foregroundStyle(p.secondary)
                                                    .padding(.horizontal, 7)
                                                    .padding(.vertical, 2)
                                                    .background(p.soft)
                                                    .clipShape(Capsule())
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }

                                    if scriptPreviewMode && !ep.script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                        ScrollView {
                                            AnimaMarkdownView(content: ep.script, isUser: false, palette: p)
                                                .padding(10)
                                        }
                                        .frame(height: max(72, min(320, scriptAreaHeight)))
                                        .background(p.subtle)
                                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                    } else {
                                        ZStack(alignment: .topLeading) {
                                            if ep.script.isEmpty {
                                                Text("本集尚未生成剧情（你在「世界观」里生成的是全剧总大纲；点右上角「AI 生成本集剧情」即可基于世界观写出本集完整剧情与分镜）…")
                                                    .font(.system(size: 13))
                                                    .foregroundStyle(p.muted)
                                                    .padding(.horizontal, 12)
                                                    .padding(.vertical, 10)
                                                    .allowsHitTesting(false)
                                            }
                                            TextEditor(
                                                text: Binding(
                                                    get: { state.currentEpisode?.script ?? "" },
                                                    set: { val in
                                                        state.mutateCurrentProject { p in
                                                            if epIdx < p.episodes.count { p.episodes[epIdx].script = val }
                                                        }
                                                    }
                                                )
                                            )
                                            .font(.system(size: 14))
                                            .foregroundStyle(p.ink)
                                            .scrollContentBackground(.hidden)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 8)
                                        }
                                        .frame(height: max(72, min(320, scriptAreaHeight)))
                                        .background(p.subtle)
                                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                    }
                                }
                                .frame(minWidth: 160, maxWidth: .infinity)

                                VerticalSplitHandle(
                                    value: $styleBoxWidth,
                                    range: 150...420,
                                    defaultValue: 240,
                                    invertDelta: true,
                                    palette: p
                                )
                                .frame(height: max(72, min(320, scriptAreaHeight)) + 20)

                                VStack(alignment: .leading, spacing: 4) {
                                    Text("画风")
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(p.muted)
                                        .padding(.leading, 2)
                                    TextEditor(
                                        text: Binding(
                                            get: { state.currentProject?.visualStyle ?? "" },
                                            set: { val in state.mutateCurrentProject { $0.visualStyle = val } }
                                        )
                                    )
                                    .font(.system(size: 14))
                                    .foregroundStyle(p.body)
                                    .scrollContentBackground(.hidden)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 8)
                                    .frame(height: max(72, min(320, scriptAreaHeight)))
                                    .background(p.subtle)
                                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                }
                                .frame(width: max(150, min(420, styleBoxWidth)))
                            }

                            HorizontalSplitHandle(
                                value: $scriptAreaHeight,
                                range: 72...320,
                                defaultValue: 96,
                                invertDelta: false,
                                palette: p
                            )
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 4)

                // Storyboard Cards (Pure Elevation + Shadow, Zero Harsh Borders)
                if ep.shots.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 28))
                            .foregroundStyle(p.solid.opacity(0.8))
                        Text("开始创作第一集")
                            .font(.system(size: 15.5, weight: .semibold))
                            .foregroundStyle(p.ink)
                        HStack(spacing: 8) {
                            GlassPillButton(title: "AI 创建剧本与分镜", systemImage: "sparkles", palette: p, prominent: true) {
                                state.showAIScriptSheet = true
                            }
                            GlassPillButton(title: "手动新增分镜", systemImage: "plus", palette: p) {
                                state.addShot()
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 380), spacing: 14)],
                            spacing: 14
                        ) {
                            ForEach(ep.shots) { shot in
                                ShotCardView(
                                    state: state,
                                    shot: shot,
                                    assets: proj.assets,
                                    isSelected: state.selectedShot?.id == shot.id,
                                    isUploading: uploadingShotId == shot.id,
                                    onUploadKeyframe: { uploadKeyframe(for: shot.id) }
                                )
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 4)
                        .padding(.bottom, 16)
                    }
                }
            }
        }
        .animaCard(p)
    }

    private func uploadKeyframe(for shotId: String) {
        let urls = state.pickImageFiles(allowMultiple: false)
        guard let url = urls.first else { return }
        uploadingShotId = shotId
        uploadError = nil
        let ghCfg = state.config.github
        let projName = state.currentProject?.title ?? "project"
        Task {
            do {
                if let ws = state.currentProject?.workspacePath {
                    _ = ProjectStore.shared.copyAssetIntoWorkspace(sourceURL: url, workspacePath: ws, subfolder: "04_分镜首图")
                }
                let res = try await GitHubUploadService.shared.uploadLocalFile(url: url, scope: .work(projectName: projName), config: ghCfg)
                state.recordUpload(res)
                state.updateShot(shotId: shotId) { s in
                    s.keyframeUrl = res.url
                    if s.videoUrl.isEmpty { s.status = "keyframe" }
                    s.takes.insert(
                        ShotTake(id: "t-\(UUID().uuidString.prefix(6))", type: "image", url: res.url, model: "GitHub", taskId: "", createdAt: Date().timeIntervalSince1970),
                        at: 0
                    )
                }
                state.showToast("已上传至 GitHub")
            } catch {
                uploadError = error.localizedDescription
            }
            uploadingShotId = nil
        }
    }
}

private struct ShotCardView: View {
    @ObservedObject var state: AppState
    let shot: ShotItem
    let assets: [AssetItem]
    let isSelected: Bool
    let isUploading: Bool
    let onUploadKeyframe: () -> Void

    @State private var showUrlEditor: Bool = false

    var body: some View {
        let p = state.palette
        VStack(alignment: .leading, spacing: 10) {
            // Card Header
            HStack(spacing: 7) {
                Text(shot.code)
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(p.solid)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(p.selected)
                    .clipShape(Capsule())

                TextField(
                    "标题",
                    text: Binding(
                        get: { shot.title },
                        set: { val in state.updateShot(shotId: shot.id) { $0.title = val } }
                    )
                )
                .textFieldStyle(.plain)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(p.ink)

                Spacer()

                GlassIconButton(systemImage: "link", palette: p, active: showUrlEditor, size: 22, iconSize: 10.5, helpText: "编辑 URL") {
                    withAnimation(.easeInOut(duration: 0.14)) { showUrlEditor.toggle() }
                }

                GlassIconButton(
                    systemImage: shot.status == "approved" ? "checkmark.circle.fill" : "checkmark.circle",
                    palette: p,
                    active: shot.status == "approved",
                    accent: shot.status == "approved" ? p.positive : nil,
                    size: 22,
                    iconSize: 11.5,
                    helpText: shot.status == "approved" ? "已定稿" : "定稿"
                ) {
                    state.updateShot(shotId: shot.id) { s in
                        s.status = s.status == "approved" ? (s.videoUrl.isEmpty ? "draft" : "video") : "approved"
                    }
                }

                GlassIconButton(systemImage: "trash", palette: p, size: 22, iconSize: 10.5, helpText: "删除") {
                    state.deleteShot(shotId: shot.id)
                }
            }

            // Frameless Media Pair (No outer strokes, pure depth + floating glass controls)
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.black.opacity(p.isDark ? 0.34 : 0.06))

                    if !shot.keyframeUrl.isEmpty {
                        RemoteThumbView(urlString: shot.keyframeUrl, fallbackIcon: "photo", palette: p)
                    } else {
                        Button(action: onUploadKeyframe) {
                            Image(systemName: "photo.badge.plus")
                                .font(.system(size: 18, weight: .light))
                                .foregroundStyle(p.muted)
                        }
                        .buttonStyle(.plain)
                    }

                    VStack {
                        HStack(spacing: 4) {
                            Text("首图")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.85))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.ultraThinMaterial)
                                .clipShape(Capsule())
                            Spacer()
                            Button(action: onUploadKeyframe) {
                                Group {
                                    if isUploading {
                                        ProgressView().controlSize(.mini)
                                    } else {
                                        Image(systemName: "icloud.and.arrow.up")
                                            .font(.system(size: 12, weight: .semibold))
                                    }
                                }
                                .foregroundStyle(.white)
                                .frame(width: 22, height: 22)
                                .background(.ultraThinMaterial)
                                .clipShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .help("上传至 GitHub")

                            Button {
                                state.dispatchShotKeyframe(shot)
                            } label: {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(p.onSolid)
                                    .frame(width: 24, height: 24)
                                    .background(p.solid.opacity(0.92))
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .help("AI 生成首图")
                        }
                        .padding(6)
                        Spacer()
                    }
                }
                .frame(height: 114)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.black.opacity(p.isDark ? 0.38 : 0.08))

                    if let vUrl = resolvePlayableURL(shot.videoUrl) {
                        InlineVideoBox(url: vUrl)
                    } else {
                        Image(systemName: "play.rectangle")
                            .font(.system(size: 18, weight: .light))
                            .foregroundStyle(p.muted)
                    }

                    VStack {
                        HStack(spacing: 4) {
                            Text("视频")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.85))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.ultraThinMaterial)
                                .clipShape(Capsule())
                            Spacer()
                            Button("样片") {
                                state.dispatchShotVideo(shot, hd1080: false)
                            }
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(.ultraThinMaterial)
                            .clipShape(Capsule())
                            .buttonStyle(.plain)

                            Button("HD") {
                                state.dispatchShotVideo(shot, hd1080: true)
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(p.onSolid)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(p.solid.opacity(0.92))
                            .clipShape(Capsule())
                            .buttonStyle(.plain)
                        }
                        .padding(6)
                        Spacer()
                    }
                }
                .frame(height: 114)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if showUrlEditor {
                HStack(spacing: 6) {
                    TextField(
                        "首图 URL",
                        text: Binding(
                            get: { shot.keyframeUrl },
                            set: { val in state.updateShot(shotId: shot.id) { $0.keyframeUrl = val } }
                        )
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(p.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(p.subtle)
                    .clipShape(RoundedRectangle(cornerRadius: 7))

                    TextField(
                        "视频 URL",
                        text: Binding(
                            get: { shot.videoUrl },
                            set: { val in
                                state.updateShot(shotId: shot.id) {
                                    $0.videoUrl = val
                                    if !val.isEmpty { $0.status = "video" }
                                }
                            }
                        )
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(p.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(p.subtle)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                }
            }

            // Soft Meta Chips
            HStack(spacing: 6) {
                TextField(
                    "景别",
                    text: Binding(
                        get: { shot.shotType },
                        set: { val in state.updateShot(shotId: shot.id) { $0.shotType = val } }
                    )
                )
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(p.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(p.subtle)
                .clipShape(Capsule())

                TextField(
                    "运镜",
                    text: Binding(
                        get: { shot.cameraMove },
                        set: { val in state.updateShot(shotId: shot.id) { $0.cameraMove = val } }
                    )
                )
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(p.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(p.subtle)
                .clipShape(Capsule())

                HStack(spacing: 2) {
                    TextField(
                        "5",
                        value: Binding(
                            get: { shot.durationSec },
                            set: { val in state.updateShot(shotId: shot.id) { $0.durationSec = max(1, min(45, val)) } }
                        ),
                        format: .number
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .multilineTextAlignment(.trailing)
                    .frame(width: 22)
                    Text("s").font(.system(size: 12)).foregroundStyle(p.muted)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(p.subtle)
                .clipShape(Capsule())
            }

            // Asset Anchors
            if !assets.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(assets) { asset in
                            let bound = shot.assetIds.contains(asset.id)
                            Button {
                                state.updateShot(shotId: shot.id) { s in
                                    if let idx = s.assetIds.firstIndex(of: asset.id) {
                                        s.assetIds.remove(at: idx)
                                    } else {
                                        s.assetIds.append(asset.id)
                                    }
                                }
                            } label: {
                                Text(asset.name)
                                    .font(.system(size: 12, weight: bound ? .medium : .regular))
                                    .foregroundStyle(bound ? p.ink : p.muted)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(bound ? p.selected : p.subtle)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // Prompt & Dialogue (borderless tonal wells)
            TextEditor(
                text: Binding(
                    get: { shot.visualPrompt },
                    set: { val in state.updateShot(shotId: shot.id) { $0.visualPrompt = val } }
                )
            )
            .font(.system(size: 13.5))
            .foregroundStyle(p.body)
            .scrollContentBackground(.hidden)
            .padding(8)
            .frame(height: 62)
            .background(p.subtle)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

            HStack(spacing: 6) {
                TextField(
                    "台词 / 旁白",
                    text: Binding(
                        get: { shot.dialogue },
                        set: { val in state.updateShot(shotId: shot.id) { $0.dialogue = val } }
                    )
                )
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(p.body)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(p.subtle)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                TextField(
                    "音效",
                    text: Binding(
                        get: { shot.sfx },
                        set: { val in state.updateShot(shotId: shot.id) { $0.sfx = val } }
                    )
                )
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(p.muted)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(p.subtle)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(12)
        .animaInnerCard(p, selected: isSelected, cornerRadius: 13)
        .onTapGesture {
            state.selectedShotId = shot.id
        }
    }
}

func resolvePlayableURL(_ raw: String) -> URL? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    if trimmed.hasPrefix("/") {
        return URL(fileURLWithPath: trimmed)
    }
    return URL(string: trimmed)
}

struct InlineVideoBox: View {
    let url: URL
    @State private var player: AVPlayer? = nil

    var body: some View {
        Group {
            if let player {
                VideoPlayer(player: player)
            } else {
                Color.black
            }
        }
        .onAppear {
            player = AVPlayer(url: url)
        }
        .onChange(of: url) { _, newUrl in
            player = AVPlayer(url: newUrl)
        }
        .onDisappear {
            player?.pause()
        }
    }
}
