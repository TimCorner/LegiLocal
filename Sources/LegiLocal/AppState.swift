import SwiftUI
import AppKit
import Combine
import UniformTypeIdentifiers

private struct DilaProgressPayload: Decodable {
    let stage: String
    let percent: Double
    let message: String
}

@MainActor
final class AppState: ObservableObject {
    let db = DatabaseManager()
    let store = UserDataStore()
    let updater = UpdateManager()
    private var updaterCancellable: AnyCancellable?

    // Database info & multi-code selection
    @Published var dbInfo: DatabaseInfo?
    @Published var availableCodes: [CodeItem] = []
    @Published var selectedDilaCodeIds: Set<String> = [LegiCodeID.civil, LegiCodeID.penal] {
        didSet {
            UserDefaults.standard.set(Array(selectedDilaCodeIds), forKey: "legilocal.selectedDilaCodes")
        }
    }

    // Primary navigation & route
    @Published var activeNav: PrimaryNav = .appHome
    @Published var activeCodeId: String = LegiCodeID.civil
    @Published var route: RouteView = .appHome

    // Back / Forward History
    private var navBackStack: [RouteView] = []
    private var navForwardStack: [RouteView] = []
    private var isNavigatingHistory: Bool = false
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false

    // Loaded view data
    @Published var currentSection: SectionDetail?
    @Published var currentArticle: ArticleDetail?
    @Published var currentSearch: SearchResultSet?

    // Split View (côte à côte)
    @Published var splitArticle: ArticleDetail?

    // Reading preferences & Focus Mode
    @Published var uiScale: Double = 1.10 {
        didSet { UserDefaults.standard.set(uiScale, forKey: "legilocal.uiScale") }
    }
    @Published var readingFontSize: Double = 16.0 {
        didSet { UserDefaults.standard.set(readingFontSize, forKey: "legilocal.readingFontSize") }
    }
    @Published var readingFontStyle: ReadingFontStyle = .sans {
        didSet { UserDefaults.standard.set(readingFontStyle.rawValue, forKey: "legilocal.readingFontStyle") }
    }
    @Published var isFocusMode: Bool = false
    private var preFocusSidebar: Bool = true
    private var preFocusVersions: Bool = true

    // Collapsible sidebars (saved across launches)
    @Published var showSidebar: Bool = true {
        didSet { UserDefaults.standard.set(showSidebar, forKey: "legilocal.showSidebar") }
    }
    @Published var showVersionsPanel: Bool = true {
        didSet { UserDefaults.standard.set(showVersionsPanel, forKey: "legilocal.showVersionsPanel") }
    }

    // Appearance
    @Published var appearance: AppAppearance = .system {
        didSet { UserDefaults.standard.set(appearance.rawValue, forKey: "legilocal.appearance") }
    }

    // Sommaire tree state
    @Published var sidebarFilter: String = ""
    @Published var expandedSections: Set<String> = []
    @Published var sectionsCache: [String: [SectionItem]] = [:]
    @Published var activeSectionId: String?

    // Date & History
    @Published var selectedDate: Date = Date()
    @Published var showAbrogated: Bool = true

    // Search state & Popovers
    @Published var searchQuery: String = ""
    @Published var searchCodeScope: String = "ALL"
    @Published var searchStatus: SearchStatusFilter = .all
    @Published var searchInCurrentSectionOnly: Bool = false
    @Published var isSearchPopoverOpen: Bool = false
    @Published var isDatePopoverOpen: Bool = false
    @Published var isDbSheetOpen: Bool = false

    var activeSectionScope: (id: String, title: String)? {
        if case .section = route, let sec = currentSection?.section {
            return (sec.id, sec.titre)
        }
        if case .article = route, let last = currentArticle?.breadcrumb.last {
            return (last.id, last.titre)
        }
        return nil
    }

    // Diff comparator
    @Published var isDiffOpen: Bool = false
    @Published var diffLeftId: String = ""
    @Published var diffRightId: String = ""

    // Tabs
    @Published var tabs: [AppTab] = []
    @Published var activeTabId: String?

    // User Data
    @Published var bookmarks: [BookmarkItem] = []
    @Published var notes: [String: ArticleNote] = [:]
    @Published var highlights: [String: [TextHighlight]] = [:]
    @Published var recentArticles: [RecentArticleItem] = []
    @Published var customQuickAccess: [String: [QuickAccessItem]] = [:]

    // Extra sheets & Dalloz portal URL
    @Published var isDallozBatchSheetOpen: Bool = false
    @Published var isIntegrationsSheetOpen: Bool = false
    @Published var isSmartAnalysisSheetOpen: Bool = false
    @Published var dallozBaseURL: String = "https://www.dalloz.fr" {
        didSet {
            UserDefaults.standard.set(dallozBaseURL, forKey: "legilocal.dallozBaseURL")
        }
    }

    // API Judilibre (Cour de cassation) & Assistant IA configuration
    let judilibreClient = JudilibreClient()
    @Published var judilibreAuthMode: JudilibreAuthMode = .keyId {
        didSet { UserDefaults.standard.set(judilibreAuthMode.rawValue, forKey: "legilocal.judilibreAuthMode") }
    }
    @Published var judilibreEnvironment: JudilibreEnvironment = .production {
        didSet { UserDefaults.standard.set(judilibreEnvironment.rawValue, forKey: "legilocal.judilibreEnv") }
    }
    @Published var judilibreKeyId: String = "" {
        didSet { UserDefaults.standard.set(judilibreKeyId, forKey: "legilocal.judilibreKeyId") }
    }
    @Published var judilibreClientId: String = "" {
        didSet { UserDefaults.standard.set(judilibreClientId, forKey: "legilocal.judilibreClientId") }
    }
    @Published var judilibreClientSecret: String = "" {
        didSet { UserDefaults.standard.set(judilibreClientSecret, forKey: "legilocal.judilibreClientSecret") }
    }
    @Published var geminiApiKey: String = "" {
        didSet { UserDefaults.standard.set(geminiApiKey, forKey: "legilocal.geminiApiKey") }
    }

    // Judilibre cached results & loading state
    @Published var judilibreCache: [String: [JudilibreDecision]] = [:]
    @Published var judilibreLoadingKey: String? = nil
    @Published var judilibreError: String? = nil

