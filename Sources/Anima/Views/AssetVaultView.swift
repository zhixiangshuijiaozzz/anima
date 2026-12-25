import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct AssetVaultView: View {
    @ObservedObject var state: AppState
    @State private var filterTab: String = "all"
    @State private var uploadingBatch: Bool = false
    @State private var uploadingAssetId: String? = nil
    @State private var deletingUploadId: String? = nil
    @State private var errorMsg: String? = nil
    @State private var dropTargeted: Bool = false

    var body: some View {
        let p = state.palette
        VStack(spacing: 0) {
            if let proj = state.currentProject {
                HStack(spacing: 8) {
                    GlassSegmentedPicker(
                        selection: $filterTab,
                        options: [
                            GlassOption(id: "all", label: "全部"),
                            GlassOption(id: "character", label: "角色"),
                            GlassOption(id: "scene", label: "场景"),
                            GlassOption(id: "prop", label: "道具"),
                            GlassOption(id: "github", label: "图床 \(proj.uploads.count)")
                        ],
                        palette: p
                    )

                    Spacer()

                    GlassPillButton(
                        title: "传图床",
                        systemImage: "icloud.and.arrow.up",
                        palette: p,
                        prominent: true,
                        compact: true,
                        loading: uploadingBatch,
                        helpText: "上传本地图片到 GitHub 图床"
                    ) {
                        let files = state.pickImageFiles(allowMultiple: true)
                        if !files.isEmpty { uploadFiles(files) }
                    }

                    GlassIconButton(
                        systemImage: "person.badge.plus",
                        palette: p,
                        size: 26,
                        iconSize: 12,
                        helpText: "新增角色"
                    ) {
                        addBlankAsset(.character)
                    }

                    GlassIconButton(
                        systemImage: "mountain.2",
                        palette: p,
                        size: 26,
                        iconSize: 12,
                        helpText: "新增场景"
                    ) {
                        addBlankAsset(.scene)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)

                Divider().overlay(p.edge)

                if !state.config.github.isConfigured {
                    HStack(spacing: 8) {
                        Image(systemName: "icloud.slash").font(.system(size: 13)).foregroundStyle(p.caution)
                        Text("未配置 GitHub Token").font(.system(size: 13)).foregroundStyle(p.caution)
                        Spacer()
                        GlassPillButton(title: "配置", palette: p, compact: true) {
                            state.activeTab = .settings
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.orange.opacity(0.10))
                }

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

                if dropTargeted {
                    HStack {
                        Spacer()
                        Label("松开上传至 \(state.config.github.repo)", systemImage: "icloud.and.arrow.up")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(p.solid)
                        Spacer()
                    }
                    .padding(.vertical, 16)
                    .background(p.selected)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(p.solid, style: StrokeStyle(lineWidth: 1.2, dash: [5])))
                    .padding(12)
                }

                ScrollView {
                    if filterTab == "github" {
                        githubGallerySection(proj: proj, palette: p)
                    } else {
                        let filtered = proj.assets.filter { filterTab == "all" || $0.kind.rawValue == filterTab }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 12)], spacing: 12) {
                            ForEach(filtered) { asset in
                                assetCard(asset: asset, palette: p)
                            }
                        }
                        .padding(12)
                    }
                }
            }
        }
        .animaCard(p)
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            handleDrop(providers: providers)
        }
    }

    private func assetCard(asset: AssetItem, palette p: AnimaPalette) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                RemoteThumbView(urlString: asset.displayImageUrl, fallbackIcon: asset.kind.systemImage, palette: p)
                    .frame(height: 144)
                    .frame(maxWidth: .infinity)
                    .clipped()

                HStack(spacing: 5) {
                    Text(asset.kind.label)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())
                    Spacer()
                    Button {
                        uploadForAsset(asset.id)
                    } label: {
                        Group {
                            if uploadingAssetId == asset.id {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "icloud.and.arrow.up")
                                    .font(.system(size: 12.5, weight: .semibold))
                            }
                        }
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(.ultraThinMaterial)
                        .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("上传参考图到 GitHub 图床")

                    Button {
                        state.dispatchAssetPortrait(asset)
                    } label: {
                        Image(systemName: "sparkles")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(p.onSolid)
                            .frame(width: 24, height: 24)
                            .background(p.solid.opacity(0.92))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("AI 生成定妆图")
                }
                .padding(8)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    TextField(
                        "名称",
                        text: Binding(
                            get: { asset.name },
                            set: { val in updateAsset(asset.id) { $0.name = val } }
                        )
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(p.ink)

                    Spacer()

                    if !asset.displayImageUrl.isEmpty {
                        GlassIconButton(systemImage: "doc.on.doc", palette: p, size: 22, iconSize: 10, helpText: "复制直链") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(asset.displayImageUrl, forType: .string)
                            state.showToast("已复制直链")
                        }
                        GlassIconButton(systemImage: "arrow.up.right.square", palette: p, accent: p.solid, size: 22, iconSize: 10.5, helpText: "引用到导演台") {
                            state.directorOpen = true
                            state.pendingDirectorAttachment = AttachedImage(
                                id: "ref-\(UUID().uuidString.prefix(6))",
                                name: asset.name,
                                remoteUrl: asset.displayImageUrl,
                                localPath: "",
                                uploading: false,
                                error: nil
                            )
                        }
                    }

                    GlassIconButton(systemImage: "trash", palette: p, size: 22, iconSize: 10, helpText: "删除") {
                        state.mutateCurrentProject { $0.assets.removeAll { $0.id == asset.id } }
                    }
                }

                TextField(
                    "特征",
                    text: Binding(
                        get: { asset.summary },
                        set: { val in updateAsset(asset.id) { $0.summary = val } }
                    )
                )
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(p.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(p.subtle)
                .clipShape(RoundedRectangle(cornerRadius: 7))

                TextEditor(
                    text: Binding(
                        get: { asset.prompt },
                        set: { val in updateAsset(asset.id) { $0.prompt = val } }
                    )
                )
                .font(.system(size: 13))
                .foregroundStyle(p.body)
                .scrollContentBackground(.hidden)
                .padding(5)
                .frame(height: 46)
                .background(p.subtle)
                .clipShape(RoundedRectangle(cornerRadius: 7))

                HStack(spacing: 5) {
                    TextField(
                        "GitHub URL",
                        text: Binding(
                            get: { asset.githubUrl },
                            set: { val in
                                updateAsset(asset.id) {
                                    $0.githubUrl = val
                                    if !val.isEmpty { $0.imageUrl = val }
                                }
                            }
                        )
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(p.muted)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(p.subtle)
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                    TextField(
                        "Element ID",
                        text: Binding(
                            get: { asset.klingElementId },
                            set: { val in updateAsset(asset.id) { $0.klingElementId = val } }
                        )
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(p.muted)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(p.subtle)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
            .padding(10)
        }
        .animaInnerCard(p, cornerRadius: 12)
    }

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

                            HStack(spacing: 4) {
                                Text(item.name)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(p.ink)
                                    .lineLimit(1)
                                Spacer()
                                GlassIconButton(systemImage: "doc.on.doc", palette: p, size: 22, iconSize: 10, helpText: "复制直链") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(item.url, forType: .string)
                                    state.showToast("已复制直链")
                                }
                                GlassIconButton(systemImage: "person.badge.plus", palette: p, size: 22, iconSize: 10, helpText: "设为角色") {
                                    createAssetFromUpload(item, kind: .character)
                                }
                                GlassIconButton(systemImage: "arrow.up.right.square", palette: p, accent: p.solid, size: 22, iconSize: 10, helpText: "发导演台") {
                                    state.directorOpen = true
                                    state.pendingDirectorAttachment = AttachedImage(
                                        id: "ref-\(UUID().uuidString.prefix(6))",
                                        name: item.name,
                                        remoteUrl: item.url,
                                        localPath: "",
                                        uploading: false,
                                        error: nil
                                    )
                                }
                                GlassIconButton(
                                    systemImage: deletingUploadId == item.id ? "hourglass" : "trash",
                                    palette: p,
                                    accent: p.danger,
                                    size: 22,
                                    iconSize: 10,
                                    helpText: "从 GitHub 仓库 (\(item.repo)) 彻底删除此图",
                                    disabled: deletingUploadId == item.id
                                ) {
                                    deletingUploadId = item.id
                                    Task {
                                        await state.deleteWorkUpload(item)
                                        deletingUploadId = nil
                                    }
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                        }
                        .animaInnerCard(p, cornerRadius: 11)
                    }
                }
            }
        }
        .padding(12)
    }

    private func addBlankAsset(_ kind: AssetKind) {
        let now = Date().timeIntervalSince1970
        state.mutateCurrentProject { proj in
            proj.assets.insert(
                AssetItem(
                    id: "asset-\(UUID().uuidString.prefix(8).lowercased())",
                    kind: kind,
                    name: kind == .character ? "新角色" : kind == .scene ? "新场景" : "新道具",
                    summary: "",
                    prompt: "",
                    imageUrl: "",
                    githubUrl: "",
                    klingElementId: "",
                    tags: [],
                    createdAt: now
                ),
                at: 0
            )
        }
        if filterTab == "github" { filterTab = "all" }
    }

    private func createAssetFromUpload(_ item: UploadRecord, kind: AssetKind) {
        let now = Date().timeIntervalSince1970
        let baseName = (item.name as NSString).deletingPathExtension
        state.mutateCurrentProject { proj in
            proj.assets.insert(
                AssetItem(
                    id: "asset-\(UUID().uuidString.prefix(8).lowercased())",
                    kind: kind,
                    name: baseName.isEmpty ? "新角色" : baseName,
                    summary: "",
                    prompt: "",
                    imageUrl: item.url,
                    githubUrl: item.url,
                    klingElementId: "",
                    tags: [],
                    createdAt: now
                ),
                at: 0
            )
        }
        filterTab = kind.rawValue
        state.showToast("已设为\(kind.label)")
    }

    private func updateAsset(_ id: String, _ patch: (inout AssetItem) -> Void) {
        state.mutateCurrentProject { proj in
            guard let idx = proj.assets.firstIndex(where: { $0.id == id }) else { return }
            patch(&proj.assets[idx])
        }
    }

    private func uploadForAsset(_ assetId: String) {
        let files = state.pickImageFiles(allowMultiple: false)
        guard let file = files.first else { return }
        uploadingAssetId = assetId
        errorMsg = nil
        let cfg = state.config.github
        let wsPath = state.currentProject?.workspacePath ?? ""
        let projName = state.currentProject?.title ?? "project"
        let assetKind = state.currentProject?.assets.first(where: { $0.id == assetId })?.kind ?? .character
        let assetName = state.currentProject?.assets.first(where: { $0.id == assetId })?.name
        Task {
            do {
                let localRel = ProjectStore.shared.copyAssetIntoWorkspace(
                    sourceURL: file,
                    workspacePath: wsPath,
                    subfolder: assetKind.folderName,
                    preferredName: assetName
                ) ?? ""
                let res = try await GitHubUploadService.shared.uploadLocalFile(url: file, scope: .work(projectName: projName), config: cfg)
                state.recordUpload(res)
                updateAsset(assetId) {
                    $0.githubUrl = res.url
                    $0.imageUrl = res.url
                    if !localRel.isEmpty { $0.localRelPath = localRel }
                }
                state.showToast("已保存至工作区并上传 GitHub")
            } catch {
                errorMsg = error.localizedDescription
            }
            uploadingAssetId = nil
        }
    }

    private func uploadFiles(_ urls: [URL]) {
        uploadingBatch = true
        errorMsg = nil
        let cfg = state.config.github
        let projName = state.currentProject?.title ?? "project"
        Task {
            do {
                for url in urls {
                    let res = try await GitHubUploadService.shared.uploadLocalFile(url: url, scope: .work(projectName: projName), config: cfg)
                    state.recordUpload(res)
                }
                filterTab = "github"
                state.showToast("已上传 \(urls.count) 张图片至 \(cfg.worksRepo)")
            } catch {
                errorMsg = error.localizedDescription
            }
            uploadingBatch = false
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
                        self.uploadFiles([fileUrl])
                    }
                }
            }
        }
        return matched
    }
}
