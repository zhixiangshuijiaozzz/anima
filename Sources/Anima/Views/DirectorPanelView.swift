import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct DirectorPanelView: View {
    @ObservedObject var state: AppState
    @AppStorage("anima.directorComposerHeight") private var composerHeight: Double = 74
    @State private var attachments: [AttachedImage] = []
    @State private var expandedThinkingIds: Set<String> = []
    @State private var reuploadingUrl: String? = nil
    @State private var dropTargeted: Bool = false

    private let quickPrompts: [(label: String, icon: String, prompt: String)] = [
        ("润色分镜", "wand.and.stars", "请结合当前选中分镜与全局画风，帮我优化成适合国内可灵 AI 直接生成的电影级运镜提示词（中英对照）。"),
        ("写三视图词", "person.crop.rectangle", "请根据当前项目角色，写出可直接用于生成正/侧/背三视图的角色锁定提示词。"),
        ("改写剧本", "doc.text", "请帮我优化当前集数剧本的短剧节奏、反转钩子与台词张力。")
    ]

    private let effortOptions: [GlassOption<String>] = [
        GlassOption(id: "low", label: "Low", subtitle: "快速"),
        GlassOption(id: "medium", label: "Med", subtitle: "均衡"),
        GlassOption(id: "high", label: "High", subtitle: "深度"),
        GlassOption(id: "xhigh", label: "XHigh", subtitle: "超深度")
    ]

    var body: some View {
        let p = state.palette
        let modelOptions: [GlassOption<String>] = state.models.isEmpty
            ? [GlassOption(id: state.selectedModel, label: state.selectedModelDisplayName)]
            : state.models.map { GlassOption(id: $0.id, label: $0.name, subtitle: $0.id) }

        VStack(spacing: 0) {
            // Top Strip (Borderless, soft spacing)
            HStack(spacing: 6) {
                GlassDropdown(
                    selection: $state.selectedModel,
                    options: modelOptions,
                    palette: p,
                    icon: "sparkles",
                    compact: true,
                    popoverWidth: 250
                )

                let hasMem = !(state.currentProject?.aiMemory.isEmpty ?? true)
                GlassIconButton(
                    systemImage: "brain",
                    palette: p,
                    active: hasMem,
                    accent: hasMem ? p.ink : p.muted,
                    size: 24,
                    iconSize: 11,
                    helpText: hasMem ? "AI 记忆与红线已生效（点击查看/编辑）" : "配置 AI 记忆与创作红线 (⌘M)"
                ) {
                    state.showAIMemorySheet = true
                }

                GlassIconButton(
                    systemImage: state.voice.isSpeaking
                        ? "speaker.wave.2.fill"
                        : (state.config.voiceSpeakReply ? "speaker.wave.2" : "speaker.slash"),
                    palette: p,
                    active: state.config.voiceSpeakReply || state.voice.isSpeaking,
                    accent: state.voice.isSpeaking ? p.positive : (state.config.voiceSpeakReply ? p.ink : p.muted),
                    size: 24,
                    iconSize: 11,
                    helpText: state.voice.isSpeaking
                        ? "正在朗读（点击停止）"
                        : (state.config.voiceSpeakReply ? "已开启 AI 语音播报回复（点击静音）" : "开启 AI 语音播报回复")
                ) {
                    if state.voice.isSpeaking {
                        state.voice.stopSpeaking()
                    } else {
                        state.toggleVoiceSpeakReply()
                    }
                }

                GlassIconButton(
                    systemImage: "arrow.counterclockwise",
                    palette: p,
                    size: 24,
                    iconSize: 11,
                    helpText: "新对话",
                    disabled: state.streamingDirector
                ) {
                    state.resetDirectorSession()
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 4)

            // Message Stream (use VStack instead of LazyVStack so dynamic Markdown/tables never miscalculate height or blank out)
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 10) {
                        if let messages = state.currentProject?.directorMessages {
                            ForEach(messages) { msg in
                                messageBubble(msg: msg, palette: p)
                                    .id(msg.id)
                            }
                        }
                        Color.clear.frame(height: 2).id("bottom-anchor")
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                }
                .onAppear {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                        proxy.scrollTo("bottom-anchor", anchor: .bottom)
                    }
                }
                .onChange(of: state.currentProject?.directorMessages.count) { _, _ in
                    withAnimation(.easeOut(duration: 0.18)) {
                        proxy.scrollTo("bottom-anchor", anchor: .bottom)
                    }
                }
                .onChange(of: state.currentProject?.directorMessages.last?.content.count) { _, _ in
                    proxy.scrollTo("bottom-anchor", anchor: .bottom)
                }
            }

            // Minimal Quick Chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(quickPrompts, id: \.label) { item in
                        GlassPillButton(
                            title: item.label,
                            systemImage: item.icon,
                            palette: p,
                            compact: true,
                            disabled: state.streamingDirector
                        ) {
                            state.sendDirectorMessage(rawPrompt: item.prompt, displayPrompt: item.label)
                        }
                    }
                    if let shot = state.selectedShot {
                        Text(shot.code)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(p.solid)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background(p.selected)
                            .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }

            // Drag handle to resize composer height
            HorizontalSplitHandle(
                value: $composerHeight,
                range: 56...280,
                defaultValue: 74,
                invertDelta: true,
                palette: p
            )
            .padding(.horizontal, 10)

            // Floating Glass Composer (Shadow-elevated, zero hard border)
            VStack(alignment: .leading, spacing: 5) {
                if !attachments.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(attachments) { att in
                                HStack(spacing: 5) {
                                    if !att.remoteUrl.isEmpty {
                                        RemoteThumbView(urlString: att.remoteUrl, fallbackIcon: "photo", palette: p)
                                            .frame(width: 22, height: 22)
                                            .clipShape(RoundedRectangle(cornerRadius: 5))
                                    } else {
                                        ProgressView().controlSize(.mini).frame(width: 22, height: 22)
                                    }
                                    Text(att.error ?? att.name)
                                        .font(.system(size: 12))
                                        .foregroundStyle(att.error != nil ? p.danger : p.ink)
                                        .lineLimit(1)
                                        .frame(maxWidth: 96, alignment: .leading)
                                    GlassIconButton(systemImage: "xmark", palette: p, size: 18, iconSize: 8.5) {
                                        attachments.removeAll { $0.id == att.id }
                                    }
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .background(p.soft)
                                .clipShape(Capsule())
                            }
                        }
                    }
                }

                VStack(spacing: 6) {
                    ZStack(alignment: .topLeading) {
                        if state.directorDraftText.isEmpty {
                            Text("输入指令（Enter 发送 · Shift+Enter 换行），或点击语音口述…")
                                .font(.system(size: 13.5))
                                .foregroundStyle(p.muted)
                                .padding(.top, 4)
                                .padding(.leading, 4)
                                .allowsHitTesting(false)
                        }
                        DirectorChatTextView(
                            text: $state.directorDraftText,
                            isDark: p.isDark,
                            onSubmit: { submitPrompt() }
                        )
                        .frame(height: max(56, min(280, composerHeight)))
                    }

                    HStack(spacing: 6) {
                        GlassIconButton(systemImage: "paperclip", palette: p, size: 26, iconSize: 12, helpText: "上传图片到 GitHub") {
                            let files = state.pickImageFiles(allowMultiple: true)
                            if !files.isEmpty { uploadLocalFiles(files) }
                        }

                        GlassIconButton(systemImage: "doc.on.clipboard", palette: p, size: 26, iconSize: 12, helpText: "粘贴截图到 GitHub") {
                            pasteClipboardImageToGitHub()
                        }

                        let micListening = state.voice.isListening && state.voice.activeTarget == .directorCommand
                        Button {
                            state.toggleVoiceDirectorControl()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: micListening ? "waveform" : "mic.fill")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(micListening ? p.danger : p.secondary)
                                Text(micListening ? "停麦" : "语音")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(micListening ? p.danger : p.secondary)
                            }
                            .padding(.horizontal, 9)
                            .frame(height: 26)
                            .background(micListening ? p.dangerSoft : p.soft)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .help(micListening ? "停止收音，文字保留在输入框等你点发送" : "开始 Apple 语音口述，实时填入输入框，手动点发送 (⌘⇧V)")

                        Spacer()

                        if state.streamingDirector {
                            Button {
                                state.cancelDirectorStream()
                            } label: {
                                Image(systemName: "stop.fill")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(p.danger)
                                    .frame(width: 28, height: 28)
                                    .background(p.dangerSoft)
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)
                        } else {
                            let canSend = (!state.directorDraftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                                           !attachments.filter { !$0.uploading && !$0.remoteUrl.isEmpty }.isEmpty) &&
                                          !attachments.contains(where: \.uploading)
                            Button {
                                submitPrompt()
                            } label: {
                                Image(systemName: "arrow.up")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(canSend ? p.onSolid : p.muted)
                                    .frame(width: 28, height: 28)
                                    .background(canSend ? p.solid : p.soft)
                                    .clipShape(Circle())
                                    .shadow(color: Color.black.opacity(canSend ? 0.28 : 0), radius: 6, y: 2)
                            }
                            .buttonStyle(.plain)
                            .keyboardShortcut(.return, modifiers: .command)
                            .disabled(!canSend)
                        }
                    }
                }
                .padding(9)
                .animaInnerCard(p, selected: dropTargeted, cornerRadius: 14)
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
            .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
                handleDrop(providers: providers)
            }
        }
        .animaCard(p)
        .onChange(of: state.pendingDirectorAttachment) { _, newAtt in
            if let newAtt {
                attachments.append(newAtt)
                state.pendingDirectorAttachment = nil
            }
        }
    }

    private func messageBubble(msg: DirectorMessage, palette p: AnimaPalette) -> some View {
        let isUser = msg.role == "user"
        let thinkingOpen = expandedThinkingIds.contains(msg.id) || msg.streaming

        return HStack {
            if isUser { Spacer(minLength: 28) }
            VStack(alignment: .leading, spacing: 7) {
                if !msg.attachments.isEmpty {
                    HStack(spacing: 5) {
                        ForEach(msg.attachments) { att in
                            RemoteThumbView(urlString: att.remoteUrl, fallbackIcon: "photo", palette: p)
                                .frame(width: 56, height: 40)
                                .clipShape(RoundedRectangle(cornerRadius: 7))
                        }
                    }
                }

                if !isUser && (!msg.thinking.isEmpty || !msg.statusText.isEmpty) {
                    VStack(alignment: .leading, spacing: 0) {
                        Button {
                            if expandedThinkingIds.contains(msg.id) {
                                expandedThinkingIds.remove(msg.id)
                            } else {
                                expandedThinkingIds.insert(msg.id)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                if msg.streaming {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Image(systemName: thinkingOpen ? "chevron.down" : "chevron.right")
                                        .font(.system(size: 10, weight: .semibold))
                                }
                                Text(msg.streaming ? (msg.statusText.isEmpty ? "思考中…" : msg.statusText) : "执行日志")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .lineLimit(1)
                                Spacer()
                            }
                            .foregroundStyle(p.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                        }
                        .buttonStyle(.plain)

                        if thinkingOpen && !msg.thinking.isEmpty {
                            ScrollView {
                                Text(msg.thinking)
                                    .font(.system(size: 12))
                                    .foregroundStyle(p.muted)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(8)
                            }
                            .frame(maxHeight: 130)
                        }
                    }
                    .background(p.subtle)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }

                if !msg.content.isEmpty {
                    AnimaMarkdownView(content: msg.content, isUser: isUser, palette: p)
                } else if msg.streaming {
                    Text("生成中…")
                        .font(.system(size: 13))
                        .foregroundStyle(p.muted)
                }

                if let err = msg.error {
                    Text(err)
                        .font(.system(size: 13))
                        .foregroundStyle(p.danger)
                        .padding(7)
                        .background(p.dangerSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }

                if !isUser && !msg.media.isEmpty {
                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(msg.media) { item in
                            VStack(alignment: .leading, spacing: 0) {
                                if item.type == "video", let vUrl = URL(string: item.url) {
                                    InlineVideoBox(url: vUrl)
                                        .frame(height: 144)
                                } else {
                                    RemoteThumbView(urlString: item.url, fallbackIcon: "photo", palette: p)
                                        .frame(height: 132)
                                        .frame(maxWidth: .infinity)
                                        .clipped()
                                }

                                HStack(spacing: 5) {
                                    if item.type == "image" {
                                        GlassPillButton(title: "设为首图", palette: p, prominent: true, compact: true) {
                                            state.applyMediaToSelectedShotKeyframe(item.url)
                                        }
                                        GlassPillButton(title: "存资产", palette: p, compact: true) {
                                            state.saveMediaAsAsset(item.url)
                                        }
                                        if !item.url.contains("raw.githubusercontent.com") {
                                            GlassIconButton(
                                                systemImage: "icloud.and.arrow.up",
                                                palette: p,
                                                size: 22,
                                                iconSize: 10.5,
                                                helpText: "转存 GitHub 图床",
                                                disabled: reuploadingUrl == item.url
                                            ) {
                                                reuploadToGitHub(item.url)
                                            }
                                        }
                                    } else {
                                        GlassPillButton(title: "回填视频", palette: p, prominent: true, compact: true) {
                                            state.applyMediaToSelectedShotVideo(item.url)
                                        }
                                    }
                                    Spacer()
                                }
                                .padding(6)
                            }
                            .background(p.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .shadow(color: Color.black.opacity(p.isDark ? 0.25 : 0.06), radius: 8, y: 3)
                        }
                    }
                    .padding(.top, 2)
                }
            }
            .padding(11)
            .background(isUser ? p.solid : p.elevated)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .shadow(
                color: Color.black.opacity(p.isDark ? 0.24 : 0.06),
                radius: 8,
                y: 2
            )
            if !isUser { Spacer(minLength: 4) }
        }
    }

    private func submitPrompt() {
        if state.voice.isListening && state.voice.activeTarget == .directorCommand {
            state.voice.stopListeningKeepText()
        }
        let trimmed = state.directorDraftText.trimmingCharacters(in: .whitespacesAndNewlines)
        let ready = attachments.filter { !$0.uploading && !$0.remoteUrl.isEmpty }
        guard (!trimmed.isEmpty || !ready.isEmpty), !state.streamingDirector else { return }

        state.directorDraftText = ""
        attachments = []

        if ready.isEmpty {
            // Support explicit short UI control commands as well as normal AI director chat
            state.handleSpokenDirectorInput(trimmed)
        } else {
            let suffix = GitHubUploadService.shared.formatAttachmentsMarkdown(ready)
            let full = "\(trimmed.isEmpty ? "请结合参考图协助处理。" : trimmed)\(suffix)"
            state.sendDirectorMessage(
                rawPrompt: full,
                displayPrompt: trimmed.isEmpty ? "（参考图）" : trimmed,
                attachments: ready
            )
        }
    }

    private func uploadLocalFiles(_ urls: [URL]) {
        let cfg = state.config.github
        for url in urls {
            let attId = "att-\(UUID().uuidString.prefix(6))"
            attachments.append(AttachedImage(id: attId, name: url.lastPathComponent, remoteUrl: "", localPath: url.path, uploading: true, error: nil))
            Task {
                do {
                    let res = try await GitHubUploadService.shared.uploadLocalFile(url: url, scope: .chat, config: cfg)
                    if let idx = attachments.firstIndex(where: { $0.id == attId }) {
                        attachments[idx].remoteUrl = res.url
                        attachments[idx].uploading = false
                    }
                } catch {
                    if let idx = attachments.firstIndex(where: { $0.id == attId }) {
                        attachments[idx].uploading = false
                        attachments[idx].error = error.localizedDescription
                    }
                }
            }
        }
    }

    private func pasteClipboardImageToGitHub() {
        let pb = NSPasteboard.general
        guard let img = NSImage(pasteboard: pb) else {
            state.showToast("剪贴板无图片")
            return
        }
        let attId = "clip-\(UUID().uuidString.prefix(6))"
        let name = "clipboard_\(Int(Date().timeIntervalSince1970)).png"
        attachments.append(AttachedImage(id: attId, name: name, remoteUrl: "", localPath: "", uploading: true, error: nil))
        let cfg = state.config.github
        Task {
            do {
                let res = try await GitHubUploadService.shared.uploadImage(img, suggestedName: name, scope: .chat, config: cfg)
                if let idx = attachments.firstIndex(where: { $0.id == attId }) {
                    attachments[idx].remoteUrl = res.url
                    attachments[idx].uploading = false
                }
                state.showToast("已上传至聊天图床 (\(cfg.repo))")
            } catch {
                if let idx = attachments.firstIndex(where: { $0.id == attId }) {
                    attachments[idx].uploading = false
                    attachments[idx].error = error.localizedDescription
                }
            }
        }
    }

    private func reuploadToGitHub(_ remoteUrl: String) {
        reuploadingUrl = remoteUrl
        let cfg = state.config.github
        let projName = state.currentProject?.title ?? "project"
        Task {
            do {
                let res = try await GitHubUploadService.shared.reuploadRemoteImage(remoteUrlString: remoteUrl, scope: .work(projectName: projName), config: cfg)
                state.recordUpload(res)
                state.applyMediaToSelectedShotKeyframe(res.url)
                state.showToast("已转存至作品仓库 (\(cfg.worksRepo))")
            } catch {
                state.showToast("转存失败：\(error.localizedDescription)")
            }
            reuploadingUrl = nil
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var matched = false
        for prov in providers where prov.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            matched = true
            prov.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                var fileUrl: URL? = nil
                if let data = item as? Data, let u = URL(dataRepresentation: data, relativeTo: nil) {
                    fileUrl = u
                } else if let u = item as? URL {
                    fileUrl = u
                }
                if let fileUrl {
                    Task { @MainActor in
                        self.uploadLocalFiles([fileUrl])
                    }
                }
            }
        }
        return matched
    }
}