    // Smart JS clipboard watch & analysis
    @Published var isSmartClipboardWatchEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(isSmartClipboardWatchEnabled, forKey: "legilocal.smartClipboardWatch")
            updateClipboardWatchTimer()
        }
    }
    @Published var pendingSmartAnalysis: SmartJSAnalysisResult? = nil
    @Published var isSmartAnalysisEnriching: Bool = false
    @Published var isSmartAnalysisRefiningGemini: Bool = false
    @Published var smartAnalysisError: String? = nil
    private var clipboardWatchTimer: Timer?
    private var lastObservedChangeCount: Int = 0
    private var lastSelfCopiedString: String = ""

    // Toast notification
    @Published var toastMessage: String?
    private var toastTask: Task<Void, Never>?

    // DILA Background Import state
    @Published var isDilaImporting: Bool = false
    @Published var dilaImportStage: String = ""
    @Published var dilaImportPercent: Double = 0
    @Published var dilaImportMessage: String = ""
    @Published var dilaImportError: String?
    @Published var dilaImportSucceeded: Bool = false

    private var dilaProcess: Process?
    private var dilaImportCancelled: Bool = false
    private var terminateObserver: NSObjectProtocol?

    var selectedIsoDate: String {
        LegiFormatters.isoString(from: selectedDate)
    }

    var isTodaySelected: Bool {
        selectedIsoDate == LegiFormatters.isoString(from: Date())
    }

    var hasActiveArticle: Bool {
        if case .article = route, currentArticle != nil { return true }
        return false
    }

    init() {
        if UserDefaults.standard.object(forKey: "legilocal.showSidebar") != nil {
            self.showSidebar = UserDefaults.standard.bool(forKey: "legilocal.showSidebar")
        }
        if UserDefaults.standard.object(forKey: "legilocal.showVersionsPanel") != nil {
            self.showVersionsPanel = UserDefaults.standard.bool(forKey: "legilocal.showVersionsPanel")
        }
        if let rawApp = UserDefaults.standard.string(forKey: "legilocal.appearance"),
           let parsed = AppAppearance(rawValue: rawApp) {
            self.appearance = parsed
        }
        if UserDefaults.standard.object(forKey: "legilocal.uiScale") != nil {
            let sc = UserDefaults.standard.double(forKey: "legilocal.uiScale")
            self.uiScale = max(0.90, min(1.40, (sc * 100).rounded() / 100))
        }
        if UserDefaults.standard.object(forKey: "legilocal.readingFontSize") != nil {
            let fs = UserDefaults.standard.double(forKey: "legilocal.readingFontSize")
            self.readingFontSize = max(13, min(22, fs))
        }
        if let rawFont = UserDefaults.standard.string(forKey: "legilocal.readingFontStyle"),
           let parsedFont = ReadingFontStyle(rawValue: rawFont) {
            self.readingFontStyle = parsedFont
        }
        if let savedCodes = UserDefaults.standard.array(forKey: "legilocal.selectedDilaCodes") as? [String], !savedCodes.isEmpty {
            self.selectedDilaCodeIds = Set(savedCodes)
        }
        if let savedDalloz = UserDefaults.standard.string(forKey: "legilocal.dallozBaseURL"),
           !savedDalloz.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.dallozBaseURL = savedDalloz
        }
        if let rawMode = UserDefaults.standard.string(forKey: "legilocal.judilibreAuthMode"),
           let mode = JudilibreAuthMode(rawValue: rawMode) {
            self.judilibreAuthMode = mode
        }
        if let rawEnv = UserDefaults.standard.string(forKey: "legilocal.judilibreEnv"),
           let env = JudilibreEnvironment(rawValue: rawEnv) {
            self.judilibreEnvironment = env
        }
        self.judilibreKeyId = UserDefaults.standard.string(forKey: "legilocal.judilibreKeyId") ?? ""
        self.judilibreClientId = UserDefaults.standard.string(forKey: "legilocal.judilibreClientId") ?? ""
        self.judilibreClientSecret = UserDefaults.standard.string(forKey: "legilocal.judilibreClientSecret") ?? ""
        self.geminiApiKey = UserDefaults.standard.string(forKey: "legilocal.geminiApiKey") ?? ""
        self.isSmartClipboardWatchEnabled = UserDefaults.standard.bool(forKey: "legilocal.smartClipboardWatch")

        self.bookmarks = store.loadBookmarks()
        self.notes = store.loadNotes()
        self.highlights = store.loadHighlights()
        self.recentArticles = store.loadRecents()
        self.customQuickAccess = store.loadQuickAccess()
        self.judilibreCache = store.loadJudilibreCache()
        self.lastObservedChangeCount = NSPasteboard.general.changeCount
        if self.isSmartClipboardWatchEnabled {
            updateClipboardWatchTimer()
        }

        openBestDatabase()
        refreshSommaire(codeId: LegiCodeID.civil)

        let initialTab = AppTab(
            id: UUID().uuidString,
            key: "appHome",
            title: "Accueil",
            route: .appHome
        )
        self.tabs = [initialTab]
        self.activeTabId = initialTab.id

        self.terminateObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.dilaProcess?.terminate()
                self?.clipboardWatchTimer?.invalidate()
            }
        }

        self.updaterCancellable = self.updater.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }

        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            self?.updater.checkForUpdates(manual: false)
        }
    }

    static var isCommandClick: Bool {
        NSEvent.modifierFlags.contains(.command)
    }

    // MARK: - Database resolution

    func openBestDatabase() {
        let fm = FileManager.default
        var candidates: [String] = [store.userDbURL.path]

        if let resPath = Bundle.main.path(forResource: "codes", ofType: "sqlite") {
            candidates.append(resPath)
        }
        let cwd = fm.currentDirectoryPath
        candidates.append((cwd as NSString).appendingPathComponent("Resources/codes.sqlite"))
        candidates.append((cwd as NSString).appendingPathComponent("data/codes.sqlite"))

        // Also check next to the executable (for `swift run`)
        let execDir = (Bundle.main.bundlePath as NSString).deletingLastPathComponent
        candidates.append((execDir as NSString).appendingPathComponent("Resources/codes.sqlite"))

        for path in candidates {
            if fm.fileExists(atPath: path), db.open(path: path) {
                self.dbInfo = db.getDatabaseInfo()
                self.availableCodes = db.getCodes()
                return
            }
        }
    }

    func reloadDatabaseFrom(url: URL) {
        let fm = FileManager.default
        do {
            if fm.fileExists(atPath: store.userDbURL.path) {
                try fm.removeItem(at: store.userDbURL)
            }
            try fm.copyItem(at: url, to: store.userDbURL)
            if db.open(path: store.userDbURL.path) {
                self.dbInfo = db.getDatabaseInfo()
                self.availableCodes = db.getCodes()
                self.sectionsCache.removeAll()
                self.expandedSections.removeAll()
                refreshSommaire(codeId: activeCodeId)
                goHome(codeId: activeCodeId)
                showToast("Base SQLite chargée avec succès.")
            }
        } catch {
            showToast("Erreur chargement base : \(error.localizedDescription)")
        }
    }

    // MARK: - Toast

    func showToast(_ message: String) {
        toastTask?.cancel()
        toastMessage = message
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if !Task.isCancelled {
                toastMessage = nil
            }
        }
    }

    // MARK: - Sommaire Tree

    func refreshSommaire(codeId: String) {
        activeCodeId = codeId
        sectionsCache.removeAll()
        let roots = db.getSections(codeId: codeId, parentId: codeId, date: selectedIsoDate, showAbrogated: showAbrogated)
        sectionsCache[codeId] = roots
    }

    func toggleTreeSection(_ sectionId: String) {
        if expandedSections.contains(sectionId) {
            expandedSections.remove(sectionId)
        } else {
            expandedSections.insert(sectionId)
            if sectionsCache[sectionId] == nil {
                sectionsCache[sectionId] = db.getSections(
                    codeId: activeCodeId,
                    parentId: sectionId,
                    date: selectedIsoDate,
                    showAbrogated: showAbrogated
                )
            }
        }
    }

    func childSections(of parentId: String) -> [SectionItem] {
        sectionsCache[parentId] ?? []
    }

    func fetchCodeSections(codeId: String, parentId: String) -> [SectionItem] {
        db.getSections(codeId: codeId, parentId: parentId, date: selectedIsoDate, showAbrogated: showAbrogated)
    }

    func fetchSectionArticles(sectionId: String) -> [ArticleItem] {
        db.getSectionArticles(sectionId: sectionId, date: selectedIsoDate, showAbrogated: showAbrogated)
    }

    // MARK: - Navigation & Tabs

    func selectPrimaryNav(_ nav: PrimaryNav, inNewTab: Bool = false) {
        activeNav = nav
        switch nav {
        case .appHome:
            goAppHome(inNewTab: inNewTab)
        case .codeCivil:
            refreshSommaire(codeId: LegiCodeID.civil)
            goHome(codeId: LegiCodeID.civil, inNewTab: true)
        case .codePenal:
            refreshSommaire(codeId: LegiCodeID.penal)
            goHome(codeId: LegiCodeID.penal, inNewTab: true)
        case .otherCode(let cid):
            refreshSommaire(codeId: cid)
            goHome(codeId: cid, inNewTab: true)
        case .bookmarks:
            recordRouteTransition(to: .bookmarks)
            currentArticle = nil
            route = .bookmarks
            updateOrCreateTab(key: "bookmarks", title: "★ Favoris", route: .bookmarks, inNewTab: inNewTab)
        case .notes:
            recordRouteTransition(to: .notes)
            currentArticle = nil
            route = .notes
            updateOrCreateTab(key: "notes", title: "Mes notes", route: .notes, inNewTab: inNewTab)
        }
    }

    func goAppHome(skipTab: Bool = false, inNewTab: Bool = false) {
        let targetRoute = RouteView.appHome
        recordRouteTransition(to: targetRoute)
        activeNav = .appHome
        activeSectionId = nil
        currentArticle = nil
        currentSection = nil
        isDiffOpen = false
        route = targetRoute

        if !skipTab {
            updateOrCreateTab(key: "appHome", title: "Accueil", route: targetRoute, inNewTab: inNewTab)
        }
    }

    func openCode(id: String, inNewTab: Bool = true) {
        refreshSommaire(codeId: id)
        goHome(codeId: id, inNewTab: inNewTab)
    }

    func goHome(codeId: String, skipTab: Bool = false, inNewTab: Bool = false) {
        let targetRoute = RouteView.codeHome(codeId)
        recordRouteTransition(to: targetRoute)
        activeCodeId = codeId
        activeNav = PrimaryNav.forCodeId(codeId)
        activeSectionId = nil
        currentArticle = nil
        currentSection = nil
        route = targetRoute

        if !skipTab {
            let label = availableCodes.first(where: { $0.id == codeId })?.titre
                ?? (codeId == LegiCodeID.penal ? "Code pénal" : "Code civil")
            updateOrCreateTab(key: "home:\(codeId)", title: label, route: targetRoute, inNewTab: inNewTab)
        }
    }

    func openSection(codeId: String, sectionId: String, skipTab: Bool = false, inNewTab: Bool = false) {
        guard let detail = db.getSectionDetail(codeId: codeId, sectionId: sectionId, date: selectedIsoDate, showAbrogated: showAbrogated) else {
            return
        }
        if activeCodeId != codeId {
            refreshSommaire(codeId: codeId)
        }
        let targetRoute = RouteView.section(codeId: codeId, sectionId: sectionId)
        recordRouteTransition(to: targetRoute)
        activeNav = PrimaryNav.forCodeId(codeId)
        activeSectionId = sectionId
        currentSection = detail
        currentArticle = nil
        route = targetRoute

        if !skipTab {
            let shortTitle = String(detail.section.titre.prefix(28))
            updateOrCreateTab(key: "section:\(sectionId)", title: shortTitle, route: targetRoute, inNewTab: inNewTab)
        }
    }

    func openArticleByNum(codeId: String, num: String, forceNewTab: Bool = false) {
        guard let detail = db.getArticleByNum(codeId: codeId, num: num, date: selectedIsoDate) else {
            showToast("Article \(num) introuvable.")
            return
        }
        presentArticle(detail, notFoundAtDate: nil, skipTab: false, forceNewTab: forceNewTab)
    }

    func openArticle(id: String, notFoundAtDate: String? = nil, skipTab: Bool = false, forceNewTab: Bool = false) {
        guard let detail = db.getArticleDetail(id: id, date: selectedIsoDate) else {
            showToast("Article introuvable.")
            return
        }
        presentArticle(detail, notFoundAtDate: notFoundAtDate, skipTab: skipTab, forceNewTab: forceNewTab)
    }

    private func presentArticle(_ detail: ArticleDetail, notFoundAtDate: String?, skipTab: Bool, forceNewTab: Bool) {
        if activeCodeId != detail.article.codeId {
            refreshSommaire(codeId: detail.article.codeId)
        }
        let targetRoute = RouteView.article(articleId: detail.article.id, notFoundAtDate: notFoundAtDate)
        recordRouteTransition(to: targetRoute)
        activeNav = PrimaryNav.forCodeId(detail.article.codeId)
        activeSectionId = detail.article.sectionId
        currentArticle = detail
        isDiffOpen = false
        route = targetRoute
        recordRecentArticle(detail)

        let key = "article:\(detail.article.codeId):\(detail.article.numNorm)"
        let title = "Art. \(detail.article.num) (\(detail.code.titreCourt))"
        if !skipTab {
            updateOrCreateTab(key: key, title: title, route: targetRoute, inNewTab: forceNewTab)
        } else if let idx = tabs.firstIndex(where: { $0.id == activeTabId }) {
            tabs[idx].key = key
            tabs[idx].title = title
            tabs[idx].route = targetRoute
        }
    }

    // MARK: - Navigation History (⌘[ / ⌘]) & Recents

    private func recordRouteTransition(to newRoute: RouteView) {
        guard !isNavigatingHistory, route != newRoute else { return }
        navBackStack.append(route)
        if navBackStack.count > 60 { navBackStack.removeFirst() }
        navForwardStack.removeAll()
        canGoBack = !navBackStack.isEmpty
        canGoForward = !navForwardStack.isEmpty
    }

    func goBack() {
        guard let prev = navBackStack.popLast() else { return }
        navForwardStack.append(route)
        isNavigatingHistory = true
        navigateToRoute(prev)
        isNavigatingHistory = false
        canGoBack = !navBackStack.isEmpty
        canGoForward = !navForwardStack.isEmpty
    }

    func goForward() {
        guard let next = navForwardStack.popLast() else { return }
        navBackStack.append(route)
        isNavigatingHistory = true
        navigateToRoute(next)
        isNavigatingHistory = false
        canGoBack = !navBackStack.isEmpty
        canGoForward = !navForwardStack.isEmpty
    }

    private func navigateToRoute(_ target: RouteView) {
        switch target {
        case .appHome:
            goAppHome(skipTab: true)
        case .codeHome(let cid):
            goHome(codeId: cid, skipTab: true)
        case .section(let cid, let sid):
            openSection(codeId: cid, sectionId: sid, skipTab: true)
        case .article(let aid, let nf):
            openArticle(id: aid, notFoundAtDate: nf, skipTab: true)
        case .search(let q):
            searchQuery = q
            runSearch(skipTab: true)
        case .bookmarks:
            activeNav = .bookmarks
            currentArticle = nil
            route = .bookmarks
        case .notes:
            activeNav = .notes
            currentArticle = nil
            route = .notes
        }
    }

    private func recordRecentArticle(_ detail: ArticleDetail) {
        let art = detail.article
        let item = RecentArticleItem(
            articleId: art.id,
            codeId: art.codeId,
            codeTitre: detail.code.titre,
            codeCourt: detail.code.titreCourt,
            num: art.num,
            etat: art.etat,
            visitedAt: ISO8601DateFormatter().string(from: Date())
        )
        recentArticles.removeAll { $0.codeId == art.codeId && $0.num == art.num }
        recentArticles.insert(item, at: 0)
        if recentArticles.count > 20 {
            recentArticles = Array(recentArticles.prefix(20))
        }
        store.saveRecents(recentArticles)
    }

    // MARK: - Split View (côte à côte)

    func openInSplitView(articleId: String) {
        guard let detail = db.getArticleDetail(id: articleId, date: selectedIsoDate) else {
            showToast("Article introuvable.")
            return
        }
        withAnimation(.easeInOut(duration: 0.18)) {
            showVersionsPanel = false
            splitArticle = detail
        }
    }

    func openInSplitView(codeId: String, num: String) {
        guard let detail = db.getArticleByNum(codeId: codeId, num: num, date: selectedIsoDate) else {
            showToast("Article \(num) introuvable.")
            return
        }
        withAnimation(.easeInOut(duration: 0.18)) {
            showVersionsPanel = false
            splitArticle = detail
        }
    }

    func swapSplitWithMain() {
        guard let split = splitArticle, let main = currentArticle else { return }
        withAnimation(.easeInOut(duration: 0.18)) {
            splitArticle = main
            presentArticle(split, notFoundAtDate: nil, skipTab: true, forceNewTab: false)
        }
    }

    func closeSplitView() {
        withAnimation(.easeInOut(duration: 0.18)) {
            splitArticle = nil
        }
    }

    // MARK: - Reading Preferences & UI Scale

    var uiScalePercent: Int {
        Int((uiScale * 100).rounded())
    }

    var readingFontDesign: Font.Design {
        readingFontStyle == .serif ? .serif : .default
    }

    var homeTextMultiplier: CGFloat {
        CGFloat(uiScale * (1.0 + (readingFontSize - 16.0) / 32.0))
    }

    func fsz(_ base: CGFloat) -> CGFloat {
        base * CGFloat(uiScale)
    }

    func sz(_ base: CGFloat) -> CGFloat {
        (base * CGFloat(uiScale)).rounded(.toNearestOrAwayFromZero)
    }

    func homeFont(_ base: CGFloat, weight: Font.Weight = .regular, editorial: Bool = false) -> Font {
        if editorial {
            return .system(size: base * homeTextMultiplier, weight: weight, design: readingFontDesign)
        }
        return .system(size: fsz(base), weight: weight)
    }

    func increaseUIScale() {
        uiScale = min(1.40, ((uiScale + 0.05) * 100).rounded() / 100)
    }

    func decreaseUIScale() {
        uiScale = max(0.90, ((uiScale - 0.05) * 100).rounded() / 100)
    }

    func setUIScale(_ value: Double) {
        uiScale = max(0.90, min(1.40, (value * 100).rounded() / 100))
    }

    func resetUIScale() {
        uiScale = 1.00
    }

    func resetReadingPreferences() {
        uiScale = 1.10
        readingFontSize = 16
        readingFontStyle = .sans
    }

    func increaseFontSize() {
        readingFontSize = min(22, readingFontSize + 1)
    }

    func decreaseFontSize() {
        readingFontSize = max(13, readingFontSize - 1)
    }

    func resetFontSize() {
        readingFontSize = 16
    }

    func toggleFocusMode() {
        withAnimation(.easeInOut(duration: 0.18)) {
            if isFocusMode {
                isFocusMode = false
                showSidebar = preFocusSidebar
                showVersionsPanel = preFocusVersions
            } else {
                preFocusSidebar = showSidebar
                preFocusVersions = showVersionsPanel
                isFocusMode = true
                showSidebar = false
                showVersionsPanel = false
            }
        }
    }

    func openArticleReference(num: String, targetCodeId: String?, fallbackCodeId: String, forceNewTab: Bool = false) {
        let resolvedCode = targetCodeId ?? fallbackCodeId
        if let target = targetCodeId,
           !availableCodes.isEmpty,
           !availableCodes.contains(where: { $0.id == target }) {
            let label = ArticleFiliation.codeTitle(for: target)
            showToast("Le \(label) n'est pas encore importé dans votre base locale.")
            return
        }
        openArticleByNum(codeId: resolvedCode, num: num, forceNewTab: forceNewTab)
    }

    func runSearch(skipTab: Bool = false, inNewTab: Bool = false, overrideIgnoreSection: Bool = false) {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isSearchPopoverOpen = false

        let scope = (!overrideIgnoreSection && searchInCurrentSectionOnly) ? activeSectionScope : nil
        let effectiveCodeScope = scope != nil ? activeCodeId : searchCodeScope
        let results = db.search(
            query: q,
            codeId: effectiveCodeScope,
            status: searchStatus,
            date: selectedIsoDate,
            sectionId: scope?.id,
            sectionTitle: scope?.title
        )
        currentSearch = results
        currentArticle = nil
        let targetRoute = RouteView.search(query: q)
        route = targetRoute

        if !skipTab {
            updateOrCreateTab(key: "search:\(q):\(effectiveCodeScope):\(searchStatus.rawValue):\(scope?.id ?? "")", title: "🔍 \(q.prefix(18))", route: targetRoute, inNewTab: inNewTab)
        }
    }

    // MARK: - Date Travel

    func applyDate(_ newDate: Date, closePopover: Bool = true) {
        selectedDate = newDate
        if closePopover {
            isDatePopoverOpen = false
        }
        refreshSommaire(codeId: activeCodeId)

        switch route {
        case .article(let artId, _):
            if let res = db.getArticleAtDate(articleId: artId, date: selectedIsoDate) {
                presentArticle(res.detail, notFoundAtDate: res.foundAtDate ? nil : selectedIsoDate, skipTab: true, forceNewTab: false)
            }
        case .section(let cId, let sId):
            openSection(codeId: cId, sectionId: sId, skipTab: true)
        default:
            break
        }
    }

    func applyIsoDate(_ iso: String) {
        if let d = LegiFormatters.date(fromIso: iso) {
            applyDate(d)
        }
    }

    // MARK: - Diff

    func toggleDiff(compareWithVersionId: String? = nil) {
        guard let art = currentArticle, art.versions.count > 1 else { return }
        if let targetId = compareWithVersionId {
            isDiffOpen = true
            diffLeftId = targetId
            diffRightId = art.article.id
            return
        }
        isDiffOpen.toggle()
        if isDiffOpen {
            let curIdx = art.versions.firstIndex(where: { $0.id == art.article.id }) ?? 0
            let otherIdx = curIdx + 1 < art.versions.count ? curIdx + 1 : max(0, curIdx - 1)
            diffLeftId = art.versions[otherIdx].id
            diffRightId = art.article.id
        }
    }

    // MARK: - Tabs

    private func updateOrCreateTab(key: String, title: String, route: RouteView, inNewTab: Bool = false) {
        if !inNewTab, let activeId = activeTabId, let idx = tabs.firstIndex(where: { $0.id == activeId }) {
            tabs[idx].key = key
            tabs[idx].title = title
            tabs[idx].route = route
        } else {
            let newTab = AppTab(id: UUID().uuidString, key: key, title: title, route: route)
            tabs.append(newTab)
            if tabs.count > 12 { tabs.removeFirst() }
            activeTabId = newTab.id
        }
    }

    func openNewBlankTab() {
        goHome(codeId: activeCodeId, inNewTab: true)
    }

    func activateTab(_ tab: AppTab) {
        activeTabId = tab.id
        switch tab.route {
        case .appHome:
            goAppHome(skipTab: true)
        case .article(let artId, let nf):
            openArticle(id: artId, notFoundAtDate: nf, skipTab: true)
        case .section(let cId, let sId):
            openSection(codeId: cId, sectionId: sId, skipTab: true)
        case .search(let q):
            searchQuery = q
            runSearch(skipTab: true)
        case .bookmarks:
            activeNav = .bookmarks
            currentArticle = nil
            route = .bookmarks
        case .notes:
            activeNav = .notes
            currentArticle = nil
            route = .notes
        case .codeHome(let cId):
            goHome(codeId: cId, skipTab: true)
        }
    }

    func closeTab(_ tab: AppTab) {
        guard let idx = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        if tabs.count <= 1 {
            goAppHome()
            return
        }
        tabs.remove(at: idx)
        if activeTabId == tab.id {
            let next = tabs[min(idx, tabs.count - 1)]
            activateTab(next)
        }
    }

    func closeActiveTab() {
        if tabs.count > 1, let activeId = activeTabId, let tab = tabs.first(where: { $0.id == activeId }) {
            closeTab(tab)
        } else {
            NSApp.keyWindow?.close()
        }
    }

    func closeOtherTabs(except keep: AppTab) {
        tabs = [keep]
        activateTab(keep)
    }

    // MARK: - Bookmarks & Notes

    func isBookmarked(_ articleId: String) -> Bool {
        bookmarks.contains(where: { $0.articleId == articleId })
    }

    func toggleBookmark(for detail: ArticleDetail) {
        let art = detail.article
        if let idx = bookmarks.firstIndex(where: { $0.articleId == art.id }) {
            bookmarks.remove(at: idx)
            showToast("Retiré des favoris.")
        } else {
            let item = BookmarkItem(
                articleId: art.id,
                codeId: art.codeId,
                codeTitre: detail.code.titre,
                num: art.num,
                etat: art.etat,
                dateDebut: art.dateDebut,
                dateFin: art.dateFin,
                updatedAt: ISO8601DateFormatter().string(from: Date())
            )
            bookmarks.insert(item, at: 0)
            showToast("Ajouté aux favoris.")
        }
        store.saveBookmarks(bookmarks)
    }

    func noteKey(codeId: String, numNorm: String) -> String {
        "\(codeId):\(numNorm.lowercased().trimmingCharacters(in: .whitespaces))"
    }

    func hasNote(codeId: String, num: String) -> Bool {
        let key = noteKey(codeId: codeId, numNorm: DatabaseManager.normalizeNum(num))
        return notes[key] != nil
    }

    func noteFor(detail: ArticleDetail) -> ArticleNote {
        let key = noteKey(codeId: detail.article.codeId, numNorm: detail.article.numNorm)
        if let existing = notes[key] { return existing }
        return ArticleNote(
            noteKey: key,
            articleId: detail.article.id,
            codeId: detail.article.codeId,
            codeTitre: detail.code.titre,
            num: detail.article.num,
            paperRef: "",
            content: "",
            jurisprudences: [],
            updatedAt: ISO8601DateFormatter().string(from: Date())
        )
    }

    func saveNote(_ note: ArticleNote) {
        var updated = note
        updated.updatedAt = ISO8601DateFormatter().string(from: Date())
        let hasContent = !updated.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !updated.paperRef.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !updated.jurisprudences.isEmpty
            || !updated.tags.isEmpty

        if hasContent {
            notes[updated.noteKey] = updated
        } else {
            notes.removeValue(forKey: updated.noteKey)
        }
        store.saveNotes(notes)
    }

    // MARK: - Collections / Tags

    var allTags: [String] {
        var set = Set<String>()
        for n in notes.values { set.formUnion(n.tags) }
        for b in bookmarks { set.formUnion(b.tags) }
        return set.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    func toggleTag(_ tag: String, forBookmarkId articleId: String) {
        let clean = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let idx = bookmarks.firstIndex(where: { $0.articleId == articleId }) else { return }
        if bookmarks[idx].tags.contains(where: { $0.caseInsensitiveCompare(clean) == .orderedSame }) {
            bookmarks[idx].tags.removeAll { $0.caseInsensitiveCompare(clean) == .orderedSame }
        } else {
            bookmarks[idx].tags.append(clean)
        }
        store.saveBookmarks(bookmarks)
    }

    // MARK: - Customizable Quick Access (strictly per code)

    func suggestArticles(query: String, preferredCodeId: String, restrictToCodeId: String? = nil) -> [ArticleSuggestion] {
        db.suggestArticles(query: query, preferredCodeId: preferredCodeId, restrictToCodeId: restrictToCodeId, date: selectedIsoDate, limit: 8)
    }

    func quickAccessItems(for codeId: String) -> [QuickAccessItem] {
        let raw = customQuickAccess[codeId] ?? defaultQuickAccessByCode[codeId] ?? []
        return raw.filter { ($0.targetCodeId ?? codeId) == codeId }
    }

    @discardableResult
    func addQuickAccessItem(
        codeId: String,
        num: String,
        subtitle: String,
        targetCodeId: String? = nil,
        targetCodeCourt: String? = nil,
        articleId: String? = nil
    ) -> Bool {
        if let target = targetCodeId, target != codeId {
            showToast("Seuls les articles de ce code peuvent être épinglés ici.")
            return false
        }

        let rawInput = num
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "^art(?:icle)?\\.?\\s*", with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawInput.isEmpty else { return false }

        var resolvedNum = rawInput
        var resolvedTargetCode = codeId
        var resolvedCourt = targetCodeCourt
        var resolvedArticleId = articleId
        var resolvedSubtitle = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)

        // Si l'utilisateur valide sans avoir cliqué une suggestion, on résout strictement dans ce code
        if resolvedArticleId == nil {
            let matches = db.suggestArticles(query: rawInput, preferredCodeId: codeId, restrictToCodeId: codeId, date: selectedIsoDate, limit: 1)
            guard let best = matches.first else {
                showToast("Aucun article « \(rawInput) » trouvé dans ce code.")
                return false
            }
            resolvedNum = best.num
            resolvedTargetCode = best.codeId
            resolvedCourt = best.codeCourt
            resolvedArticleId = best.id
            if resolvedSubtitle.isEmpty {
                resolvedSubtitle = best.preview
            }
        }

        if resolvedSubtitle.isEmpty {
            resolvedSubtitle = "Article \(resolvedNum)"
        }

        var list = quickAccessItems(for: codeId)
        if let idx = list.firstIndex(where: {
            DatabaseManager.normalizeNum($0.num) == DatabaseManager.normalizeNum(resolvedNum)
        }) {
            list[idx].num = resolvedNum
            list[idx].subtitle = resolvedSubtitle
            list[idx].targetCodeId = resolvedTargetCode
            list[idx].targetCodeCourt = resolvedCourt
            list[idx].articleId = resolvedArticleId
        } else {
            list.append(QuickAccessItem(
                num: resolvedNum,
                subtitle: resolvedSubtitle,
                targetCodeId: resolvedTargetCode,
                targetCodeCourt: resolvedCourt,
                articleId: resolvedArticleId
            ))
        }
        customQuickAccess[codeId] = list
        store.saveQuickAccess(customQuickAccess)
        let courtLabel = resolvedCourt.map { " (\($0))" } ?? ""
        showToast("Article \(resolvedNum)\(courtLabel) ajouté à l'accès rapide.")
        return true
    }

    func openQuickAccessItem(_ item: QuickAccessItem, fallbackCodeId: String, forceNewTab: Bool = false) {
        let targetCode = item.targetCodeId ?? fallbackCodeId
        if let detail = db.getArticleByNum(codeId: targetCode, num: item.num, date: selectedIsoDate) {
            presentArticle(detail, notFoundAtDate: nil, skipTab: false, forceNewTab: forceNewTab)
            return
        }
        if let aid = item.articleId, let detail = db.getArticleDetail(id: aid, date: selectedIsoDate) {
            presentArticle(detail, notFoundAtDate: nil, skipTab: false, forceNewTab: forceNewTab)
            return
        }
        showToast("Article \(item.num) introuvable dans les codes activés.")
    }

    func openQuickAccessInSplit(_ item: QuickAccessItem, fallbackCodeId: String) {
        let targetCode = item.targetCodeId ?? fallbackCodeId
        if let detail = db.getArticleByNum(codeId: targetCode, num: item.num, date: selectedIsoDate) {
            withAnimation(.easeInOut(duration: 0.18)) {
                showVersionsPanel = false
                splitArticle = detail
            }
            return
        }
        if let aid = item.articleId, let detail = db.getArticleDetail(id: aid, date: selectedIsoDate) {
            withAnimation(.easeInOut(duration: 0.18)) {
                showVersionsPanel = false
                splitArticle = detail
            }
            return
        }
        showToast("Article \(item.num) introuvable.")
    }

    func removeQuickAccessItem(codeId: String, id: UUID) {
        var list = quickAccessItems(for: codeId)
        list.removeAll { $0.id == id }
        customQuickAccess[codeId] = list
        store.saveQuickAccess(customQuickAccess)
    }

    func resetQuickAccess(for codeId: String) {
        customQuickAccess.removeValue(forKey: codeId)
        store.saveQuickAccess(customQuickAccess)
        showToast("Accès rapide réinitialisé par défaut.")
    }

    // MARK: - Formatted Legal Citation

    func formattedCitation(for detail: ArticleDetail, includeText: Bool) -> String {
        let art = detail.article
        let validity = LegiFormatters.formatValidity(etat: art.etat, debut: art.dateDebut, fin: art.dateFin)
        let short = "\(detail.code.titreCourt), art. \(art.num)\(validity.isEmpty ? "" : " (\(validity.lowercased()))")"
        if includeText {
            return "\(short) :\n« \(art.textePlain) »"
        }
        return short
    }

    // MARK: - Dalloz Jurisprudence Import

    func openOnDalloz(detail: ArticleDetail) {
        guard let url = ExternalLegalLinks.dallozURL(codeId: detail.article.codeId, baseURL: dallozBaseURL) else {
            showToast("URL Dalloz invalide. Vérifiez le portail configuré.")
            return
        }
        let searchTerm = "art. \(detail.article.num)"
        lastSelfCopiedString = searchTerm
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(searchTerm, forType: .string)
        lastObservedChangeCount = NSPasteboard.general.changeCount
        NSWorkspace.shared.open(url)
        showToast("Ouvert sur Dalloz (« \(searchTerm) » copié pour ⌘F).")
    }

    @discardableResult
    func importDallozFromClipboard(into detail: ArticleDetail) -> Int {
        guard let raw = NSPasteboard.general.string(forType: .string),
              !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            showToast("Le presse-papiers est vide. Copiez d'abord des arrêts depuis Dalloz.")
            return 0
        }
        let parsed = DallozParser.parseJurisprudences(from: raw)
        guard !parsed.isEmpty else {
            showToast("Aucune jurisprudence reconnue dans le presse-papiers.")
            return 0
        }
        var note = noteFor(detail: detail)
        let existingKeys = Set(note.jurisprudences.map { "\($0.ref.lowercased())|\($0.summary.prefix(60).lowercased())" })
        var added = 0
        for entry in parsed {
            let k = "\(entry.ref.lowercased())|\(entry.summary.prefix(60).lowercased())"
            if !existingKeys.contains(k) {
                note.jurisprudences.append(entry)
                added += 1
            }
        }
        if added > 0 {
            saveNote(note)
            showToast("\(added) jurisprudence(s) Dalloz importée(s) !")
        } else {
            showToast("Ces arrêts sont déjà enregistrés pour cet article.")
        }
        return added
    }

    @discardableResult
    func importDallozBatch(rawText: String, codeId: String) -> (articlesCount: Int, entriesCount: Int) {
        let buckets = DallozParser.parseBatchByArticle(from: rawText)
        guard !buckets.isEmpty else { return (0, 0) }
        let codeItem = db.getCode(id: codeId)
        var totalEntries = 0
        var touchedArticles = Set<String>()

        for (artNum, entries) in buckets {
            let norm = DatabaseManager.normalizeNum(artNum)
            let key = noteKey(codeId: codeId, numNorm: norm)
            var note = notes[key] ?? ArticleNote(
                noteKey: key,
                articleId: db.getArticleByNum(codeId: codeId, num: artNum, date: selectedIsoDate)?.article.id ?? "",
                codeId: codeId,
                codeTitre: codeItem.titre,
                num: artNum,
                paperRef: "",
                content: "",
                jurisprudences: [],
                tags: ["Dalloz"],
                updatedAt: ISO8601DateFormatter().string(from: Date())
            )
            let existingKeys = Set(note.jurisprudences.map { "\($0.ref.lowercased())|\($0.summary.prefix(60).lowercased())" })
            var addedForArt = 0
            for entry in entries {
                let k = "\(entry.ref.lowercased())|\(entry.summary.prefix(60).lowercased())"
                if !existingKeys.contains(k) {
                    note.jurisprudences.append(entry)
                    addedForArt += 1
                }
            }
            if addedForArt > 0 {
                if !note.tags.contains(where: { $0.caseInsensitiveCompare("Dalloz") == .orderedSame }) {
                    note.tags.append("Dalloz")
                }
                saveNote(note)
                totalEntries += addedForArt
                touchedArticles.insert(key)
            }
        }
        if totalEntries > 0 {
            showToast("Import Dalloz : \(totalEntries) arrêt(s) sur \(touchedArticles.count) article(s).")
        }
        return (touchedArticles.count, totalEntries)
    }

    // MARK: - PDF Export & JSON Backup

    func exportArticlePDF(detail: ArticleDetail) {
        let panel = NSSavePanel()
        panel.title = "Exporter la fiche article en PDF"
        let safeNum = detail.article.num.replacingOccurrences(of: "/", with: "-")
        panel.nameFieldStringValue = "LegiLocal_\(detail.code.titreCourt.replacingOccurrences(of: " ", with: ""))_Art_\(safeNum).pdf"
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let note = notes[noteKey(codeId: detail.article.codeId, numNorm: detail.article.numNorm)]
                try PDFExporter.exportArticlePDF(
                    detail: detail,
                    note: note,
                    highlights: highlightsFor(articleId: detail.article.id),
                    to: url
                )
                showToast("Fiche PDF exportée.")
            } catch {
                showToast("Erreur PDF : \(error.localizedDescription)")
            }
        }
    }

    func exportNotesPDF(title: String, items: [ArticleNote]) {
        guard !items.isEmpty else {
            showToast("Aucune note à exporter en PDF.")
            return
        }
        let panel = NSSavePanel()
        panel.title = "Exporter en fiche de révision PDF"
        let safeTitle = title.replacingOccurrences(of: " ", with: "_").replacingOccurrences(of: "/", with: "-")
        panel.nameFieldStringValue = "LegiLocal_\(safeTitle)_\(selectedIsoDate).pdf"
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try PDFExporter.exportCollectionPDF(title: title, notes: items, to: url)
                showToast("PDF exporté (\(items.count) article(s)).")
            } catch {
                showToast("Erreur PDF : \(error.localizedDescription)")
            }
        }
    }

    func exportUserDataBackup() {
        guard let data = store.exportBackupData(notes: notes, bookmarks: bookmarks, highlights: highlights) else {
            showToast("Erreur lors de la préparation de la sauvegarde.")
            return
        }
        let panel = NSSavePanel()
        panel.title = "Sauvegarder mes données LégiLocal (JSON)"
        panel.nameFieldStringValue = "LegiLocal_Sauvegarde_\(selectedIsoDate).json"
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try data.write(to: url, options: .atomic)
                showToast("Sauvegarde exportée (\(notes.count) notes, \(bookmarks.count) favoris).")
            } catch {
                showToast("Erreur sauvegarde : \(error.localizedDescription)")
            }
        }
    }

    func importUserDataBackup() {
        let panel = NSOpenPanel()
        panel.title = "Restaurer une sauvegarde LégiLocal (.json)"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try Data(contentsOf: url)
                guard let backup = store.decodeBackupData(data) else {
                    showToast("Fichier de sauvegarde invalide.")
                    return
                }
                for (k, v) in backup.notes {
                    notes[k] = v
                }
                for bm in backup.bookmarks where !bookmarks.contains(where: { $0.articleId == bm.articleId }) {
                    bookmarks.append(bm)
                }
                for (aid, list) in backup.highlights {
                    highlights[aid] = list
                }
                store.saveNotes(notes)
                store.saveBookmarks(bookmarks)
                store.saveHighlights(highlights)
                showToast("Sauvegarde restaurée (\(backup.notes.count) notes, \(backup.bookmarks.count) favoris).")
            } catch {
                showToast("Erreur lecture sauvegarde : \(error.localizedDescription)")
            }
        }
    }

    func exportNotesMarkdown() {
        guard !notes.isEmpty else {
            showToast("Aucune note à exporter.")
            return
        }
        let panel = NSSavePanel()
        panel.title = "Exporter mes notes & jurisprudences"
        panel.nameFieldStringValue = "LegiLocal_Notes_\(selectedIsoDate).md"
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            let md = store.generateMarkdownExport(notes: notes)
            do {
                try md.write(to: url, atomically: true, encoding: .utf8)
                showToast("Notes exportées en Markdown.")
            } catch {
                showToast("Erreur d'export : \(error.localizedDescription)")
            }
        }
    }

    func pickAndLoadSqlite() {
        let panel = NSOpenPanel()
        panel.title = "Charger une base codes.sqlite"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            reloadDatabaseFrom(url: url)
        }
    }

    // MARK: - DILA Official Import (Process)

    var dilaStageLabel: String {
        switch dilaImportStage {
        case "discover": return "Recherche de l'archive"
        case "download": return "Téléchargement"
        case "parse": return "Extraction XML"
        case "finalize": return "Indexation SQLite"
        case "done": return "Terminé"
        case "error": return "Erreur"
        default: return "Préparation"
        }
    }

    private func resolveImporterScriptPath() -> String? {
        let fm = FileManager.default
        var candidates: [String] = []
        if let resPath = Bundle.main.path(forResource: "importer_legi", ofType: "py") {
            candidates.append(resPath)
        }
        let cwd = fm.currentDirectoryPath
        candidates.append((cwd as NSString).appendingPathComponent("scripts/importer_legi.py"))
        let execDir = (Bundle.main.bundlePath as NSString).deletingLastPathComponent
        candidates.append((execDir as NSString).appendingPathComponent("scripts/importer_legi.py"))
        return candidates.first(where: { fm.fileExists(atPath: $0) })
    }

    private func resolvePythonPath() -> String? {
        let fm = FileManager.default
        let candidates = ["/usr/bin/python3", "/opt/homebrew/bin/python3", "/usr/local/bin/python3"]
        return candidates.first(where: { fm.isExecutableFile(atPath: $0) })
    }

    func pickAndImportDilaArchive() {
        guard !isDilaImporting else { return }
        let panel = NSOpenPanel()
        panel.title = "Choisir une archive officielle DILA (.tar.gz)"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if let gzType = UTType(filenameExtension: "gz") {
            panel.allowedContentTypes = [gzType]
        }
        if panel.runModal() == .OK, let url = panel.url {
            startDilaImport(archiveURL: url)
        }
    }

    func startDilaImport(archiveURL: URL? = nil) {
        guard !isDilaImporting else { return }

        guard let scriptPath = resolveImporterScriptPath() else {
            dilaImportError = "Script importer_legi.py introuvable dans le bundle de l'application."
            return
        }
        guard let pythonPath = resolvePythonPath() else {
            dilaImportError = "Python 3 est introuvable sur ce Mac (/usr/bin/python3)."
            return
        }

        let cacheDir = store.appSupportDir.appendingPathComponent("cache", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)

        var args = ["-u", scriptPath]
        if let archiveURL = archiveURL {
            args += ["--archive", archiveURL.path]
        } else {
            args += ["--auto", "--cache-dir", cacheDir.path]
        }
        let codesToImport = selectedDilaCodeIds.isEmpty ? [LegiCodeID.civil, LegiCodeID.penal] : Array(selectedDilaCodeIds).sorted()
        args += ["--codes", codesToImport.joined(separator: ",")]
        args += ["--output", store.userDbURL.path]

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: pythonPath)
        proc.arguments = args

        var env = ProcessInfo.processInfo.environment
        env["PYTHONUNBUFFERED"] = "1"
        proc.environment = env

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        proc.standardOutput = stdoutPipe
        proc.standardError = stderrPipe

        isDilaImporting = true
        dilaImportCancelled = false
        dilaImportSucceeded = false
        dilaImportError = nil
        dilaImportStage = archiveURL == nil ? "discover" : "parse"
        dilaImportPercent = archiveURL == nil ? 1 : 38
        if let archiveURL = archiveURL {
            dilaImportMessage = "Préparation de l'archive \(archiveURL.lastPathComponent)..."
        } else {
            dilaImportMessage = "Démarrage de l'import officiel DILA..."
        }

        let ioQueue = DispatchQueue(label: "fr.legilocal.dila-import-io")
        var stdoutBuffer = Data()
        var stderrBuffer = Data()
        var lastErrorFromProgress: String?

        let processLine: (String) -> Void = { [weak self] line in
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("PROGRESS:") else { return }
            let jsonPart = String(trimmed.dropFirst("PROGRESS:".count))
            guard let jsonData = jsonPart.data(using: .utf8),
                  let payload = try? JSONDecoder().decode(DilaProgressPayload.self, from: jsonData) else {
                return
            }
            if payload.stage == "error" {
                lastErrorFromProgress = payload.message
            }
            Task { @MainActor [weak self] in
                guard let self = self, !self.dilaImportCancelled else { return }
                self.dilaImportStage = payload.stage
                self.dilaImportPercent = max(0, min(100, payload.percent))
                self.dilaImportMessage = payload.message
                if payload.stage == "error" {
                    self.dilaImportError = payload.message
                }
            }
        }

        stdoutPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            ioQueue.async {
                stdoutBuffer.append(chunk)
                while let nlIndex = stdoutBuffer.firstIndex(of: 0x0A) {
                    let lineData = stdoutBuffer.subdata(in: stdoutBuffer.startIndex..<nlIndex)
                    stdoutBuffer.removeSubrange(stdoutBuffer.startIndex...nlIndex)
                    if let line = String(data: lineData, encoding: .utf8) {
                        processLine(line)
                    }
                }
            }
        }

        stderrPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            ioQueue.async {
                stderrBuffer.append(chunk)
                if stderrBuffer.count > 16_384 {
                    stderrBuffer.removeFirst(stderrBuffer.count - 16_384)
                }
            }
        }

        proc.terminationHandler = { [weak self] finishedProc in
            stdoutPipe.fileHandleForReading.readabilityHandler = nil
            stderrPipe.fileHandleForReading.readabilityHandler = nil

            ioQueue.async {
                if !stdoutBuffer.isEmpty, let tail = String(data: stdoutBuffer, encoding: .utf8) {
                    for line in tail.split(separator: "\n") {
                        processLine(String(line))
                    }
                }
                let stderrText = (String(data: stderrBuffer, encoding: .utf8) ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let status = finishedProc.terminationStatus
                let progErr = lastErrorFromProgress

                Task { @MainActor [weak self] in
                    guard let self = self else { return }
                    self.dilaProcess = nil
                    self.isDilaImporting = false

                    if self.dilaImportCancelled {
                        self.dilaImportStage = ""
                        self.dilaImportError = nil
                        self.dilaImportMessage = "Import annulé. Le téléchargement partiel est conservé pour une reprise ultérieure."
                        return
                    }

                    if status == 0 {
                        self.dilaImportStage = "done"
                        self.dilaImportPercent = 100
                        self.dilaImportSucceeded = true
                        self.dilaImportError = nil
                        self.reloadActiveUserDatabase()
                    } else {
                        self.dilaImportStage = "error"
                        if let progErr = progErr, !progErr.isEmpty {
                            self.dilaImportError = progErr
                        } else if !stderrText.isEmpty {
                            self.dilaImportError = stderrText
                        } else {
                            self.dilaImportError = "L'importateur s'est arrêté avec le code \(status)."
                        }
                    }
                }
            }
        }

        do {
            try proc.run()
            self.dilaProcess = proc
        } catch {
            stdoutPipe.fileHandleForReading.readabilityHandler = nil
            stderrPipe.fileHandleForReading.readabilityHandler = nil
            isDilaImporting = false
            dilaImportStage = "error"
            dilaImportError = "Impossible de lancer Python : \(error.localizedDescription)"
        }
    }

    func cancelDilaImport() {
        guard isDilaImporting else { return }
        dilaImportCancelled = true
        dilaImportMessage = "Annulation en cours..."
        dilaProcess?.terminate()
    }

    func reloadActiveUserDatabase() {
        if db.open(path: store.userDbURL.path) {
            self.dbInfo = db.getDatabaseInfo()
            self.availableCodes = db.getCodes()
            self.sectionsCache.removeAll()
            self.expandedSections.removeAll()
            refreshSommaire(codeId: activeCodeId)
            goHome(codeId: activeCodeId)
            showToast("Base officielle DILA chargée avec succès !")
        } else {
            dilaImportError = "La base générée n'a pas pu être ouverte."
        }
    }


    // MARK: - Highlights (Fluoteur)

    func highlightsFor(articleId: String) -> [TextHighlight] {
        highlights[articleId] ?? []
    }

    private func subtracting(range: NSRange, from list: [TextHighlight]) -> [TextHighlight] {
        let rStart = range.location
        let rEnd = range.location + range.length
        var result: [TextHighlight] = []
        for h in list {
            if h.end <= rStart || h.location >= rEnd {
                result.append(h)
            } else {
                if h.location < rStart {
                    result.append(TextHighlight(location: h.location, length: rStart - h.location, color: h.color))
                }
                if h.end > rEnd {
                    result.append(TextHighlight(location: rEnd, length: h.end - rEnd, color: h.color))
                }
            }
        }
        return result
    }

    private func normalizeHighlights(_ list: [TextHighlight]) -> [TextHighlight] {
        let sorted = list.filter { $0.length > 0 }.sorted { $0.location < $1.location }
        var merged: [TextHighlight] = []
        for item in sorted {
            if let last = merged.last, last.color == item.color, item.location <= last.end {
                let newEnd = max(last.end, item.end)
                merged[merged.count - 1].length = newEnd - last.location
            } else {
                merged.append(item)
            }
        }
        return merged
    }

    func applyHighlight(articleId: String, range: NSRange, color: HighlightColor) {
        guard range.length > 0 else { return }
        var list = subtracting(range: range, from: highlights[articleId] ?? [])
        list.append(TextHighlight(location: range.location, length: range.length, color: color))
        highlights[articleId] = normalizeHighlights(list)
        store.saveHighlights(highlights)
    }

    func removeHighlight(articleId: String, range: NSRange) {
        guard range.length > 0 else { return }
        let updated = normalizeHighlights(subtracting(range: range, from: highlights[articleId] ?? []))
        if updated.isEmpty {
            highlights.removeValue(forKey: articleId)
        } else {
            highlights[articleId] = updated
        }
        store.saveHighlights(highlights)
    }

    func removeHighlightAt(articleId: String, charIndex: Int) {
        let existing = highlights[articleId] ?? []
        let updated = existing.filter { !(charIndex >= $0.location && charIndex < $0.end) }
        guard updated.count != existing.count else { return }
        if updated.isEmpty {
            highlights.removeValue(forKey: articleId)
        } else {
            highlights[articleId] = updated
        }
        store.saveHighlights(highlights)
    }

    func clearHighlights(articleId: String) {
        highlights.removeValue(forKey: articleId)
        store.saveHighlights(highlights)
        showToast("Surlignages effacés pour cet article.")
    }

    // MARK: - API Judilibre (Cour de cassation)

    var judilibreCredentials: JudilibreClient.Credentials {
        JudilibreClient.Credentials(
            authMode: judilibreAuthMode,
            environment: judilibreEnvironment,
            keyId: judilibreKeyId,
            clientId: judilibreClientId,
            clientSecret: judilibreClientSecret
        )
    }

    var isJudilibreConfigured: Bool {
        switch judilibreAuthMode {
        case .keyId:
            return !judilibreKeyId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .oauth2:
            return !judilibreClientId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                   !judilibreClientSecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    var isGeminiConfigured: Bool {
        !geminiApiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func judilibreDecisionsFor(detail: ArticleDetail) -> [JudilibreDecision] {
        let key = noteKey(codeId: detail.article.codeId, numNorm: detail.article.numNorm)
        return judilibreCache[key] ?? []
    }

    func loadJudilibreForArticle(_ detail: ArticleDetail, forceRefresh: Bool = false) {
        let key = noteKey(codeId: detail.article.codeId, numNorm: detail.article.numNorm)
        judilibreError = nil

        if !forceRefresh, let cached = judilibreCache[key], !cached.isEmpty {
            return
        }
        guard isJudilibreConfigured else {
            return
        }

        judilibreLoadingKey = key
        let creds = judilibreCredentials
        let codeTitre = detail.code.titre
        let num = detail.article.num

        Task {
            do {
                let decisions = try await judilibreClient.searchForArticle(
                    codeTitre: codeTitre,
                    num: num,
                    credentials: creds,
                    pageSize: 12
                )
                self.judilibreCache[key] = decisions
                self.store.saveJudilibreCache(self.judilibreCache)
                if self.judilibreLoadingKey == key {
                    self.judilibreLoadingKey = nil
                }
            } catch {
                if self.judilibreLoadingKey == key {
                    self.judilibreLoadingKey = nil
                }
                self.judilibreError = error.localizedDescription
            }
        }
    }

    func addJudilibreDecisionToNote(_ decision: JudilibreDecision, for detail: ArticleDetail) {
        var note = noteFor(detail: detail)
        let entry = decision.toJurisprudenceEntry()
        let exists = note.jurisprudences.contains {
            (!decision.number.isEmpty && $0.ref.contains(decision.number)) ||
            $0.ref.caseInsensitiveCompare(entry.ref) == .orderedSame
        }
        guard !exists else {
            showToast("Cet arrêt est déjà présent dans votre note.")
            return
        }
        note.jurisprudences.append(entry)
        if !note.tags.contains(where: { $0.caseInsensitiveCompare("Judilibre") == .orderedSame }) {
            note.tags.append("Judilibre")
        }
        saveNote(note)
        showToast("Arrêt \(decision.formattedChamber) ajouté à votre note !")
    }

    func testJudilibreConnection() async -> Result<Int, Error> {
        do {
            let total = try await judilibreClient.testConnection(credentials: judilibreCredentials)
            return .success(total)
        } catch {
            return .failure(error)
        }
    }

    // MARK: - Smart Clipboard Watch & AI JS Detection

    private func updateClipboardWatchTimer() {
        clipboardWatchTimer?.invalidate()
        clipboardWatchTimer = nil
        guard isSmartClipboardWatchEnabled else { return }

        lastObservedChangeCount = NSPasteboard.general.changeCount
        let timer = Timer(timeInterval: 0.85, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pollClipboardForJurisprudence()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        clipboardWatchTimer = timer
    }

    private func pollClipboardForJurisprudence() {
        guard isSmartClipboardWatchEnabled else { return }
        let pb = NSPasteboard.general
        guard pb.changeCount != lastObservedChangeCount else { return }
        lastObservedChangeCount = pb.changeCount

        guard let text = pb.string(forType: .string) else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != lastSelfCopiedString else { return }

        if SmartJurisprudenceAnalyzer.looksLikeJurisprudenceOrAnnotation(trimmed) {
            analyzeAndPrepareSmartJS(rawText: trimmed, openSheet: false)
        }
    }

    func triggerSmartPasteAnalysis() {
        guard let raw = NSPasteboard.general.string(forType: .string),
              !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            showToast("Le presse-papiers est vide. Copiez d'abord une jurisprudence ou annotation.")
            return
        }
        analyzeAndPrepareSmartJS(rawText: raw, openSheet: true)
    }

    func analyzeAndPrepareSmartJS(rawText: String, openSheet: Bool) {
        smartAnalysisError = nil
        let analysis = SmartJurisprudenceAnalyzer.analyze(
            rawText: rawText,
            activeArticle: currentArticle,
            availableCodes: availableCodes
        )
        pendingSmartAnalysis = analysis
        if openSheet {
            isSmartAnalysisSheetOpen = true
        }

        // Enrichissement automatique via API Judilibre sur les numéros de pourvoi détectés
        if isJudilibreConfigured && !analysis.extractedPourvois.isEmpty {
            let analysisId = analysis.id
            let pourvois = Array(analysis.extractedPourvois.prefix(4))
            let creds = judilibreCredentials
            isSmartAnalysisEnriching = true

            Task {
                var matches: [JudilibreDecision] = []
                for p in pourvois {
                    if let found = try? await self.judilibreClient.lookupByPourvoi(pourvoi: p, credentials: creds) {
                        matches.append(found)
                    }
                }
                self.isSmartAnalysisEnriching = false
                if var current = self.pendingSmartAnalysis, current.id == analysisId {
                    current.judilibreMatches = matches
                    self.pendingSmartAnalysis = current
                }
            }
        }
    }

    func refinePendingAnalysisWithGemini() {
        guard let current = pendingSmartAnalysis, isGeminiConfigured else {
            smartAnalysisError = "Renseignez une clé API Gemini dans Intégrations (Judilibre / IA)."
            return
        }
        let analysisId = current.id
        let label = "\(current.detectedCodeTitre), art. \(current.detectedArticleNum.isEmpty ? "?" : current.detectedArticleNum)"
        let apiKey = geminiApiKey
        isSmartAnalysisRefiningGemini = true
        smartAnalysisError = nil

        Task {
            do {
                let refined = try await SmartJurisprudenceAnalyzer.refineWithGemini(
                    rawText: current.rawText,
                    articleLabel: label,
                    apiKey: apiKey
                )
                self.isSmartAnalysisRefiningGemini = false
                if var latest = self.pendingSmartAnalysis, latest.id == analysisId {
                    if !refined.jurisprudences.isEmpty {
                        latest.jurisprudences = refined.jurisprudences
                    }
                    if !refined.noteText.isEmpty {
                        latest.generatedNoteText = refined.noteText
                        latest.hasAnnotations = true
                    }
                    if !refined.tags.isEmpty {
                        var merged = latest.suggestedTags
                        for t in refined.tags where !merged.contains(where: { $0.caseInsensitiveCompare(t) == .orderedSame }) {
                            merged.append(t)
                        }
                        latest.suggestedTags = merged
                    }
                    latest.usedGemini = true
                    self.pendingSmartAnalysis = latest
                }
            } catch {
                self.isSmartAnalysisRefiningGemini = false
                self.smartAnalysisError = error.localizedDescription
            }
        }
    }

    func dismissSmartAnalysis() {
        pendingSmartAnalysis = nil
        isSmartAnalysisSheetOpen = false
        smartAnalysisError = nil
    }

    func commitSmartAnalysis(
        _ result: SmartJSAnalysisResult,
        targetCodeId: String,
        targetArticleNum: String,
        selectedEntries: [JurisprudenceEntry],
        customNoteText: String,
        selectedTags: [String],
        paperRef: String
    ) {
        let cleanNum = targetArticleNum
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "^art(?:icle)?\\.?\\s*", with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanNum.isEmpty else {
            showToast("Veuillez indiquer le numéro d'article cible.")
            return
        }

        let norm = DatabaseManager.normalizeNum(cleanNum)
        let key = noteKey(codeId: targetCodeId, numNorm: norm)
        let codeItem = db.getCode(id: targetCodeId)
        let resolvedArticleId = db.getArticleByNum(codeId: targetCodeId, num: cleanNum, date: selectedIsoDate)?.article.id ?? ""

        var note = notes[key] ?? ArticleNote(
            noteKey: key,
            articleId: resolvedArticleId,
            codeId: targetCodeId,
            codeTitre: codeItem.titre,
            num: cleanNum,
            paperRef: "",
            content: "",
            jurisprudences: [],
            tags: [],
            updatedAt: ISO8601DateFormatter().string(from: Date())
        )

        var addedJp = 0
        let existingKeys = Set(note.jurisprudences.map { "\($0.ref.lowercased())|\($0.summary.prefix(50).lowercased())" })
        for entry in selectedEntries {
            let k = "\(entry.ref.lowercased())|\(entry.summary.prefix(50).lowercased())"
            if !existingKeys.contains(k) {
                note.jurisprudences.append(entry)
                addedJp += 1
            }
        }

        let cleanNote = customNoteText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanNote.isEmpty {
            let existingBody = note.content.trimmingCharacters(in: .whitespacesAndNewlines)
            if existingBody.isEmpty {
                note.content = cleanNote
            } else if !existingBody.contains(cleanNote) {
                note.content = "\(existingBody)\n\n---\n\(cleanNote)"
            }
        }

        let cleanPaper = paperRef.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanPaper.isEmpty && note.paperRef.trimmingCharacters(in: .whitespaces).isEmpty {
            note.paperRef = cleanPaper
        }

        for tag in selectedTags {
            let t = tag.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty && !note.tags.contains(where: { $0.caseInsensitiveCompare(t) == .orderedSame }) {
                note.tags.append(t)
            }
        }

        saveNote(note)
        pendingSmartAnalysis = nil
        isSmartAnalysisSheetOpen = false
        smartAnalysisError = nil

        let notePart = !cleanNote.isEmpty ? " + note d'annotations" : ""
        showToast("Enregistré sur art. \(cleanNum) (\(codeItem.titreCourt)) : \(addedJp) arrêt(s)\(notePart).")
    }

    // MARK: - Clipboard

    func copyText(_ text: String, toast: String) {
        lastSelfCopiedString = text
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        lastObservedChangeCount = NSPasteboard.general.changeCount
        showToast(toast)
    }

    func cycleAppearance() {
        switch appearance {
        case .system: appearance = .dark
        case .dark: appearance = .light
        case .light: appearance = .system
        }
    }
}
