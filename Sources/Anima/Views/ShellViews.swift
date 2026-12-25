import AppKit
import SwiftUI

// MARK: - Integrated Monochrome Titlebar (Zero Dead Space)

struct TopBarView: View {
    @ObservedObject var state: AppState
    @State private var folderMenuOpen: Bool = false
    @State private var folderHovered: Bool = false

    private let navTabs: [GlassOption<ActivityTab>] = [
        GlassOption(id: .bible, label: "世界观", icon: "book.pages"),
        GlassOption(id: .storyboard, label: "分镜", icon: "film.stack"),
        GlassOption(id: .assets, label: "资产", icon: "photo.on.rectangle.angled"),
        GlassOption(id: .canvas, label: "画布", icon: "point.3.connected.trianglepath.dotted"),
        GlassOption(id: .timeline, label: "合成", icon: "timeline.selection")
    ]

    var body: some View {
        let p = state.palette
        ZStack {
            // Blank titlebar drag & native macOS double-click Fill/Zoom area (stays behind buttons)
            WindowTitlebarDragArea()
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if state.currentProject != nil {
                GlassSegmentedPicker(
                    selection: Binding(
                        get: { state.activeTab == .settings ? .storyboard : state.activeTab },
                        set: { state.activeTab = $0 }
                    ),
                    options: navTabs,
                    palette: p,
                    showIcons: true
                )
            }

            HStack(spacing: 8) {
                Spacer().frame(width: 74)

                // Monochrome Geometric Brand + Workspace Folder Switcher
                Button {
                    folderMenuOpen.toggle()
                } label: {
                    HStack(spacing: 7) {
                        AnimaLogoMark(size: 19, isDark: p.isDark)

                        Text(state.currentProject?.title ?? "Anima")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(p.ink)
                            .lineLimit(1)

                        Image(systemName: "chevron.down")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(p.muted)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(folderHovered || folderMenuOpen ? p.hover : p.soft)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .onHover { folderHovered = $0 }
                .popover(isPresented: $folderMenuOpen, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("工作区")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(p.muted)
                            Spacer()
                            GlassPillButton(title: "打开文件夹", systemImage: "folder.badge.plus", palette: p, prominent: true, compact: true) {
                                folderMenuOpen = false
                                state.chooseWorkspaceFolder()
                            }
                        }
                        .padding(.horizontal, 6)

                        if state.currentProject != nil {
                            HStack(spacing: 6) {
                                GlassPillButton(title: "Finder", systemImage: "folder", palette: p, compact: true) {
                                    folderMenuOpen = false
                                    state.revealWorkspaceInFinder()
                                }
                                GlassPillButton(title: "同步", systemImage: "arrow.clockwise", palette: p, compact: true) {
                                    folderMenuOpen = false
                                    state.reloadCurrentWorkspaceFromDisk()
                                }
                                Spacer()
                                GlassIconButton(systemImage: "eject", palette: p, size: 24, iconSize: 11, helpText: "返回首页") {
                                    folderMenuOpen = false
                                    state.closeWorkspace()
                                }
                            }
                            .padding(.horizontal, 6)
                        }

                        if !state.config.recentWorkspaces.isEmpty {
                            Text("最近")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(p.muted)
                                .padding(.horizontal, 6)
                                .padding(.top, 2)

                            ForEach(state.config.recentWorkspaces) { ws in
                                let active = ws.path == state.currentProject?.workspacePath
                                Button {
                                    folderMenuOpen = false
                                    state.openWorkspace(at: URL(fileURLWithPath: ws.path, isDirectory: true))
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: active ? "folder.fill" : "folder")
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(active ? p.ink : p.muted)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(ws.title)
                                                .font(.system(size: 13.5, weight: active ? .semibold : .regular))
                                                .foregroundStyle(p.ink)
                                                .lineLimit(1)
                                            Text(ws.path)
                                                .font(.system(size: 11.5))
                                                .foregroundStyle(p.muted)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        }
                                        Spacer()
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 6)
                                    .background(active ? p.selected : Color.clear)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(10)
                    .frame(width: 300)
                    .background(p.isDark ? Color(red: 0.09, green: 0.095, blue: 0.11) : Color.white)
                }

                Spacer()

                // Right Restrained Monochrome Icon Cluster
                HStack(spacing: 4) {
                    if state.currentProject != nil {
                        let micActive = state.voice.isListening && state.voice.activeTarget == .directorCommand
                        Button {
                            state.toggleVoiceDirectorControl()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: micActive ? "waveform" : "mic")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(micActive ? p.danger : p.ink)
                                if micActive {
                                    Text("聆听中")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(p.danger)
                                }
                            }
                            .padding(.horizontal, micActive ? 9 : 7)
                            .frame(height: 28)
                            .background(micActive ? p.dangerSoft : p.soft)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .help(micActive ? "停止收音，文字保留在输入框等你点发送 (⌘⇧V)" : "开启 Apple 语音口述，实时填入输入框，手动点发送 (⌘⇧V)")

                        let hasMemory = !(state.currentProject?.aiMemory.isEmpty ?? true)
                        GlassIconButton(
                            systemImage: "brain",
                            palette: p,
                            active: hasMemory,
                            accent: hasMemory ? p.ink : p.secondary,
                            size: 28,
                            iconSize: 13,
                            helpText: "AI 记忆与创作红线 (⌘M)"
                        ) {
                            state.showAIMemorySheet = true
                        }

                        GlassIconButton(
                            systemImage: "wand.and.stars",
                            palette: p,
                            accent: p.ink,
                            size: 28,
                            iconSize: 13,
                            helpText: "AI 创建剧本与分镜 (⌘N)"
                        ) {
                            state.showAIScriptSheet = true
                        }
                    }

                    Button {
                        state.activeTab = .settings
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(state.env.agyInstalled ? p.positive : p.muted)
                                .frame(width: 6, height: 6)
                            Text(state.config.klingApi.mode == .directApi ? "API" : (state.env.klingEnabled ? "Kling" : "AGY"))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(p.secondary)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(p.soft)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("接入引擎与环境")

                    GlassIconButton(
                        systemImage: state.config.github.isConfigured ? "icloud.fill" : "icloud",
                        palette: p,
                        accent: state.config.github.isConfigured ? p.ink : p.muted,
                        size: 28,
                        iconSize: 13,
                        helpText: state.config.github.isConfigured ? "GitHub 图床：\(state.config.github.repo)" : "配置 GitHub 图床"
                    ) {
                        state.activeTab = .settings
                    }

                    GlassIconButton(
                        systemImage: state.config.isDarkMode ? "sun.max" : "moon",
                        palette: p,
                        size: 28,
                        iconSize: 13,
                        helpText: state.config.isDarkMode ? "浅色外观" : "深色外观"
                    ) {
                        state.toggleTheme()
                    }

                    GlassIconButton(
                        systemImage: "gearshape",
                        palette: p,
                        active: state.activeTab == .settings,
                        size: 28,
                        iconSize: 13,
                        helpText: "设置"
                    ) {
                        state.activeTab = state.activeTab == .settings ? .storyboard : .settings
                    }

                    if state.currentProject != nil {
                        GlassIconButton(
                            systemImage: "sidebar.right",
                            palette: p,
                            active: state.directorOpen,
                            size: 28,
                            iconSize: 13.5,
                            helpText: "导演台"
                        ) {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                state.directorOpen.toggle()
                            }
                        }
                    }
                }
            }
        }
        .padding(.trailing, 12)
        .frame(height: 44)
    }
}

