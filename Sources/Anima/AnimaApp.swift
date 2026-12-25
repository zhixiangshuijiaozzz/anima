import AppKit
import SwiftUI

final class AnimaAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct AnimaApp: App {
    @NSApplicationDelegateAdaptor(AnimaAppDelegate.self) var appDelegate
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup {
            AnimaRootView(state: state)
                .frame(minWidth: 1120, minHeight: 700)
                .fontDesign(.default)
                .preferredColorScheme(state.config.isDarkMode ? .dark : .light)
                .background(TransparentTitlebarConfigurator())
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1440, height: 860)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("打开工作文件夹…") {
                    state.chooseWorkspaceFolder()
                }
                .keyboardShortcut("o", modifiers: .command)

                Button("AI 创建剧本与分镜…") {
                    if state.currentProject != nil {
                        state.showAIScriptSheet = true
                    } else {
                        state.chooseWorkspaceFolder()
                    }
                }
                .keyboardShortcut("n", modifiers: .command)

                Divider()

                Button("Apple 语音对话与控制") {
                    state.toggleVoiceDirectorControl()
                }
                .keyboardShortcut("v", modifiers: [.command, .shift])

                Button("AI 记忆与创作红线…") {
                    if state.currentProject != nil {
                        state.showAIMemorySheet = true
                    }
                }
                .keyboardShortcut("m", modifiers: .command)
            }
        }
    }
}

struct AnimaRootView: View {
    @ObservedObject var state: AppState
    @AppStorage("anima.sidebarWidth") private var sidebarWidth: Double = 244
    @AppStorage("anima.directorWidth") private var directorWidth: Double = 390

    var body: some View {
        let p = state.palette
        ZStack {
            NexusAuroraBackground(isDark: state.config.isDarkMode)

            VStack(spacing: 0) {
                TopBarView(state: state)

                if state.currentProject == nil && state.activeTab != .settings {
                    WorkspaceWelcomeView(state: state)
                        .padding(.horizontal, 14)
                        .padding(.top, 4)
                        .padding(.bottom, 6)
                } else {
                    HStack(spacing: 0) {
                        if state.currentProject != nil && state.activeTab != .settings {
                            EpisodeSidebarView(state: state)
                                .frame(width: max(180, min(380, sidebarWidth)))

                            VerticalSplitHandle(
                                value: $sidebarWidth,
                                range: 180...380,
                                defaultValue: 244,
                                invertDelta: false,
                                palette: p
                            )
                        }

                        mainWorkspace
                            .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)

                        if state.currentProject != nil && state.directorOpen {
                            VerticalSplitHandle(
                                value: $directorWidth,
                                range: 280...680,
                                defaultValue: 390,
                                invertDelta: true,
                                palette: p
                            )

                            DirectorPanelView(state: state)
                                .frame(width: max(280, min(680, directorWidth)))
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 1)
                    .padding(.bottom, 3)
                }

                StatusBarView(state: state)
            }
            .ignoresSafeArea(.container, edges: .top)

            VStack {
                Spacer()
                VoiceFloatingHUD(state: state, voice: state.voice)
                    .padding(.bottom, 34)
            }
            .allowsHitTesting(state.voice.isListening || state.voice.errorMessage != nil)
        }
        .sheet(isPresented: $state.showAIScriptSheet) {
            AIScriptCreatorSheet(state: state)
        }
        .sheet(isPresented: $state.showWorldBibleSheet) {
            AIWorldBibleSheet(state: state)
        }
        .sheet(isPresented: $state.showAIMemorySheet) {
            AIMemorySheet(state: state)
        }
    }

    @ViewBuilder
    private var mainWorkspace: some View {
        switch state.activeTab {
        case .bible:
            WorldBibleView(state: state)
        case .storyboard:
            StoryboardView(state: state)
        case .assets:
            AssetVaultView(state: state)
        case .canvas:
            PipelineCanvasView(state: state)
        case .timeline:
            TimelineView(state: state)
        case .settings:
            SettingsView(state: state)
        }
    }
}
