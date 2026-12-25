import SwiftUI

struct SettingsView: View {
    @ObservedObject var state: AppState
    @State private var draft: AppConfig = AppConfig()
    @State private var showToken: Bool = false
    @State private var showKlingSecret: Bool = false
    @State private var testingUpload: Bool = false
    @State private var testStatus: (ok: Bool, text: String)? = nil
    @State private var testingKlingApi: Bool = false
    @State private var klingApiStatus: (ok: Bool, text: String)? = nil

    private let effortOptions: [GlassOption<String>] = [
        GlassOption(id: "low", label: "Low", subtitle: "快速"),
        GlassOption(id: "medium", label: "Medium", subtitle: "均衡推荐"),
        GlassOption(id: "high", label: "High", subtitle: "深度编排"),
        GlassOption(id: "xhigh", label: "XHigh", subtitle: "超深度思考")
    ]

    private let endpointOptions: [GlassOption<String>] = [
        GlassOption(id: "https://api-beijing.klingai.com", label: "国内北京节点", subtitle: "api-beijing.klingai.com"),
        GlassOption(id: "https://api-singapore.klingai.com", label: "国际新加坡节点", subtitle: "api-singapore.klingai.com")
    ]

    var body: some View {
        let p = state.palette
        let modelOptions: [GlassOption<String>] = state.models.isEmpty
            ? [GlassOption(id: draft.agy.defaultModel, label: draft.agy.defaultModel)]
            : state.models.map { GlassOption(id: $0.id, label: $0.name, subtitle: $0.id) }

        VStack(spacing: 0) {
            HStack {
                Text("设置")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(p.ink)
                Spacer()
                GlassPillButton(title: "保存", systemImage: "checkmark", palette: p, prominent: true, compact: true) {
                    state.saveConfig(draft)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    // Section 1: Engine Integration (CLI / MCP / Direct API)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("可灵 & AGY 接入方式", systemImage: "bolt.horizontal.circle")
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundStyle(p.ink)
                            Spacer()
                            GlassSegmentedPicker(
                                selection: $draft.klingApi.mode,
                                options: [
                                    GlassOption(id: KlingConnectionMode.directApi, label: "国内可灵 API"),
                                    GlassOption(id: KlingConnectionMode.agyMcp, label: "AGY CLI")
                                ],
                                palette: p
                            )
                        }

                        HStack(spacing: 8) {
                            statusPill("AGY CLI", ok: state.env.agyInstalled, palette: p)
                            statusPill("Kling MCP", ok: state.env.klingEnabled, palette: p)
                            statusPill("FFmpeg", ok: state.env.ffmpegInstalled, palette: p)
                        }

                        if draft.klingApi.mode == .directApi {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("可灵开放平台 JWT 直连（独立 API 资源包）")
                                        .font(.system(size: 13))
                                        .foregroundStyle(p.secondary)
                                    Spacer()
                                    GlassPillButton(
                                        title: "测试连通",
                                        systemImage: "antenna.radiowaves.left.and.right",
                                        palette: p,
                                        compact: true,
                                        loading: testingKlingApi
                                    ) {
                                        runTestKlingApi()
                                    }
                                }

                                GlassDropdown(
                                    selection: $draft.klingApi.baseUrl,
                                    options: endpointOptions,
                                    palette: p,
                                    icon: "globe",
                                    popoverWidth: 260
                                )

                                HStack(spacing: 10) {
                                    glassField(title: "AccessKey (AK)", palette: p) {
                                        TextField("可灵控制台 AccessKey", text: $draft.klingApi.accessKey)
                                            .textFieldStyle(.plain)
                                            .font(.system(size: 13.5))
                                    }
                                    glassField(title: "SecretKey (SK)", palette: p) {
                                        HStack(spacing: 4) {
                                            if showKlingSecret {
                                                TextField("SecretKey", text: $draft.klingApi.secretKey)
                                                    .textFieldStyle(.plain)
                                                    .font(.system(size: 13.5))
                                            } else {
                                                SecureField("SecretKey", text: $draft.klingApi.secretKey)
                                                    .textFieldStyle(.plain)
                                                    .font(.system(size: 13.5))
                                            }
                                            GlassIconButton(systemImage: showKlingSecret ? "eye.slash" : "eye", palette: p, size: 20, iconSize: 10) {
                                                showKlingSecret.toggle()
                                            }
                                        }
                                    }
                                }

                                if let ks = klingApiStatus {
                                    Text(ks.text)
                                        .font(.system(size: 13))
                                        .foregroundStyle(ks.ok ? p.positive : p.danger)
                                        .padding(8)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(ks.ok ? Color.green.opacity(0.12) : p.dangerSoft)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                            }
                            .padding(.top, 4)
                        }

                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("AGY 默认模型").font(.system(size: 12.5)).foregroundStyle(p.muted)
                                GlassDropdown(
                                    selection: $draft.agy.defaultModel,
                                    options: modelOptions,
                                    palette: p,
                                    icon: "cpu",
                                    popoverWidth: 260
                                )
                            }
                            .frame(maxWidth: .infinity)

                            VStack(alignment: .leading, spacing: 4) {
                                Text("推理强度").font(.system(size: 12.5)).foregroundStyle(p.muted)
                                GlassDropdown(
                                    selection: $draft.agy.defaultEffort,
                                    options: effortOptions,
                                    palette: p,
                                    maxWidth: 130,
                                    popoverWidth: 160
                                )
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text("刷新").font(.system(size: 12.5)).foregroundStyle(.clear)
                                GlassIconButton(systemImage: "arrow.clockwise", palette: p, size: 26, iconSize: 11, helpText: "刷新环境与模型") {
                                    Task {
                                        await state.refreshEnvironment()
                                        await state.refreshModels()
                                    }
                                }
                            }
                        }
                    }
                    .padding(14)
                    .animaInnerCard(p, cornerRadius: 12)

                    // Section 2: GitHub Image Host
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("GitHub 图床", systemImage: "icloud.and.arrow.up")
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundStyle(p.ink)
                            Spacer()
                            GlassPillButton(
                                title: "测试上传",
                                systemImage: "paperplane",
                                palette: p,
                                compact: true,
                                loading: testingUpload
                            ) {
                                runTestUpload()
                            }
                        }

                        HStack(spacing: 10) {
                            glassField(title: "Owner", palette: p) {
                                TextField("zhixiangshuijiaozzz", text: $draft.github.owner)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 14))
                            }
                            glassField(title: "Branch", palette: p) {
                                TextField("main", text: $draft.github.branch)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 14))
                            }
                        }

                        HStack(spacing: 10) {
                            glassField(title: "作品图床仓库（支持删除）", palette: p) {
                                TextField("anima", text: $draft.github.worksRepo)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 14))
                            }
                            glassField(title: "AI 聊天图床仓库", palette: p) {
                                TextField("antigravity-i", text: $draft.github.repo)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 14))
                            }
                        }

                        HStack(spacing: 10) {
                            glassField(title: "作品目录前缀", palette: p) {
                                TextField("works", text: $draft.github.worksPathPrefix)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 14))
                            }
                            glassField(title: "聊天目录前缀", palette: p) {
                                TextField("chat", text: $draft.github.pathPrefix)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 14))
                            }
                        }

                        glassField(title: "Personal Access Token", palette: p) {
                            HStack(spacing: 6) {
                                if showToken {
                                    TextField("ghp_xxx / github_pat_xxx", text: $draft.github.token)
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 14))
                                } else {
                                    SecureField("ghp_xxx / github_pat_xxx", text: $draft.github.token)
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 14))
                                }
                                GlassIconButton(systemImage: showToken ? "eye.slash" : "eye", palette: p, size: 22, iconSize: 11) {
                                    showToken.toggle()
                                }
                            }
                        }

                        glassField(title: "自定义 CDN（可选）", palette: p) {
                            TextField("留空默认 raw.githubusercontent.com", text: $draft.github.cdnBase)
                                .textFieldStyle(.plain)
                                .font(.system(size: 13.5))
                        }

                        if let status = testStatus {
                            Text(status.text)
                                .font(.system(size: 13))
                                .foregroundStyle(status.ok ? p.positive : p.danger)
                                .textSelection(.enabled)
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(status.ok ? Color.green.opacity(0.12) : p.dangerSoft)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding(14)
                    .animaInnerCard(p, cornerRadius: 12)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 16)
            }
        }
        .animaCard(p)
        .onAppear { draft = state.config }
        .onChange(of: state.config) { _, val in draft = val }
    }

    private func glassField<Content: View>(title: String, palette p: AnimaPalette, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 12.5))
                .foregroundStyle(p.muted)
            content()
                .foregroundStyle(p.ink)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(p.subtle)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func statusPill(_ label: String, ok: Bool, palette p: AnimaPalette) -> some View {
        HStack(spacing: 6) {
            Circle().fill(ok ? p.positive : p.danger).frame(width: 6, height: 6)
            Text(label).font(.system(size: 13, weight: .medium)).foregroundStyle(p.ink)
            Spacer()
            Text(ok ? "就绪" : "缺失").font(.system(size: 12)).foregroundStyle(ok ? p.positive : p.danger)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(p.subtle)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func runTestUpload() {
        testingUpload = true
        testStatus = nil
        let cfg = draft.github
        Task {
            do {
                let res = try await GitHubUploadService.shared.testUpload(scope: .work(projectName: "_ping"), config: cfg)
                try? await GitHubUploadService.shared.deleteFile(repo: res.repo, branch: res.branch, repoPath: res.repoPath, sha: res.sha, config: cfg)
                testStatus = (true, "上传与删除校验成功（作品仓库：\(res.repo)）")
                state.saveConfig(draft)
            } catch {
                testStatus = (false, error.localizedDescription)
            }
            testingUpload = false
        }
    }

    private func runTestKlingApi() {
        testingKlingApi = true
        klingApiStatus = nil
        let cfg = draft.klingApi
        Task {
            do {
                let msg = try await KlingAPIClient.shared.testConnection(config: cfg)
                klingApiStatus = (true, msg)
                state.saveConfig(draft)
            } catch {
                klingApiStatus = (false, error.localizedDescription)
            }
            testingKlingApi = false
        }
    }
}