// MARK: - Minimalist Pro Welcome Screen (Linear / Cursor / Apple Pro Aesthetic)

struct WorkspaceWelcomeView: View {
    @ObservedObject var state: AppState

    var body: some View {
        let p = state.palette
        VStack(spacing: 0) {
            Spacer()

            VStack(spacing: 26) {
                // Brand Mark + Wordmark
                VStack(spacing: 12) {
                    AnimaLogoMark(size: 56, isDark: p.isDark)

                    VStack(spacing: 6) {
                        Text("Anima")
                            .font(.system(size: 30, weight: .semibold))
                            .tracking(-0.5)
                            .foregroundStyle(p.ink)

                        Text("漫剧创作工作台")
                            .font(.system(size: 14.5))
                            .foregroundStyle(p.secondary)
                    }
                }

                // Primary Clean Action Row
                HStack(spacing: 10) {
                    Button {
                        state.chooseWorkspaceFolder()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "folder.badge.plus")
                                .font(.system(size: 14, weight: .medium))
                            Text("打开工作文件夹")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .foregroundStyle(p.onSolid)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(p.solid)
                        .clipShape(Capsule())
                        .shadow(color: Color.black.opacity(p.isDark ? 0.35 : 0.12), radius: 12, y: 4)
                    }
                    .buttonStyle(.plain)

                    Button {
                        state.activeTab = .settings
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 13.5))
                            Text("配置")
                                .font(.system(size: 14, weight: .medium))
                        }
                        .foregroundStyle(p.body)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(p.soft)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                // Recent Workspaces (Clean Single-Column List, Zero Cluttered Grid)
                if !state.config.recentWorkspaces.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("最近打开")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(p.muted)
                            .padding(.leading, 6)

                        VStack(spacing: 2) {
                            ForEach(state.config.recentWorkspaces.prefix(5)) { ws in
                                RecentWorkspaceRow(workspace: ws, palette: p) {
                                    state.openWorkspace(at: URL(fileURLWithPath: ws.path, isDirectory: true))
                                }
                            }
                        }
                        .padding(6)
                        .animaInnerCard(p, cornerRadius: 14)
                    }
                    .frame(width: 440)
                } else {
                    Text("选定目录后将自动建立剧本、三视图、分镜与导出结构")
                        .font(.system(size: 13))
                        .foregroundStyle(p.muted)
                }
            }

            Spacer()
            Spacer().frame(height: 36)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct RecentWorkspaceRow: View {
    let workspace: WorkspaceRecord
    let palette: AnimaPalette
    let action: () -> Void

    @State private var hovered: Bool = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "folder")
                    .font(.system(size: 14))
                    .foregroundStyle(hovered ? palette.ink : palette.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(workspace.title)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                    Text(workspace.path)
                        .font(.system(size: 12))
                        .foregroundStyle(palette.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(hovered ? palette.secondary : palette.muted.opacity(0.6))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(hovered ? palette.hover : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

// MARK: - AI Script & Project Creation Sheet

struct AIScriptCreatorSheet: View {
    @ObservedObject var state: AppState
    @State private var idea: String = ""
    @State private var genreStyle: String = ""
    @State private var ratio: String = "16:9"
    @State private var shotCount: Int = 6
    @State private var asNewEpisode: Bool = false

    var body: some View {
        let p = state.palette
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("AI 创建剧本与分镜")
                    .font(.system(size: 16.5, weight: .semibold))
                    .foregroundStyle(p.ink)
                Spacer()
                GlassIconButton(systemImage: "xmark", palette: p, size: 26, iconSize: 12) {
                    if !state.creatingScript { state.showAIScriptSheet = false }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("创意或原文")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(p.secondary)
                    Spacer()
                    VoiceDictationChip(voice: state.voice, target: .scriptIdea, palette: p, text: $idea)
                }
                ZStack(alignment: .topLeading) {
                    if idea.isEmpty {
                        Text("输入故事想法、题材或小说段落…")
                            .font(.system(size: 14))
                            .foregroundStyle(p.muted)
                            .padding(11)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $idea)
                        .font(.system(size: 14))
                        .foregroundStyle(p.ink)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(height: 115)
                }
                .background(p.subtle)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("画风倾向")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(p.secondary)
                TextField("可选，留空由 AI 自动匹配", text: $genreStyle)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .padding(10)
                    .background(p.subtle)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("画幅").font(.system(size: 13)).foregroundStyle(p.secondary)
                    GlassSegmentedPicker(
                        selection: $ratio,
                        options: [
                            GlassOption(id: "16:9", label: "16:9"),
                            GlassOption(id: "9:16", label: "9:16"),
                            GlassOption(id: "1:1", label: "1:1")
                        ],
                        palette: p
                    )
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("镜头数").font(.system(size: 13)).foregroundStyle(p.secondary)
                    GlassStepper(value: $shotCount, range: 3...20, palette: p, suffix: "镜")
                }

                Spacer()

                if let ep = state.currentEpisode, !ep.script.isEmpty {
                    Toggle("存为新集", isOn: $asNewEpisode)
                        .toggleStyle(.switch)
                        .font(.system(size: 13))
                        .foregroundStyle(p.secondary)
                }
            }

            if state.creatingScript {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(state.createScriptStatus.isEmpty ? "正在生成剧本、角色三视图设定与分镜…" : state.createScriptStatus)
                        .font(.system(size: 13))
                        .foregroundStyle(p.ink)
                    Spacer()
                }
                .padding(10)
                .background(p.selected)
                .clipShape(RoundedRectangle(cornerRadius: 9))
            }

            if let err = state.createScriptError {
                Text(err)
                    .font(.system(size: 12.5))
                    .foregroundStyle(p.danger)
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(p.dangerSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
            }

            HStack {
                Spacer()
                if state.creatingScript {
                    GlassPillButton(title: "停止", systemImage: "stop.fill", palette: p, destructive: true) {
                        state.cancelScriptCreation()
                    }
                } else {
                    GlassPillButton(title: "取消", palette: p) {
                        state.showAIScriptSheet = false
                    }
                    GlassPillButton(
                        title: "开始生成",
                        systemImage: "sparkles",
                        palette: p,
                        prominent: true,
                        disabled: idea.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ) {
                        state.createScriptWithAI(
                            idea: idea,
                            genreStyle: genreStyle,
                            aspectRatio: ratio,
                            shotCount: shotCount,
                            asNewEpisode: asNewEpisode
                        )
                    }
                }
            }
        }
        .padding(22)
        .frame(width: 520)
        .background(p.isDark ? Color(red: 0.085, green: 0.09, blue: 0.105) : Color.white)
        .onAppear {
            if let r = state.currentProject?.aspectRatio { ratio = r }
            if let s = state.currentProject?.visualStyle, !s.isEmpty { genreStyle = s }
        }
    }
}

