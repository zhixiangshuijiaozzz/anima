import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct AssetVaultView: View {
    @ObservedObject var state: AppState
    @State private var filterTab: String = "all" // all | character | scene | prop | github
    @State private var selectedAssetId: String? = nil
    @State private var selectedAngleKey: String = ""
    @State private var stageMode: String = "single" // single | sheet (multi-angle comparison)
    @State private var lightboxUrl: String? = nil

    @State private var uploadingBatch: Bool = false
    @State private var uploadingSlotKey: String? = nil
    @State private var generatingSlotKey: String? = nil
    @State private var deletingUploadId: String? = nil
    @State private var errorMsg: String? = nil
    @State private var dropTargeted: Bool = false

    var body: some View {
        let p = state.palette
        VStack(spacing: 0) {
            if let proj = state.currentProject {
                // Top Bar
                HStack(spacing: 8) {
                    GlassSegmentedPicker(
                        selection: $filterTab,
                        options: [
                            GlassOption(id: "all", label: "全部 \(proj.assets.count)"),
                            GlassOption(id: "character", label: "角色"),
                            GlassOption(id: "scene", label: "场景"),
                            GlassOption(id: "prop", label: "道具"),
                            GlassOption(id: "github", label: "图床 \(proj.uploads.count)")
                        ],
                        palette: p
                    )

                    Spacer()

                    if filterTab != "github" {
                        GlassSegmentedPicker(
                            selection: $stageMode,
                            options: [
                                GlassOption(id: "single", label: "单图精看", icon: "photo"),
                                GlassOption(id: "sheet", label: "多方位对比", icon: "square.grid.3x2")
                            ],
                            palette: p,
                            showIcons: true
                        )
                    }

                    GlassPillButton(
                        title: "传图床",
                        systemImage: "icloud.and.arrow.up",
                        palette: p,
                        compact: true,
                        loading: uploadingBatch,
                        helpText: "批量上传本地图到作品 GitHub 仓库"
                    ) {
                        let files = state.pickImageFiles(allowMultiple: true)
                        if !files.isEmpty { uploadFiles(files) }
                    }

                    Menu {
                        Button("新增角色（6 方位立体设定）") { addBlankAsset(.character) }
                        Button("新增室内/室外场景（6 方位环境图）") { addBlankAsset(.scene) }
                        Button("新增关键道具（3 方位设定）") { addBlankAsset(.prop) }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(p.ink)
                            .frame(width: 26, height: 26)
                            .background(p.soft)
                            .clipShape(Circle())
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("新增角色 / 场景 / 道具")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                Divider().overlay(p.edge)

                if let err = errorMsg {
                    HStack {
                        Text(err).font(.system(size: 13)).foregroundStyle(p.danger)
                        Spacer()
                        GlassIconButton(systemImage: "xmark", palette: p, accent: p.danger, size: 20, iconSize: 9.5) {
                            errorMsg = nil
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(p.dangerSoft)
                }

                if filterTab == "github" {
                    ScrollView {
                        githubGallerySection(proj: proj, palette: p)
                    }
                } else {
                    let filtered = proj.assets.filter { filterTab == "all" || $0.kind.rawValue == filterTab }
                    let activeAsset = filtered.first(where: { $0.id == selectedAssetId }) ?? filtered.first

                    if filtered.isEmpty {
                        emptyAssetsPlaceholder(palette: p)
                    } else {
                        HStack(spacing: 0) {
                            // Left Master List (Clean compact catalog with progress count)
                            ScrollView(showsIndicators: false) {
                                VStack(spacing: 4) {
                                    ForEach(filtered) { asset in
                                        let isSel = asset.id == activeAsset?.id
                                        let total = asset.resolvedViews.count
                                        let ready = asset.readyAngleCount
                                        Button {
                                            selectedAssetId = asset.id
                                            selectedAngleKey = asset.resolvedViews.first?.angleKey ?? ""
                                        } label: {
                                            HStack(spacing: 9) {
                                                RemoteThumbView(urlString: asset.displayImageUrl, fallbackIcon: asset.kind.systemImage, palette: p)
                                                    .frame(width: 38, height: 38)
                                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(asset.name)
                                                        .font(.system(size: 13.5, weight: isSel ? .semibold : .medium))
                                                        .foregroundStyle(isSel ? p.ink : p.body)
                                                        .lineLimit(1)
                                                    HStack(spacing: 5) {
                                                        Text(asset.kind.label)
                                                            .font(.system(size: 11.5))
                                                            .foregroundStyle(p.muted)
                                                        Text("·")
                                                            .foregroundStyle(p.muted)
                                                        Text("\(ready)/\(total) 方位")
                                                            .font(.system(size: 11.5, weight: ready > 0 ? .medium : .regular))
                                                            .foregroundStyle(ready == total ? p.positive : (ready > 0 ? p.secondary : p.muted))
                                                    }
                                                }
                                                Spacer(minLength: 0)
                                            }
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 7)
                                            .background(isSel ? p.selected : Color.clear)
                                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(8)
                            }
                            .frame(width: 204)

                            Divider().overlay(p.edge)

                            // Right Multi-Angle Studio Sheet
                            if let asset = activeAsset {
                                assetStudioSheet(asset: asset, proj: proj, palette: p)
                            }
                        }
                    }
                }
            }
        }
        .animaCard(p)
        .sheet(item: Binding(
            get: { lightboxUrl.map { LightboxURL(url: $0) } },
            set: { lightboxUrl = $0?.url }
        )) { item in
            lightboxModal(url: item.url, palette: p)
        }
    }

    // MARK: - Multi-Angle Studio Detail Sheet

    private func assetStudioSheet(asset: AssetItem, proj: DramaProject, palette p: AnimaPalette) -> some View {
        let slots = asset.resolvedViews
        let currentSlot = slots.first(where: { $0.angleKey == selectedAngleKey }) ?? slots.first!
        let activePrompt = resolvedAnglePrompt(asset: asset, slot: currentSlot, visualStyle: proj.visualStyle)

        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                // 1. Asset Header + Identity Fields
                HStack(alignment: .center, spacing: 8) {
                    Text(asset.kind.label)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(p.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(p.soft)
                        .clipShape(Capsule())

                    TextField("名称", text: bindingAsset(asset.id, \.name))
                        .textFieldStyle(.plain)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(p.ink)

                    Spacer()

                    GlassPillButton(
                        title: "AI 导演优化全套方位词",
                        systemImage: "sparkles",
                        palette: p,
                        compact: true,
                        helpText: "让右侧 AI 导演一次性为你写好该\(asset.kind.label)全部 \(slots.count) 个方位的精准生图提示词"
                    ) {
                        dispatchFullSheetPromptsToDirector(asset: asset, slots: slots, visualStyle: proj.visualStyle)
                    }

                    GlassIconButton(systemImage: "trash", palette: p, size: 26, iconSize: 11.5, helpText: "删除该资产") {
                        state.mutateCurrentProject { $0.assets.removeAll { $0.id == asset.id } }
                        selectedAssetId = nil
                    }
                }

                // Core Summary + Kling Element ID row
                HStack(spacing: 8) {
                    TextField("核心外观 / 空间气质描述", text: bindingAsset(asset.id, \.summary))
                        .textFieldStyle(.plain)
                        .font(.system(size: 13.5))
                        .foregroundStyle(p.body)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(p.subtle)
                        .clipShape(RoundedRectangle(cornerRadius: 8))

                    TextField("可灵 Element ID", text: bindingAsset(asset.id, \.klingElementId))
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .foregroundStyle(p.secondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .frame(width: 150)
                        .background(p.subtle)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                // 2. Stage: Single High-Res Lightbox View OR Multi-Angle Turnaround Comparison Grid
                if stageMode == "sheet" {
                    multiAngleComparisonGrid(asset: asset, slots: slots, currentKey: currentSlot.angleKey, palette: p)
                } else {
                    singleAngleHeroStage(asset: asset, slot: currentSlot, palette: p)
                }

                // 3. Angle Slot Selector Strip (Shows all 6 character or 6 scene angles cleanly)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(asset.kind == .character ? "角色立体方位（6 视图）" : (asset.kind == .scene ? "环境空间方位（6 机位）" : "道具方位（3 视图）"))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(p.muted)
                        Spacer()
                        Text("点击切换方位 · 拖图直接落盘 \(asset.kind.folderName)/")
                            .font(.system(size: 11.5))
                            .foregroundStyle(p.muted)
                    }

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 122), spacing: 8)], spacing: 8) {
                        ForEach(slots) { slot in
                            let active = slot.angleKey == currentSlot.angleKey
                            Button {
                                selectedAngleKey = slot.angleKey
                                if stageMode == "sheet" { stageMode = "single" }
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    ZStack(alignment: .topTrailing) {
                                        if !slot.imageUrl.isEmpty {
                                            RemoteThumbView(urlString: slot.imageUrl, fallbackIcon: "photo", palette: p)
                                                .frame(height: 68)
                                                .frame(maxWidth: .infinity)
                                                .clipped()
                                        } else {
                                            ZStack {
                                                p.subtle
                                                Image(systemName: angleIcon(slot.angleKey))
                                                    .font(.system(size: 18, weight: .light))
                                                    .foregroundStyle(p.muted.opacity(0.65))
                                            }
                                            .frame(height: 68)
                                            .frame(maxWidth: .infinity)
                                        }

                                        Circle()
                                            .fill(slot.imageUrl.isEmpty ? p.muted.opacity(0.35) : p.positive)
                                            .frame(width: 6, height: 6)
                                            .padding(6)
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                                    Text(slot.label)
                                        .font(.system(size: 12.5, weight: active ? .semibold : .medium))
                                        .foregroundStyle(active ? p.ink : p.body)
                                        .lineLimit(1)
                                }
                                .padding(6)
                                .background(active ? p.selected : p.elevated)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(active ? p.solid.opacity(0.7) : p.edge, lineWidth: active ? 1.2 : 0.6)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // 4. Current Angle Prompt & Dual-Engine Generation Controls (Kling + GPT)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Text("当前方位提示词 · \(currentSlot.label)")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(p.ink)
                        Spacer()
                        Text(currentSlot.hint)
                            .font(.system(size: 11.5))
                            .foregroundStyle(p.muted)
                            .lineLimit(1)
                    }

                    TextEditor(
                        text: Binding(
                            get: { activePrompt },
                            set: { val in
                                updateSlot(assetId: asset.id, angleKey: currentSlot.angleKey) { $0.prompt = val }
                            }
                        )
                    )
                    .font(.system(size: 13.5))
                    .foregroundStyle(p.body)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(height: 82)
                    .background(p.subtle)
                    .clipShape(RoundedRectangle(cornerRadius: 9))

                    // Action Buttons Row: Kling / GPT / Upload / Paste / Reference
                    HStack(spacing: 7) {
                        GlassPillButton(
                            title: generatingSlotKey == "\(asset.id):\(currentSlot.angleKey)" ? "生成中…" : "可灵生成此方位",
                            systemImage: "sparkles",
                            palette: p,
                            prominent: true,
                            compact: true,
                            loading: generatingSlotKey == "\(asset.id):\(currentSlot.angleKey)"
                        ) {
                            generateAngleWithKling(asset: asset, slot: currentSlot, prompt: activePrompt, aspectRatio: currentSlot.angleKey == "turnaround" || asset.kind == .scene ? "16:9" : "3:4")
                        }

                        GlassPillButton(
                            title: "复制给 GPT 生图",
                            systemImage: "doc.on.doc",
                            palette: p,
                            compact: true,
                            helpText: "自动带上已有正面/全景参考图链接与一致性约束，直接粘贴到 ChatGPT / GPT Image 即可精准生成该方位"
                        ) {
                            copyGPTPromptForSlot(asset: asset, slot: currentSlot, prompt: activePrompt)
                        }

                        GlassPillButton(
                            title: "上传本地图",
                            systemImage: "icloud.and.arrow.up",
                            palette: p,
                            compact: true,
                            loading: uploadingSlotKey == "\(asset.id):\(currentSlot.angleKey)"
                        ) {
                            uploadLocalImageForSlot(asset: asset, slot: currentSlot)
                        }

                        GlassIconButton(
                            systemImage: "doc.on.clipboard",
                            palette: p,
                            size: 26,
                            iconSize: 11.5,
                            helpText: "粘贴剪贴板图片到此方位并上传 GitHub"
                        ) {
                            pasteClipboardForSlot(asset: asset, slot: currentSlot)
                        }

                        Spacer()

                        if !currentSlot.imageUrl.isEmpty {
                            GlassIconButton(
                                systemImage: "arrow.up.right.square",
                                palette: p,
                                size: 26,
                                iconSize: 11.5,
                                helpText: "附带此方位图到右侧 AI 导演台"
                            ) {
                                state.directorOpen = true
                                state.pendingDirectorAttachment = AttachedImage(
                                    id: "ref-\(UUID().uuidString.prefix(6))",
                                    name: "\(asset.name)_\(currentSlot.label)",
                                    remoteUrl: currentSlot.imageUrl,
                                    localPath: "",
                                    uploading: false,
                                    error: nil
                                )
                            }
                        }
                    }

                    // Editable URL / base prompt quick collapse
                    HStack(spacing: 8) {
                        TextField(
                            "或直接粘贴该方位图片 URL（GitHub / 可灵）",
                            text: Binding(
                                get: { currentSlot.imageUrl },
                                set: { val in
                                    updateSlot(assetId: asset.id, angleKey: currentSlot.angleKey) { $0.imageUrl = val }
                                }
                            )
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(p.muted)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(p.subtle)
                        .clipShape(RoundedRectangle(cornerRadius: 7))

                        if !currentSlot.imageUrl.isEmpty {
                            GlassIconButton(systemImage: "trash", palette: p, size: 24, iconSize: 10.5, helpText: "清空此方位图片") {
                                updateSlot(assetId: asset.id, angleKey: currentSlot.angleKey) {
                                    $0.imageUrl = ""
                                    $0.localRelPath = ""
                                }
                            }
                        }
                    }
                }
                .padding(12)
                .animaInnerCard(p, cornerRadius: 12)
            }
            .padding(14)
        }
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            handleSlotDrop(providers: providers, asset: asset, slot: currentSlot)
        }
    }

    private func singleAngleHeroStage(asset: AssetItem, slot: AssetAngleView, palette p: AnimaPalette) -> some View {
        ZStack(alignment: .bottomLeading) {
            if !slot.imageUrl.isEmpty {
                RemoteThumbView(urlString: slot.imageUrl, fallbackIcon: angleIcon(slot.angleKey), palette: p)
                    .frame(height: 270)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .contentShape(Rectangle())
                    .onTapGesture { lightboxUrl = slot.imageUrl }
            } else {
                VStack(spacing: 10) {
                    Image(systemName: angleIcon(slot.angleKey))
                        .font(.system(size: 32, weight: .light))
                        .foregroundStyle(p.muted.opacity(0.65))
                    Text("\(asset.name) · \(slot.label)")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(p.ink)
                    Text(slot.hint)
                        .font(.system(size: 12.5))
                        .foregroundStyle(p.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 380)
                    Text("点击下方「可灵生成」或「复制给 GPT 生图」，生成后直接拖入或 ⌘V 粘贴到这里")
                        .font(.system(size: 12))
                        .foregroundStyle(p.muted)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 230)
                .background(p.subtle)
            }

            // Corner Overlay Badges
            HStack {
                Text("\(slot.label)\(slot.imageUrl.isEmpty ? " · 待生成" : " · 点击放大原图")")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.55))
                    .clipShape(Capsule())
                Spacer()
                if !slot.imageUrl.isEmpty {
                    Button {
                        lightboxUrl = slot.imageUrl
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(Color.black.opacity(0.55))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("全屏高清查看")
                }
            }
            .padding(10)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(dropTargeted ? p.solid : p.edge, style: StrokeStyle(lineWidth: dropTargeted ? 1.5 : 0.7, dash: dropTargeted ? [6] : []))
        )
    }

    /// Side-by-side turnaround sheet grid for comparing all angles simultaneously
    private func multiAngleComparisonGrid(asset: AssetItem, slots: [AssetAngleView], currentKey: String, palette p: AnimaPalette) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 185), spacing: 10)], spacing: 10) {
            ForEach(slots) { slot in
                let isSel = slot.angleKey == currentKey
                VStack(alignment: .leading, spacing: 6) {
                    ZStack(alignment: .topLeading) {
                        if !slot.imageUrl.isEmpty {
                            RemoteThumbView(urlString: slot.imageUrl, fallbackIcon: angleIcon(slot.angleKey), palette: p)
                                .frame(height: 154)
                                .frame(maxWidth: .infinity)
                                .clipped()
                                .onTapGesture {
                                    selectedAngleKey = slot.angleKey
                                    lightboxUrl = slot.imageUrl
                                }
                        } else {
                            VStack(spacing: 6) {
                                Image(systemName: angleIcon(slot.angleKey))
                                    .font(.system(size: 22, weight: .light))
                                    .foregroundStyle(p.muted.opacity(0.6))
                                Text("点击配置")
                                    .font(.system(size: 12))
                                    .foregroundStyle(p.muted)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 154)
                            .background(p.subtle)
                            .onTapGesture {
                                selectedAngleKey = slot.angleKey
                                stageMode = "single"
                            }
                        }

                        Text(slot.label)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.black.opacity(0.58))
                            .clipShape(Capsule())
                            .padding(7)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                    Text(slot.hint)
                        .font(.system(size: 11.5))
                        .foregroundStyle(p.muted)
                        .lineLimit(1)
                }
                .padding(7)
                .background(p.elevated)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(isSel ? p.solid.opacity(0.75) : p.edge, lineWidth: isSel ? 1.2 : 0.6)
                )
            }
        }
    }

    private func emptyAssetsPlaceholder(palette p: AnimaPalette) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "person.3.sequence")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(p.muted)
            Text("暂无资产设定")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(p.ink)
            Text("可先在「世界观」或「AI 写剧本」自动提取角色与场景，或点右上角「+」手动创建。")
                .font(.system(size: 13))
                .foregroundStyle(p.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func lightboxModal(url: String, palette p: AnimaPalette) -> some View {
        VStack(spacing: 10) {
            HStack {
                Text("高清设定图预览")
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(p.ink)
                Spacer()
                GlassPillButton(title: "复制直链", systemImage: "doc.on.doc", palette: p, compact: true) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(url, forType: .string)
                    state.showToast("已复制图片直链")
                }
                GlassIconButton(systemImage: "xmark", palette: p, size: 26, iconSize: 12) {
                    lightboxUrl = nil
                }
            }
            RemoteThumbView(urlString: url, fallbackIcon: "photo", palette: p)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .padding(16)
        .frame(width: 820, height: 600)
        .background(p.isDark ? Color(red: 0.08, green: 0.085, blue: 0.10) : Color.white)
    }

    // MARK: - GitHub Gallery

    private func githubGallerySection(proj: DramaProject, palette p: AnimaPalette) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if proj.uploads.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "icloud.and.arrow.up")
                        .font(.system(size: 26))
                        .foregroundStyle(p.muted.opacity(0.55))
                    Text("拖入图片直传作品仓库 \(state.config.github.owner)/\(state.config.github.worksRepo)")
                        .font(.system(size: 13.5))
                        .foregroundStyle(p.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 64)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                    ForEach(proj.uploads) { item in
                        VStack(alignment: .leading, spacing: 0) {
                            RemoteThumbView(urlString: item.url, fallbackIcon: "photo", palette: p)
                                .frame(height: 128)
                                .frame(maxWidth: .infinity)
                                .clipped()
                                .onTapGesture { lightboxUrl = item.url }

                            HStack(spacing: 4) {
                                Text(item.name)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(p.ink)
                                    .lineLimit(1)
                                Spacer()
                                GlassIconButton(systemImage: "doc.on.doc", palette: p, size: 22, iconSize: 10, helpText: "复制 URL") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(item.url, forType: .string)
                                    state.showToast("已复制直链")
                                }
                                GlassIconButton(systemImage: "photo.badge.plus", palette: p, size: 22, iconSize: 10, helpText: "设为选中分镜首图") {
                                    state.applyMediaToSelectedShotKeyframe(item.url)
                                }
                                GlassIconButton(
                                    systemImage: "trash",
                                    palette: p,
                                    accent: p.danger,
                                    size: 22,
                                    iconSize: 10,
                                    helpText: "从 GitHub 仓库 (\(item.repo)) 删除",
                                    disabled: deletingUploadId == item.id
                                ) {
                                    deleteUpload(item)
                                }
                            }
                            .padding(8)
                        }
                        .animaInnerCard(p, cornerRadius: 11)
                    }
                }
                .padding(12)
            }
        }
    }

    // MARK: - Smart Angle Prompt Composer & Generators

    private func resolvedAnglePrompt(asset: AssetItem, slot: AssetAngleView, visualStyle: String) -> String {
        if !slot.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return slot.prompt
        }
        let base = asset.prompt.isEmpty ? "\(asset.name)，\(asset.summary)" : asset.prompt
        let style = visualStyle.isEmpty ? "高品质电影级现代动漫厚涂质感，精细光影，统一色板" : visualStyle
        let forbid = state.currentProject?.aiMemory.forbiddenRules.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let redLineNote = forbid.isEmpty ? "" : "。风格避忌：\(forbid.replacingOccurrences(of: "\n", with: " "))"

        switch (asset.kind, slot.angleKey) {
        case (.character, "turnaround"):
            return "专业动画角色三视图设定表（Character Turnaround Sheet），16:9 横构图，同一角色并排展示「正面全身、90度侧面全身、180度背面全身」，站姿端正、三视图身高比例严格一致，纯中性浅灰白背景无复杂阴影，清晰展示五官、服装剪裁与配饰结构。角色设定：\(base)。画风：\(style)\(redLineNote)"
        case (.character, "front"):
            return "动画角色标准正面全身定妆照（Front View），平视镜头居中，表情自然沉稳，中性棚拍柔光，五官清晰、服装层次与材质完整可见，干净纯色背景。角色设定：\(base)。画风：\(style)\(redLineNote)"
        case (.character, "three_quarter"):
            return "动画角色 3/4 半侧面立体全身视图（3/4 View），带电影级轮廓侧光与体积感，展现角色动态气质、面部立体结构与服装立体褶皱。角色设定：\(base)。画风：\(style)\(redLineNote)"
        case (.character, "side"):
            return "动画角色 90 度纯侧面全身视图（Side Profile View），严格保持与正面定妆照完全一致的发型厚度、鼻梁下颌轮廓、身高比例与腰间武器佩饰，纯中性背景。角色设定：\(base)。画风：\(style)\(redLineNote)"
        case (.character, "back"):
            return "动画角色 180 度背面全身视图（Back View），严格保持与正面图完全一致的发尾层次、披风剪裁、背部护具与武器背负细节，纯中性背景。角色设定：\(base)。画风：\(style)\(redLineNote)"
        case (.character, "closeup"):
            return "动画角色面部高精度特写与表情设定表（Expression Sheet），2x2 构图展示同一张脸的 4 种情绪：冷静克制、警觉凝视、压抑愤怒、脆弱隐忍，五官特征严格锁定一致。角色设定：\(base)。画风：\(style)\(redLineNote)"
        case (.scene, "wide"):
            return "动画电影场景全景建立概念图（Wide Establishing Shot），24mm 广角，完整交代建筑结构、空间尺度、空气透视、主光源方向与整体色彩氛围，无人物占位。场景设定：\(base)。画风：\(style)\(redLineNote)"
        case (.scene, "front"):
            return "场景主景正面视角（Front Hero Angle），平视 35mm 电影镜头正对空间核心主体（主座/主建筑/主通道），细致刻画材质纹理、光影层次与前景纵深。场景设定：\(base)。画风：\(style)\(redLineNote)"
        case (.scene, "reverse"):
            return "同一空间的 180 度反向视角（Reverse Shot Angle），站在主景前向后回望来路、门廊或窗外景色，与主景保持完全一致的建筑材质、地板纹路、色温与光线方向，用于影视正反打镜头。场景设定：\(base)。画风：\(style)\(redLineNote)"
        case (.scene, "left"):
            return "同一空间的左侧 90 度视角（Left Side Angle），展现左侧墙面/廊柱/侧窗逆光与局部陈设结构，材质光影与全景图严格一致。场景设定：\(base)。画风：\(style)\(redLineNote)"
        case (.scene, "right"):
            return "同一空间的右侧 -90 度视角（Right Side Angle），展现右侧建筑结构、道具陈设与暗部空间层次，材质光影与全景图严格一致。场景设定：\(base)。画风：\(style)\(redLineNote)"
        case (.scene, "topdown"):
            return "同一场景的垂直俯视平面布局概念图（Top-Down Architectural Floorplan View），清晰展示空间分区、门窗通道、主光源位置与人物走位动线，风格统一。场景设定：\(base)。画风：\(style)\(redLineNote)"
        case (.prop, "detail"):
            return "关键道具微距细节特写（Close-up Detail View），清晰展现表面铭文、磨损裂纹、金属/器物纹理与局部发光结构，棚拍暗背景高对比打光。道具设定：\(base)。画风：\(style)\(redLineNote)"
        case (.prop, "active"):
            return "关键道具激发态与手持比例展示（Active State & Scale），展现灵辉/特效激活时的能量光效与光影氛围。道具设定：\(base)。画风：\(style)\(redLineNote)"
        default:
            return "\(base)。画风：\(style)\(redLineNote)"
        }
    }

    private func angleIcon(_ key: String) -> String {
        switch key {
        case "turnaround": return "rectangle.split.3x1"
        case "front": return "person.crop.rectangle"
        case "three_quarter": return "cube.transparent"
        case "side": return "arrow.right.to.line"
        case "back": return "arrow.uturn.backward"
        case "closeup": return "face.smiling"
        case "wide": return "pano"
        case "reverse": return "arrow.left.arrow.right"
        case "left": return "arrow.left.square"
        case "right": return "arrow.right.square"
        case "topdown": return "square.grid.2x2"
        case "detail": return "magnifyingglass"
        case "active": return "bolt"
        default: return "photo"
        }
    }

    private func copyGPTPromptForSlot(asset: AssetItem, slot: AssetAngleView, prompt: String) {
        let primaryRef = asset.resolvedViews.first(where: { !$0.imageUrl.isEmpty && $0.angleKey != slot.angleKey })?.imageUrl ?? asset.displayImageUrl
        let ratio = (slot.angleKey == "turnaround" || asset.kind == .scene) ? "16:9 横图" : "3:4 竖图"
        var full = """
请帮我生成一张【\(asset.name) - \(slot.label)】设定图（比例：\(ratio)）。
\(primaryRef.isEmpty ? "" : "\n【强一致性参考图（请严格保持同一张脸/同一服装/同一空间材质与光影）】\n\(primaryRef)\n")
【画面要求】
\(prompt)
"""
        if asset.kind == .character && slot.angleKey != "turnaround" {
            full += "\n注意：不要添加文字标签水印，保证面部特征、发型、服装颜色与配饰和参考图 100% 一致。"
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(full, forType: .string)
        state.showToast("已复制「\(slot.label)」GPT/可灵生图指令（含一致性参考链接）")
    }

    private func generateAngleWithKling(asset: AssetItem, slot: AssetAngleView, prompt: String, aspectRatio: String) {
        let slotToken = "\(asset.id):\(slot.angleKey)"
        let refUrl = asset.resolvedViews.first(where: { !$0.imageUrl.isEmpty && $0.angleKey != slot.angleKey })?.imageUrl
            ?? (asset.displayImageUrl.isEmpty ? nil : asset.displayImageUrl)

        if state.config.klingApi.mode == .directApi {
            if state.config.klingApi.isDirectReady {
                generatingSlotKey = slotToken
                let apiCfg = state.config.klingApi
                state.showToast("正在调用国内可灵 API 生成「\(asset.name)·\(slot.label)」…")
                Task {
                    do {
                        let out = try await KlingAPIClient.shared.generateImage(
                            prompt: prompt,
                            aspectRatio: aspectRatio,
                            referenceImageUrl: refUrl,
                            config: apiCfg
                        ) { [weak state] msg in
                            Task { @MainActor in state?.showToast(msg) }
                        }
                        updateSlot(assetId: asset.id, angleKey: slot.angleKey) {
                            $0.imageUrl = out.url
                            $0.prompt = prompt
                        }
                        state.showToast("「\(asset.name)·\(slot.label)」已生成并填入")
                    } catch {
                        errorMsg = error.localizedDescription
                    }
                    generatingSlotKey = nil
                }
            } else {
                state.openDomesticKlingWithPrompt(prompt)
            }
        } else {
            state.sendDirectorMessage(
                rawPrompt: "请使用可灵生图为【\(asset.name) - \(slot.label)】生成设定图（画幅 \(aspectRatio)）：\n\(prompt)\(refUrl == nil ? "" : "\n一致性参考图：\(refUrl!)")",
                displayPrompt: "生成 \(asset.name)·\(slot.label)"
            )
        }
    }

    private func dispatchFullSheetPromptsToDirector(asset: AssetItem, slots: [AssetAngleView], visualStyle: String) {
        let angleList = slots.map { "- \($0.label)（\($0.angleKey)）：\($0.hint)" }.joined(separator: "\n")
        let prompt = """
请为\(asset.kind.label)「\(asset.name)」撰写全套 \(slots.count) 个方位的专业生图提示词（分别可直接用于可灵 AI 和 GPT 生图，保证多角度外貌/服装/建筑材质 100% 统一）：
核心设定：\(asset.summary)
底词：\(asset.prompt)
全局画风：\(visualStyle)

需要覆盖以下全部方位：
\(angleList)

请按方位分小节清晰输出，并直接把优化后的提示词写回 `anima.json` 对应资产的 `views` 数组中（工作台会自动刷新同步）。
"""
        state.sendDirectorMessage(rawPrompt: prompt, displayPrompt: "优化「\(asset.name)」全套 \(slots.count) 方位生图词")
    }

    // MARK: - Uploads & Mutations

    private func uploadLocalImageForSlot(asset: AssetItem, slot: AssetAngleView) {
        guard let url = state.pickImageFiles(allowMultiple: false).first else { return }
        uploadURL(url, intoAsset: asset, slot: slot)
    }

    private func uploadURL(_ url: URL, intoAsset asset: AssetItem, slot: AssetAngleView) {
        let token = "\(asset.id):\(slot.angleKey)"
        uploadingSlotKey = token
        errorMsg = nil

        let relPath = ProjectStore.shared.copyAssetIntoWorkspace(
            sourceURL: url,
            workspacePath: state.currentProject?.workspacePath ?? "",
            subfolder: asset.kind.folderName,
            preferredName: "\(asset.name)_\(slot.label)"
        ) ?? ""

        let cfg = state.config.github
        let projName = state.currentProject?.title ?? "project"
        Task {
            do {
                let res = try await GitHubUploadService.shared.uploadLocalFile(url: url, scope: .work(projectName: projName), config: cfg)
                state.recordUpload(res)
                updateSlot(assetId: asset.id, angleKey: slot.angleKey) {
                    $0.imageUrl = res.url
                    $0.localRelPath = relPath
                }
                if asset.githubUrl.isEmpty {
                    updateAsset(asset.id) {
                        $0.githubUrl = res.url
                        $0.imageUrl = res.url
                        if !relPath.isEmpty { $0.localRelPath = relPath }
                    }
                }
                state.showToast("已归档 \(asset.kind.folderName)/ 并上传至作品图床")
            } catch {
                // Even if GitHub upload fails, still save local file path so user sees it!
                if !relPath.isEmpty, let ws = state.currentProject?.workspacePath {
                    let localUrl = URL(fileURLWithPath: ws).appendingPathComponent(relPath).absoluteString
                    updateSlot(assetId: asset.id, angleKey: slot.angleKey) {
                        $0.imageUrl = localUrl
                        $0.localRelPath = relPath
                    }
                }
                errorMsg = error.localizedDescription
            }
            uploadingSlotKey = nil
        }
    }

    private func pasteClipboardForSlot(asset: AssetItem, slot: AssetAngleView) {
        guard let img = NSImage(pasteboard: NSPasteboard.general) else {
            state.showToast("剪贴板中没有图片")
            return
        }
        let token = "\(asset.id):\(slot.angleKey)"
        uploadingSlotKey = token
        let fileName = "\(asset.name)_\(slot.angleKey)_\(Int(Date().timeIntervalSince1970)).png"
        let cfg = state.config.github
        let projName = state.currentProject?.title ?? "project"
        Task {
            do {
                let res = try await GitHubUploadService.shared.uploadImage(img, suggestedName: fileName, scope: .work(projectName: projName), config: cfg)
                state.recordUpload(res)
                updateSlot(assetId: asset.id, angleKey: slot.angleKey) { $0.imageUrl = res.url }
                if asset.githubUrl.isEmpty {
                    updateAsset(asset.id) {
                        $0.githubUrl = res.url
                        $0.imageUrl = res.url
                    }
                }
                state.showToast("已粘贴并上传至「\(asset.name)·\(slot.label)」")
            } catch {
                errorMsg = error.localizedDescription
            }
            uploadingSlotKey = nil
        }
    }

    private func handleSlotDrop(providers: [NSItemProvider], asset: AssetItem, slot: AssetAngleView) -> Bool {
        guard let prov = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        prov.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            var fileUrl: URL? = nil
            if let data = item as? Data, let u = URL(dataRepresentation: data, relativeTo: nil) {
                fileUrl = u
            } else if let u = item as? URL {
                fileUrl = u
            }
            if let fileUrl {
                Task { @MainActor in
                    self.uploadURL(fileUrl, intoAsset: asset, slot: slot)
                }
            }
        }
        return true
    }

    private func uploadFiles(_ urls: [URL]) {
        uploadingBatch = true
        errorMsg = nil
        let cfg = state.config.github
        let projName = state.currentProject?.title ?? "project"
        Task {
            for url in urls {
                do {
                    let res = try await GitHubUploadService.shared.uploadLocalFile(url: url, scope: .work(projectName: projName), config: cfg)
                    state.recordUpload(res)
                } catch {
                    errorMsg = error.localizedDescription
                }
            }
            uploadingBatch = false
            if errorMsg == nil {
                state.showToast("已上传 \(urls.count) 张至作品仓库 (\(cfg.worksRepo))")
            }
        }
    }

    private func deleteUpload(_ item: UploadRecord) {
        deletingUploadId = item.id
        errorMsg = nil
        let cfg = state.config.github
        Task {
            do {
                try await GitHubUploadService.shared.deleteFile(
                    repo: item.repo,
                    branch: item.branch,
                    repoPath: item.repoPath,
                    sha: item.sha.isEmpty ? nil : item.sha,
                    config: cfg
                )
                state.mutateCurrentProject { proj in
                    proj.uploads.removeAll { $0.id == item.id }
                }
                state.showToast("已从 GitHub 仓库删除 \(item.name)")
            } catch {
                errorMsg = error.localizedDescription
            }
            deletingUploadId = nil
        }
    }

    private func addBlankAsset(_ kind: AssetKind) {
        let newId = "asset-\(UUID().uuidString.prefix(8).lowercased())"
        let slots = AssetAngleView.defaultSlots(for: kind)
        state.mutateCurrentProject { proj in
            proj.assets.insert(
                AssetItem(
                    id: newId,
                    kind: kind,
                    name: kind == .character ? "新角色" : (kind == .scene ? "新场景" : "新道具"),
                    summary: "",
                    prompt: "",
                    imageUrl: "",
                    githubUrl: "",
                    klingElementId: "",
                    tags: [],
                    views: slots,
                    createdAt: Date().timeIntervalSince1970
                ),
                at: 0
            )
        }
        selectedAssetId = newId
        selectedAngleKey = slots.first?.angleKey ?? ""
    }

    private func updateAsset(_ id: String, _ update: (inout AssetItem) -> Void) {
        state.mutateCurrentProject { proj in
            guard let idx = proj.assets.firstIndex(where: { $0.id == id }) else { return }
            update(&proj.assets[idx])
        }
    }

    private func updateSlot(assetId: String, angleKey: String, _ update: (inout AssetAngleView) -> Void) {
        state.mutateCurrentProject { proj in
            guard let aIdx = proj.assets.firstIndex(where: { $0.id == assetId }) else { return }
            var slots = proj.assets[aIdx].resolvedViews
            if let sIdx = slots.firstIndex(where: { $0.angleKey == angleKey }) {
                update(&slots[sIdx])
                proj.assets[aIdx].views = slots
                if !slots[sIdx].imageUrl.isEmpty && proj.assets[aIdx].githubUrl.isEmpty {
                    proj.assets[aIdx].imageUrl = slots[sIdx].imageUrl
                    if slots[sIdx].imageUrl.contains("raw.githubusercontent.com") {
                        proj.assets[aIdx].githubUrl = slots[sIdx].imageUrl
                    }
                }
            }
        }
    }

    private func bindingAsset(_ id: String, _ kp: WritableKeyPath<AssetItem, String>) -> Binding<String> {
        Binding(
            get: { state.currentProject?.assets.first(where: { $0.id == id })?[keyPath: kp] ?? "" },
            set: { val in updateAsset(id) { $0[keyPath: kp] = val } }
        )
    }
}

private struct LightboxURL: Identifiable {
    let id = UUID()
    let url: String
}
