import SwiftUI
import AppKit

final class LegiAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct LegiLocalApp: App {
    @NSApplicationDelegateAdaptor(LegiAppDelegate.self) var appDelegate
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootContentView()
                .environmentObject(appState)
                .environment(\.uiScale, CGFloat(appState.uiScale))
                .preferredColorScheme(preferredScheme)
                .frame(minWidth: 920, minHeight: 600)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1380, height: 860)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Rechercher des mises à jour…") {
                    appState.updater.checkForUpdates(manual: true)
                }
            }
            CommandGroup(after: .textEditing) {
                Button("Rechercher un article...") {
                    appState.isSearchPopoverOpen = true
                }
                .keyboardShortcut("k", modifiers: .command)

                Button("Analyser le presse-papiers JS (IA)") {
                    appState.triggerSmartPasteAnalysis()
                }
                .keyboardShortcut("v", modifiers: [.command, .shift])

                Button("API Judilibre & Assistant IA…") {
                    appState.isIntegrationsSheetOpen = true
                }
            }
            CommandMenu("Onglets") {
                Button("Nouvel onglet") {
                    appState.openNewBlankTab()
                }
                .keyboardShortcut("t", modifiers: .command)

                Button("Fermer l'onglet") {
                    appState.closeActiveTab()
                }
                .keyboardShortcut("w", modifiers: .command)
            }
            CommandMenu("Navigation") {
                Button("Précédent") {
                    appState.goBack()
                }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(!appState.canGoBack)

                Button("Suivant") {
                    appState.goForward()
                }
                .keyboardShortcut("]", modifiers: .command)
                .disabled(!appState.canGoForward)
            }
            CommandMenu("Affichage") {
                Button(appState.showSidebar ? "Replier le sommaire" : "Afficher le sommaire") {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        appState.showSidebar.toggle()
                    }
                }
                .keyboardShortcut("\\", modifiers: .command)

                Button(appState.showVersionsPanel ? "Replier les versions" : "Afficher les versions") {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        appState.showVersionsPanel.toggle()
                    }
                }
                .keyboardShortcut("\\", modifiers: [.command, .shift])
                .disabled(!appState.hasActiveArticle)

                Divider()

                Button("Agrandir le texte") {
                    appState.increaseFontSize()
                }
                .keyboardShortcut("+", modifiers: .command)

                Button("Réduire le texte") {
                    appState.decreaseFontSize()
                }
                .keyboardShortcut("-", modifiers: .command)

                Button("Taille par défaut") {
                    appState.resetFontSize()
                }
                .keyboardShortcut("0", modifiers: .command)

                Divider()

                Button("Agrandir l'interface") {
                    appState.increaseUIScale()
                }
                .keyboardShortcut("+", modifiers: [.command, .option])

                Button("Réduire l'interface") {
                    appState.decreaseUIScale()
                }
                .keyboardShortcut("-", modifiers: [.command, .option])

                Button("Interface à 100 %") {
                    appState.resetUIScale()
                }
                .keyboardShortcut("0", modifiers: [.command, .option])

                Divider()

                Button(appState.isFocusMode ? "Quitter le mode concentré" : "Mode lecture concentrée") {
                    appState.toggleFocusMode()
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])

                if appState.splitArticle != nil {
                    Divider()
                    Button("Fermer la vue côte à côte") {
                        appState.closeSplitView()
                    }
                }
            }
        }
    }

    private var preferredScheme: ColorScheme? {
        switch appState.appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct RootContentView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            TopBarView()
            TabsStripView()

            ZStack {
                HStack(spacing: 0) {
                    if app.showSidebar && app.route != .appHome {
                        SidebarView()
                            .transition(.move(edge: .leading))
                    }

                    mainContentView
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if let splitArt = app.splitArticle {
                        Rectangle()
                            .fill(LegiTheme.border(scheme))
                            .frame(width: 1)
                        SplitArticlePaneView(detail: splitArt)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .transition(.move(edge: .trailing))
                    }

                    if app.showVersionsPanel, let artDetail = app.currentArticle, app.hasActiveArticle {
                        VersionsPanelView(detail: artDetail)
                            .transition(.move(edge: .trailing))
                    }
                }

                // Floating edge reopen handle for Left Sommaire
                if !app.showSidebar && app.route != .appHome {
                    VStack {
                        HStack {
                            Button {
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    app.showSidebar = true
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: app.fsz(10), weight: .bold))
                                    Text("Sommaire")
                                        .font(.system(size: app.fsz(11.5), weight: .semibold))
                                }
                                .padding(.horizontal, 10)
                                .frame(height: app.sz(28))
                                .background(.ultraThinMaterial)
                                .overlay(
                                    RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                        .stroke(LegiTheme.border(scheme), lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .padding(.leading, 8)
                            .padding(.top, 10)
                            Spacer()
                        }
                        Spacer()
                    }
                }

                // Floating edge reopen handle for Right Versions Panel
                if !app.showVersionsPanel, let artDetail = app.currentArticle, app.hasActiveArticle {
                    VStack {
                        HStack {
                            Spacer()
                            Button {
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    app.showVersionsPanel = true
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: app.fsz(10), weight: .bold))
                                    Text("Versions (\(artDetail.versions.count))")
                                        .font(.system(size: app.fsz(11.5), weight: .semibold))
                                }
                                .padding(.horizontal, 10)
                                .frame(height: app.sz(28))
                                .background(.ultraThinMaterial)
                                .overlay(
                                    RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                        .stroke(LegiTheme.border(scheme), lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .padding(.trailing, 8)
                            .padding(.top, 10)
                        }
                        Spacer()
                    }
                }

                // Floating Smart JS Detection Banner (opt-in clipboard watch)
                if let pending = app.pendingSmartAnalysis, !app.isSmartAnalysisSheetOpen {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            SmartJSBannerView(result: pending)
                                .environmentObject(app)
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, app.toastMessage == nil ? 16 : 62)
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // Bottom-right Toast
                if let msg = app.toastMessage {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Text(msg)
                                .font(.system(size: app.fsz(12.5), weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(Color.black.opacity(0.84))
                                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                                .padding(18)
                        }
                    }
                    .transition(.opacity)
                }
            }
        }
        .sheet(isPresented: $app.isDbSheetOpen) {
            DatabaseSheetView()
                .environmentObject(app)
        }
        .sheet(isPresented: $app.isDallozBatchSheetOpen) {
            DallozBatchImportSheetView()
                .environmentObject(app)
        }
        .sheet(isPresented: $app.isSmartAnalysisSheetOpen) {
            SmartJSImportSheetView()
                .environmentObject(app)
        }
        .sheet(isPresented: $app.isIntegrationsSheetOpen) {
            IntegrationsSheetView()
                .environmentObject(app)
        }
        .sheet(isPresented: Binding(
            get: { app.updater.isUpdateSheetOpen },
            set: { app.updater.isUpdateSheetOpen = $0 }
        )) {
            UpdateSheetView(updater: app.updater)
        }
    }

    @ViewBuilder
    private var mainContentView: some View {
        switch app.route {
        case .appHome:
            AppHomeView()
        case .codeHome(let codeId):
            CodeHomeView(codeId: codeId)
        case .section:
            if let sec = app.currentSection {
                SectionView(detail: sec)
            } else {
                CodeHomeView(codeId: app.activeCodeId)
            }
        case .article(_, let notFoundAtDate):
            if let art = app.currentArticle {
                ArticleView(detail: art, notFoundAtDate: notFoundAtDate)
            } else {
                CodeHomeView(codeId: app.activeCodeId)
            }
        case .search:
            if let res = app.currentSearch {
                SearchResultsView(results: res)
            } else {
                CodeHomeView(codeId: app.activeCodeId)
            }
        case .bookmarks:
            BookmarksView()
        case .notes:
            NotesOverviewView()
        }
    }
}