// MARK: - Unified Compact Sidebar

struct EpisodeSidebarView: View {
    @ObservedObject var state: AppState

    var body: some View {
        let p = state.palette
        ScrollView(showsIndicators: false) {
            if let proj = state.currentProject, let curEp = state.currentEpisode {
                VStack(alignment: .leading, spacing: 16) {
                    // Episodes
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("剧集")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(p.muted)
                            Spacer()
                            GlassIconButton(systemImage: "folder", palette: p, size: 22, iconSize: 11, helpText: "在 Finder 打开工作文件夹") {
                                state.revealWorkspaceInFinder()
                            }
                            GlassIconButton(systemImage: "plus", palette: p, size: 22, iconSize: 11.5, helpText: "新集") {
                                state.addEpisode()
                            }
                        }
                        .padding(.horizontal, 4)

                        VStack(spacing: 3) {
                            ForEach(proj.episodes) { ep in
                                let active = ep.id == curEp.id
                                let vids = ep.shots.filter { !$0.videoUrl.isEmpty }.count
                                Button {
                                    state.activeEpisodeId = ep.id
                                    state.selectedShotId = ep.shots.first?.id
                                } label: {
                                    HStack(spacing: 6) {
                                        Text(ep.title)
                                            .font(.system(size: 13.5, weight: active ? .semibold : .regular))
                                            .foregroundStyle(active ? p.ink : p.body)
                                            .lineLimit(1)
                                        Spacer()
                                        Text("\(vids)/\(ep.shots.count)")
                                            .font(.system(size: 12))
                                            .foregroundStyle(p.muted)
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 6)
                                    .background(active ? p.selected : Color.clear)
                                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        HStack(spacing: 0) {
                            miniStat(value: curEp.shots.count, icon: "square.grid.2x2", palette: p, help: "总分镜")
                            miniStat(value: curEp.shots.filter { !$0.keyframeUrl.isEmpty }.count, icon: "photo", palette: p, help: "首图")
                            miniStat(value: curEp.shots.filter { !$0.videoUrl.isEmpty }.count, icon: "film", palette: p, help: "视频")
                        }
                        .padding(.vertical, 7)
                        .background(p.subtle)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }

                    // Shots
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("分镜")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(p.muted)
                            Spacer()
                            Text("\(curEp.shots.count)")
                                .font(.system(size: 12))
                                .foregroundStyle(p.muted)
                        }
                        .padding(.horizontal, 4)

                        if curEp.shots.isEmpty {
                            Button {
                                state.showAIScriptSheet = true
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "wand.and.stars")
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(p.ink)
                                    Text("AI 创建剧本")
                                        .font(.system(size: 13))
                                        .foregroundStyle(p.secondary)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(p.subtle)
                                .clipShape(RoundedRectangle(cornerRadius: 9))
                            }
                            .buttonStyle(.plain)
                        } else {
                            VStack(spacing: 2) {
                                ForEach(curEp.shots) { shot in
                                    let isSel = state.selectedShot?.id == shot.id
                                    Button {
                                        state.selectedShotId = shot.id
                                        if state.activeTab == .assets { state.activeTab = .storyboard }
                                    } label: {
                                        HStack(spacing: 7) {
                                            Text(shot.code)
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundStyle(isSel ? p.ink : p.muted)
                                                .frame(width: 32, alignment: .leading)
                                            Text(shot.title)
                                                .font(.system(size: 13.5, weight: isSel ? .medium : .regular))
                                                .foregroundStyle(isSel ? p.ink : p.body)
                                                .lineLimit(1)
                                            Spacer()
                                            if !shot.videoUrl.isEmpty {
                                                Circle().fill(p.positive).frame(width: 5, height: 5)
                                            } else if !shot.keyframeUrl.isEmpty {
                                                Circle().fill(p.secondary).frame(width: 5, height: 5)
                                            }
                                            if shot.status == "approved" {
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 10.5, weight: .bold))
                                                    .foregroundStyle(p.positive)
                                            }
                                        }
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 6)
                                        .background(isSel ? p.selected : Color.clear)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    // Anchors
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("三视图与场景")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(p.muted)
                            Spacer()
                            GlassIconButton(systemImage: "slider.horizontal.3", palette: p, size: 22, iconSize: 11, helpText: "管理资产与图床") {
                                state.activeTab = .assets
                            }
                        }
                        .padding(.horizontal, 4)

                        if proj.assets.isEmpty {
                            Button {
                                state.activeTab = .assets
                            } label: {
                                Text("+ 上传三视图或场景")
                                    .font(.system(size: 13))
                                    .foregroundStyle(p.muted)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(p.subtle)
                                    .clipShape(RoundedRectangle(cornerRadius: 9))
                            }
                            .buttonStyle(.plain)
                        } else {
                            VStack(spacing: 5) {
                                ForEach(proj.assets) { asset in
                                    HStack(spacing: 8) {
                                        RemoteThumbView(urlString: asset.displayImageUrl, fallbackIcon: asset.kind.systemImage, palette: p)
                                            .frame(width: 30, height: 30)
                                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(asset.name)
                                                .font(.system(size: 13, weight: .medium))
                                                .foregroundStyle(p.ink)
                                                .lineLimit(1)
                                            Text(asset.kind.label)
                                                .font(.system(size: 11.5))
                                                .foregroundStyle(p.muted)
                                        }

                                        Spacer(minLength: 2)

                                        if state.selectedShot != nil {
                                            GlassIconButton(systemImage: "link", palette: p, size: 22, iconSize: 11, helpText: "绑定到当前分镜") {
                                                state.bindAssetToSelectedShot(asset)
                                            }
                                        }
                                        GlassIconButton(systemImage: "sparkles", palette: p, accent: p.ink, size: 22, iconSize: 11, helpText: "AI 生成三视图") {
                                            state.dispatchAssetPortrait(asset)
                                        }
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 6)
                                    .background(p.subtle)
                                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                }
                            }
                        }
                    }
                }
                .padding(11)
            }
        }
        .animaCard(p)
    }

    private func miniStat(value: Int, icon: String, palette: AnimaPalette, help: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(palette.secondary)
            Text("\(value)")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.ink)
        }
        .frame(maxWidth: .infinity)
        .help(help)
    }
}

