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
            }
        }
    }
}

struct AnimaRootView: View {
    @ObservedObject var state: AppState

    var body: some View {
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
                    HStack(spacing: 10) {
                        if state.currentProject != nil && state.activeTab != .settings {
                            EpisodeSidebarView(state: state)
                                .frame(width: 244)
                        }

                        mainWorkspace
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        if state.currentProject != nil && state.directorOpen {
                            DirectorPanelView(state: state)
                                .frame(width: 378)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 2)
                    .padding(.bottom, 4)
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