/// Native macOS NSTextView composer supporting Enter to send (IME-safe via `hasMarkedText()`)
/// and Shift+Enter / Option+Enter for newline.
private struct DirectorChatTextView: NSViewRepresentable {
    @Binding var text: String
    let isDark: Bool
    let onSubmit: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder

        let tv = EnterSubmitTextView()
        tv.delegate = context.coordinator
        tv.onEnterSubmit = { [weak coord = context.coordinator] in
            coord?.parent.onSubmit()
        }
        tv.isRichText = false
        tv.importsGraphics = false
        tv.allowsUndo = true
        tv.drawsBackground = false
        tv.isHorizontallyResizable = false
        tv.isVerticallyResizable = true
        tv.autoresizingMask = [.width]
        tv.textContainerInset = NSSize(width: 0, height: 4)
        tv.textContainer?.widthTracksTextView = true
        tv.font = NSFont.systemFont(ofSize: 14)
        applyColors(to: tv)
        tv.string = text

        scroll.documentView = tv
        return scroll
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let tv = nsView.documentView as? EnterSubmitTextView else { return }
        tv.onEnterSubmit = { [weak coord = context.coordinator] in
            coord?.parent.onSubmit()
        }
        applyColors(to: tv)
        if tv.string != text && !tv.hasMarkedText() {
            tv.string = text
            tv.scrollToEndOfDocument(nil)
        }
    }

    private func applyColors(to tv: NSTextView) {
        let color = isDark
            ? NSColor.white.withAlphaComponent(0.94)
            : NSColor(calibratedRed: 0.08, green: 0.085, blue: 0.10, alpha: 1.0)
        tv.textColor = color
        tv.insertionPointColor = color
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: DirectorChatTextView
        init(_ parent: DirectorChatTextView) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            if parent.text != tv.string {
                parent.text = tv.string
            }
        }
    }

    final class EnterSubmitTextView: NSTextView {
        var onEnterSubmit: (() -> Void)?

        override func keyDown(with event: NSEvent) {
            // Return (36) or Numpad Enter (76)
            let isReturn = (event.keyCode == 36 || event.keyCode == 76)
            if isReturn && !hasMarkedText() {
                let mods = event.modifierFlags.intersection([.shift, .option, .control, .command])
                if mods.isEmpty || mods == .command {
                    onEnterSubmit?()
                    return
                }
                // Shift+Enter or Option+Enter inserts a newline
                insertNewline(nil)
                return
            }
            super.keyDown(with: event)
        }
    }
}