// MARK: - Quiet Monochrome StatusBar

struct StatusBarView: View {
    @ObservedObject var state: AppState

    var body: some View {
        let p = state.palette
        HStack(spacing: 14) {
            HStack(spacing: 5) {
                Circle()
                    .fill(state.env.agyInstalled ? p.positive : p.muted)
                    .frame(width: 5.5, height: 5.5)
                Text(state.env.klingEnabled ? "AGY · Kling" : "AGY")
                    .font(.system(size: 12))
            }
            .foregroundStyle(p.muted)

            if let path = state.currentProject?.workspacePath, !path.isEmpty {
                Button {
                    state.revealWorkspaceInFinder()
                } label: {
                    Text(path)
                        .font(.system(size: 12))
                        .foregroundStyle(p.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 340, alignment: .leading)
                }
                .buttonStyle(.plain)
                .help("在 Finder 打开工作文件夹")
            }

            Spacer()

            if let toast = state.toastMessage {
                Text(toast)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(p.ink)
            } else if state.streamingDirector || state.breakingDown || state.creatingScript || state.generatingBible {
                HStack(spacing: 5) {
                    ProgressView().controlSize(.mini)
                    Text("运行中")
                        .font(.system(size: 12))
                        .foregroundStyle(p.secondary)
                }
            }

            Button { state.activeTab = .settings } label: {
                HStack(spacing: 4) {
                    Image(systemName: "icloud")
                        .font(.system(size: 11.5))
                    Text(state.config.github.isConfigured ? state.config.github.repo : "未配图床")
                        .font(.system(size: 12))
                }
                .foregroundStyle(p.muted)
            }
            .buttonStyle(.plain)

            Button {
                Task { await state.refreshEnvironment() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11))
                    .foregroundStyle(p.muted)
            }
            .buttonStyle(.plain)
            .help("刷新环境")
        }
        .padding(.horizontal, 14)
        .frame(height: 26)
    }
}

// MARK: - Shared Remote Image Thumb Helper

struct RemoteThumbView: View {
    let urlString: String
    let fallbackIcon: String
    let palette: AnimaPalette

    var body: some View {
        if let url = URL(string: urlString), !urlString.isEmpty {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                case .failure:
                    placeholder
                case .empty:
                    ZStack {
                        palette.subtle
                        ProgressView().controlSize(.mini)
                    }
                @unknown default:
                    placeholder
                }
            }
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        ZStack {
            palette.subtle
            Image(systemName: fallbackIcon)
                .font(.system(size: 14))
                .foregroundStyle(palette.muted)
        }
    }
}
