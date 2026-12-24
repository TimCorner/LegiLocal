import SwiftUI
import UniformTypeIdentifiers

// MARK: - App Home View (Proposition 1C-3 : Bibliothèque & Reprise Rapide + badge MAJ centré)

private final class AppHomeViewModel: ObservableObject {
    @Published var searchText: String = ""
}

struct AppHomeView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme
    @StateObject private var vm = AppHomeViewModel()

    private var displayedCodes: [CodeItem] {
        if !app.availableCodes.isEmpty { return app.availableCodes }
        return [
            CodeItem(id: LegiCodeID.civil, titre: "Code civil", titreCourt: "C. civ.", ordre: 1),
            CodeItem(id: LegiCodeID.penal, titre: "Code pénal", titreCourt: "C. pén.", ordre: 2)
        ]
    }

    private var recentNotesPreview: [ArticleNote] {
        Array(app.notes.values.sorted { $0.updatedAt > $1.updatedAt }.prefix(3))
    }

    private func stripeColor(for codeId: String) -> Color {
        switch codeId {
        case LegiCodeID.civil: return LegiTheme.accent(scheme)
        case LegiCodeID.penal: return LegiTheme.rougeMarianne
        default: return Color(red: 0.36, green: 0.42, blue: 0.52)
        }
    }

    var body: some View {
        let s = CGFloat(app.uiScale)
        let contentMaxWidth = (960 * min(s, 1.25)).rounded()

        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                // Zone supérieure blanche centrée (1C-3)
                VStack(spacing: 0) {
                    // Tricolor bar
                    HStack(spacing: 0) {
                        LegiTheme.bleuFrance
                        Color.gray.opacity(0.28)
                        LegiTheme.rougeMarianne
                    }
                    .frame(width: (34 * min(s, 1.25)).rounded(), height: 4)
                    .padding(.bottom, 12 * min(s, 1.2))

                    Text("LégiLocal")
                        .font(app.homeFont(30, weight: .heavy, editorial: true))
                        .tracking(-0.6)

                    Text("Vos codes officiels français, hors ligne et annotables.")
                        .font(app.homeFont(13.5, editorial: true))
                        .foregroundColor(.secondary)
                        .padding(.top, 4)

                    // Badge 1C-3 centré sous le sous-titre (masqué en mode lecture concentrée)
                    if !app.isFocusMode, let info = app.dbInfo {
                        Button {
                            app.isDbSheetOpen = true
                        } label: {
                            let labelPrefix = info.isFullDila ? "BASE OFFICIELLE DILA" : "BASE DE DÉMONSTRATION"
                            StatusBadgeView(
                                etat: info.isFullDila ? "VIGUEUR" : "MODIFIE",
                                customText: "\(labelPrefix) · MISE À JOUR LE \(info.buildDate.uppercased())"
                            )
                        }
                        .buttonStyle(.plain)
                        .help("Cliquer pour gérer ou mettre à jour la base officielle DILA")
                        .padding(.top, 10)
                    }

                    // Barre de recherche globale centrée
                    HStack(spacing: 0) {
                        TextField("Rechercher un article (1240, 121-3) ou une notion dans tous les codes...", text: $vm.searchText)
                            .textFieldStyle(.plain)
                            .font(.system(size: app.fsz(13)))
                            .padding(.horizontal, 14 * min(s, 1.2))
                            .padding(.vertical, 10 * min(s, 1.2))
                            .onSubmit { launchGlobalSearch() }

                        Button {
                            launchGlobalSearch()
                        } label: {
                            Text("Rechercher")
                                .font(.system(size: app.fsz(13), weight: .bold))
                                .padding(.horizontal, 18 * min(s, 1.2))
                                .frame(maxHeight: .infinity)
                                .background(LegiTheme.accent(scheme))
                                .foregroundColor(scheme == .dark ? .black : .white)
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(maxWidth: (520 * min(s, 1.25)).rounded())
                    .frame(height: (38 * s).rounded())
                    .background(LegiTheme.canvas(scheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                            .stroke(LegiTheme.accent(scheme), lineWidth: 1.5)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                    .padding(.top, 18 * min(s, 1.2))
                    .padding(.bottom, 28 * min(s, 1.2))

                    // Grille des codes disponibles + carte Gérer les codes
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: (220 * min(s, 1.22)).rounded()), spacing: (14 * s).rounded())], spacing: (14 * s).rounded()) {
                        ForEach(displayedCodes) { code in
                            let stat = app.dbInfo?.perCode.first(where: { $0.id == code.id })
                            let stripe = stripeColor(for: code.id)

                            VStack(alignment: .leading, spacing: 12 * min(s, 1.2)) {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(alignment: .top, spacing: 6) {
                                        Text(code.titre)
                                            .font(app.homeFont(15.5, weight: .heavy, editorial: true))
                                            .foregroundColor(.primary)
                                            .lineLimit(2)
                                        Spacer()
                                        Text(code.titreCourt)
                                            .font(.system(size: app.fsz(10), weight: .bold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(LegiTheme.vigueurBg(scheme))
                                            .foregroundColor(LegiTheme.vigueurFg(scheme))
                                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                    }
                                    if let st = stat {
                                        Text("\(st.totalVersions) versions enregistrées")
                                            .font(app.homeFont(12, editorial: true))
                                            .foregroundColor(.secondary)
                                    } else {
                                        Text("Disponible hors ligne")
                                            .font(app.homeFont(12, editorial: true))
                                            .foregroundColor(.secondary)
                                    }
                                }

                                Text("Ouvrir le code →")
                                    .font(.system(size: app.fsz(12), weight: .bold))
                                    .foregroundColor(LegiTheme.accent(scheme))
                            }
                            .padding((16 * min(s, 1.2)).rounded())
                            .frame(maxWidth: .infinity, minHeight: (112 * s).rounded(), alignment: .topLeading)
                            .background(LegiTheme.canvas(scheme))
                            .overlay(alignment: .leading) {
                                Rectangle().fill(stripe).frame(width: 4)
                            }
                            .overlay(
                                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                            .shadow(color: LegiTheme.lawCardShadow(scheme), radius: 6, x: 0, y: 2)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                app.refreshSommaire(codeId: code.id)
                                app.goHome(codeId: code.id, inNewTab: AppState.isCommandClick)
                            }
                            .contextMenu {
                                Button("Ouvrir dans un nouvel onglet") {
                                    app.openCode(id: code.id, inNewTab: true)
                                }
                            }
                        }

                        // Carte "+ Gérer les codes"
                        VStack(spacing: 6) {
                            Image(systemName: "plus")
                                .font(.system(size: app.fsz(18), weight: .bold))
                                .foregroundColor(LegiTheme.accent(scheme))
                            Text("Gérer les codes")
                                .font(.system(size: app.fsz(13), weight: .bold))
                                .foregroundColor(LegiTheme.accent(scheme))
                            Text("Importer CPC, CPP, Commerce, Travail…")
                                .font(.system(size: app.fsz(11.5)))
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding((16 * min(s, 1.2)).rounded())
                        .frame(maxWidth: .infinity, minHeight: (112 * s).rounded())
                        .background(LegiTheme.surface(scheme))
                        .overlay(
                            RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                                .foregroundColor(LegiTheme.accent(scheme).opacity(0.45))
                        )
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                        .contentShape(Rectangle())
                        .onTapGesture {
                            app.isDbSheetOpen = true
                        }
                    }
                    .frame(maxWidth: contentMaxWidth)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 36)
                .padding(.top, 38)
                .padding(.bottom, 30)
                .background(LegiTheme.canvas(scheme))

                // Bande basse 2 colonnes (masquées en mode lecture concentrée) + bandeau version
                VStack(spacing: 0) {
                    if !app.isFocusMode {
                        HStack(alignment: .top, spacing: (16 * min(s, 1.2)).rounded()) {
                            // Colonne gauche : Récemment consultés
                            VStack(alignment: .leading, spacing: 10) {
                                Text("RÉCEMMENT CONSULTÉS")
                                    .font(.system(size: app.fsz(10.5), weight: .bold))
                                    .tracking(0.6)
                                    .foregroundColor(.secondary)

                                if app.recentArticles.isEmpty {
                                    Text("Les derniers articles que vous consultez apparaîtront ici pour une reprise rapide.")
                                        .font(app.homeFont(12.5, editorial: true))
                                        .foregroundColor(.secondary)
                                        .padding(.vertical, 6)
                                } else {
                                    VStack(spacing: 0) {
                                        ForEach(Array(app.recentArticles.prefix(4))) { rec in
                                            HStack {
                                                Text("Art. \(rec.num)")
                                                    .font(app.homeFont(12.5, weight: .bold, editorial: true))
                                                    .foregroundColor(LegiTheme.accent(scheme))
                                                Text("(\(rec.codeCourt))")
                                                    .font(.system(size: app.fsz(11.5)))
                                                    .foregroundColor(.secondary)
                                                Spacer()
                                                Image(systemName: "arrow.right")
                                                    .font(.system(size: app.fsz(10.5)))
                                                    .foregroundColor(.secondary.opacity(0.7))
                                            }
                                            .padding(.vertical, 8 * min(s, 1.15))
                                            .contentShape(Rectangle())
                                            .onTapGesture {
                                                app.openArticle(id: rec.articleId, forceNewTab: AppState.isCommandClick)
                                            }
                                            .contextMenu {
                                                Button("Ouvrir dans un nouvel onglet") {
                                                    app.openArticle(id: rec.articleId, forceNewTab: true)
                                                }
                                                Button("Ouvrir côte à côte") {
                                                    app.openInSplitView(articleId: rec.articleId)
                                                }
                                            }
                                            if rec.id != app.recentArticles.prefix(4).last?.id {
                                                Divider()
                                            }
                                        }
                                    }
                                }
                            }
                            .padding((16 * min(s, 1.2)).rounded())
                            .frame(maxWidth: .infinity, minHeight: (165 * s).rounded(), alignment: .topLeading)
                            .background(LegiTheme.canvas(scheme))
                            .overlay(
                                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))

                            // Colonne droite : Favoris & dernières notes
                            VStack(alignment: .leading, spacing: 10) {
                                Text("FAVORIS & DERNIÈRES NOTES")
                                    .font(.system(size: app.fsz(10.5), weight: .bold))
                                    .tracking(0.6)
                                    .foregroundColor(.secondary)

                                if recentNotesPreview.isEmpty && app.bookmarks.isEmpty {
                                    Text("Ajoutez des favoris, des notes ou vos jurisprudences Dalloz depuis n'importe quel article.")
                                        .font(app.homeFont(12.5, editorial: true))
                                        .foregroundColor(.secondary)
                                        .padding(.vertical, 6)
                                } else {
                                    VStack(spacing: 8) {
                                        ForEach(recentNotesPreview) { note in
                                            HStack(spacing: 8) {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text("Article \(note.num) (\(note.codeTitre))")
                                                        .font(app.homeFont(12.5, weight: .bold, editorial: true))
                                                        .foregroundColor(LegiTheme.accent(scheme))
                                                    Text(note.jurisprudences.isEmpty ? "Note personnelle" : "\(note.jurisprudences.count) arrêt(s) associé(s)")
                                                        .font(app.homeFont(11.5, editorial: true))
                                                        .foregroundColor(.secondary)
                                                }
                                                Spacer()
                                            }
                                            .padding(9 * min(s, 1.15))
                                            .background(LegiTheme.surface(scheme))
                                            .overlay(alignment: .leading) {
                                                Rectangle()
                                                    .fill(stripeColor(for: note.codeId))
                                                    .frame(width: 3)
                                            }
                                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                            .contentShape(Rectangle())
                                            .onTapGesture {
                                                app.openArticleByNum(codeId: note.codeId, num: note.num, forceNewTab: AppState.isCommandClick)
                                            }
                                        }

                                        if recentNotesPreview.isEmpty {
                                            ForEach(Array(app.bookmarks.prefix(3))) { bm in
                                                HStack {
                                                    Text("★ Article \(bm.num) (\(bm.codeTitre))")
                                                        .font(app.homeFont(12.5, weight: .bold, editorial: true))
                                                        .foregroundColor(LegiTheme.accent(scheme))
                                                    Spacer()
                                                }
                                                .padding(9 * min(s, 1.15))
                                                .background(LegiTheme.surface(scheme))
                                                .overlay(alignment: .leading) {
                                                    Rectangle()
                                                        .fill(stripeColor(for: bm.codeId))
                                                        .frame(width: 3)
                                                }
                                                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                                .contentShape(Rectangle())
                                                .onTapGesture {
                                                    app.openArticle(id: bm.articleId, forceNewTab: AppState.isCommandClick)
                                                }
                                            }
                                        }
                                    }
                                }

                                Spacer(minLength: 4)
                                HStack(spacing: 14) {
                                    Button("Ouvrir mes notes →") {
                                        app.selectPrimaryNav(.notes)
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: app.fsz(11.5), weight: .bold))
                                    .foregroundColor(LegiTheme.accent(scheme))

                                    Button("Favoris (\(app.bookmarks.count)) →") {
                                        app.selectPrimaryNav(.bookmarks)
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: app.fsz(11.5), weight: .bold))
                                    .foregroundColor(LegiTheme.accent(scheme))
                                }
                            }
                            .padding((16 * min(s, 1.2)).rounded())
                            .frame(maxWidth: .infinity, minHeight: (165 * s).rounded(), alignment: .topLeading)
                            .background(LegiTheme.canvas(scheme))
                            .overlay(
                                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                        }
                        .frame(maxWidth: contentMaxWidth)
                    } else {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.down.right.and.arrow.up.left")
                                .font(.system(size: app.fsz(11)))
                                .foregroundColor(.secondary)
                            Text("Mode lecture concentrée")
                                .font(.system(size: app.fsz(12)))
                                .foregroundColor(.secondary)
                            Text("·")
                                .font(.system(size: app.fsz(12)))
                                .foregroundColor(.secondary)
                            Button("Quitter (⌘⇧F)") {
                                app.toggleFocusMode()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: app.fsz(12), weight: .semibold))
                            .foregroundColor(LegiTheme.accent(scheme))
                        }
                        .padding(.bottom, 10)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 36)
                .padding(.vertical, 24)
                .background(LegiTheme.surface(scheme))
                .overlay(alignment: .top) {
                    Rectangle().fill(LegiTheme.border(scheme)).frame(height: 1)
                }
            }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(LegiTheme.surface(scheme))

            // Proposition C — Bandeau de version toujours collé en bas de la page d'accueil
            VStack(spacing: 0) {
                Rectangle()
                    .fill(LegiTheme.border(scheme))
                    .frame(maxWidth: contentMaxWidth)
                    .frame(height: 1)

                HStack(spacing: 8) {
                    Text("LégiLocal v\(app.updater.currentVersion)")
                        .font(.system(size: app.fsz(12), weight: .bold, design: .monospaced))
                        .foregroundColor(.primary)

                    Text("·")
                        .font(.system(size: app.fsz(12)))
                        .foregroundColor(.secondary)

                    if case .checking = app.updater.phase {
                        HStack(spacing: 5) {
                            ProgressView()
                                .controlSize(.mini)
                            Text("Vérification…")
                                .font(.system(size: app.fsz(12)))
                                .foregroundColor(.secondary)
                        }
                    } else if let rel = app.updater.availableRelease {
                        Text("MAJ \(rel.version) disponible")
                            .font(.system(size: app.fsz(12), weight: .bold))
                            .foregroundColor(LegiTheme.accent(scheme))

                        Text("·")
                            .font(.system(size: app.fsz(12)))
                            .foregroundColor(.secondary)

                        Button("Installer maintenant") {
                            app.updater.openUpdatePopupIfAvailable()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: app.fsz(12), weight: .semibold))
                        .foregroundColor(LegiTheme.accent(scheme))
                    } else if case .failed = app.updater.phase {
                        Text("Hors ligne")
                            .font(.system(size: app.fsz(12)))
                            .foregroundColor(.secondary)

                        Text("·")
                            .font(.system(size: app.fsz(12)))
                            .foregroundColor(.secondary)

                        Button("Réessayer") {
                            app.updater.checkForUpdates(manual: true)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: app.fsz(12), weight: .semibold))
                        .foregroundColor(LegiTheme.accent(scheme))
                    } else {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(LegiTheme.vigueurFg(scheme))
                                .frame(width: 6, height: 6)
                            Text("À jour")
                                .font(.system(size: app.fsz(12)))
                                .foregroundColor(.secondary)
                        }

                        Text("·")
                            .font(.system(size: app.fsz(12)))
                            .foregroundColor(.secondary)

                        Button("Vérifier les mises à jour") {
                            app.updater.checkForUpdates(manual: true)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: app.fsz(12), weight: .semibold))
                        .foregroundColor(LegiTheme.accent(scheme))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 10)
            }
            .padding(.horizontal, 36)
            .background(LegiTheme.surface(scheme))
        }
        .background(LegiTheme.surface(scheme))
    }

    private func launchGlobalSearch() {
        let q = vm.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        app.searchQuery = q
        app.searchCodeScope = "ALL"
        app.runSearch()
    }
}

// MARK: - Code Home View

@MainActor
private final class CodeHomeViewModel: ObservableObject {
    @Published var isEditingQuick: Bool = false
    @Published var newNum: String = ""
    @Published var newSubtitle: String = ""
    @Published var suggestions: [ArticleSuggestion] = []
    @Published var selectedSuggestion: ArticleSuggestion? = nil

    // Menu dépliant façon Légifrance (Livres → Titres → Chapitres → Sections → Articles)
    @Published var expandedSections: Set<String> = []
    @Published var rootSections: [SectionItem] = []
    @Published var childSectionsCache: [String: [SectionItem]] = [:]
    @Published var sectionArticlesCache: [String: [ArticleItem]] = [:]
    @Published var treeFilter: String = ""
    @Published var loadedSignature: String = ""

    func syncIfNeeded(codeId: String, app: AppState) {
        let sig = "\(codeId)|\(app.selectedIsoDate)|\(app.showAbrogated)|\(app.dbInfo?.dbPath ?? "")"
        guard loadedSignature != sig else { return }
        loadedSignature = sig
        expandedSections.removeAll()
        childSectionsCache.removeAll()
        sectionArticlesCache.removeAll()
        rootSections = app.fetchCodeSections(codeId: codeId, parentId: codeId)
    }

    func toggleSection(_ section: SectionItem, codeId: String, app: AppState) {
        if expandedSections.contains(section.id) {
            expandedSections.remove(section.id)
        } else {
            expandedSections.insert(section.id)
            if childSectionsCache[section.id] == nil {
                childSectionsCache[section.id] = app.fetchCodeSections(codeId: codeId, parentId: section.id)
            }
            if sectionArticlesCache[section.id] == nil {
                sectionArticlesCache[section.id] = app.fetchSectionArticles(sectionId: section.id)
            }
        }
    }

    func expandRootSections(codeId: String, app: AppState) {
        for sec in rootSections {
            expandedSections.insert(sec.id)
            if childSectionsCache[sec.id] == nil {
                childSectionsCache[sec.id] = app.fetchCodeSections(codeId: codeId, parentId: sec.id)
            }
            if sectionArticlesCache[sec.id] == nil {
                sectionArticlesCache[sec.id] = app.fetchSectionArticles(sectionId: sec.id)
            }
        }
    }

    func collapseAll() {
        expandedSections.removeAll()
    }
}

struct CodeHomeView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme
    @StateObject private var vm = CodeHomeViewModel()
    let codeId: String

    private var isCivil: Bool { codeId == LegiCodeID.civil }
    private var isPenal: Bool { codeId == LegiCodeID.penal }
    private var codeTitle: String {
        app.availableCodes.first(where: { $0.id == codeId })?.titre
            ?? (isPenal ? "Code pénal" : "Code civil")
    }

    private var quickItems: [QuickAccessItem] {
        app.quickAccessItems(for: codeId)
    }

    private var hasDefaultQuickItems: Bool {
        defaultQuickAccessByCode[codeId] != nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let info = app.dbInfo, !info.isFullDila {
                    HStack(spacing: 14) {
                        Image(systemName: app.isDilaImporting ? "arrow.down.circle.fill" : "tray.full")
                            .font(.system(size: 18))
                            .foregroundColor(LegiTheme.accent(scheme))
                        VStack(alignment: .leading, spacing: 2) {
                            if app.isDilaImporting {
                                Text("Import officiel DILA en cours (\(Int(app.dilaImportPercent.rounded())) %)")
                                    .font(.system(size: 13.5, weight: .bold))
                                Text(app.dilaImportMessage)
                                    .font(.system(size: 12.5))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            } else {
                                Text("Base de démonstration active (\(info.totalVersions) versions clés)")
                                    .font(.system(size: 13.5, weight: .bold))
                                Text("Téléchargez la base officielle DILA en un clic pour consulter 100 % du Code civil et du Code pénal hors ligne.")
                                    .font(.system(size: 12.5))
                                    .foregroundColor(.secondary)
                            }
                        }
                        Spacer()
                        Button(app.isDilaImporting ? "Voir la progression" : "Importer DILA") {
                            app.isDbSheetOpen = true
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(LegiTheme.accent(scheme))
                        .controlSize(.small)
                    }
                    .padding(16)
                    .background(LegiTheme.accentSoft(scheme))
                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                            .stroke(LegiTheme.accent(scheme).opacity(0.25), lineWidth: 1)
                    )
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(codeTitle)
                        .font(.system(size: app.fsz(30), weight: .heavy, design: app.readingFontDesign))
                        .tracking(-0.6)
                    let codeStat = app.dbInfo?.perCode.first(where: { $0.id == codeId })
                    Text("État au **\(LegiFormatters.formatDateFr(app.selectedIsoDate))**\(codeStat.map { " · \($0.totalVersions) versions en base" } ?? "")")
                        .font(.system(size: app.fsz(13.5)))
                        .foregroundColor(.secondary)
                }

                HStack(spacing: 10) {
                    Text("ACCÈS RAPIDE")
                        .font(.system(size: app.fsz(11), weight: .bold))
                        .tracking(0.5)
                        .foregroundColor(.secondary)

                    Spacer()

                    if vm.isEditingQuick && hasDefaultQuickItems && app.customQuickAccess[codeId] != nil {
                        Button("Réinitialiser") {
                            app.resetQuickAccess(for: codeId)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.secondary)
                    }

                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            vm.isEditingQuick.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: vm.isEditingQuick ? "checkmark" : "slider.horizontal.3")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(vm.isEditingQuick ? "Terminer" : "Personnaliser")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .padding(.horizontal, 9)
                        .frame(height: 25)
                        .background(vm.isEditingQuick ? LegiTheme.accent(scheme) : LegiTheme.canvas(scheme))
                        .foregroundColor(vm.isEditingQuick ? (scheme == .dark ? .black : .white) : LegiTheme.accent(scheme))
                        .overlay(
                            RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                .stroke(LegiTheme.accent(scheme), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                if vm.isEditingQuick {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            HStack(spacing: 6) {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 11.5))
                                    .foregroundColor(.secondary)
                                TextField("N° ou mot-clé dans ce code (ex : 1240, contrat)...", text: $vm.newNum)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 12.5))
                                    .onChange(of: vm.newNum) { _, newValue in
                                        if let sel = vm.selectedSuggestion, sel.num != newValue {
                                            vm.selectedSuggestion = nil
                                        }
                                        let q = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                                        if q.isEmpty {
                                            vm.suggestions = []
                                        } else {
                                            vm.suggestions = app.suggestArticles(query: q, preferredCodeId: codeId, restrictToCodeId: codeId)
                                        }
                                    }
                                    .onSubmit { addQuickItem() }
                                if !vm.newNum.isEmpty {
                                    Button {
                                        vm.newNum = ""
                                        vm.selectedSuggestion = nil
                                        vm.suggestions = []
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 11.5))
                                            .foregroundColor(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 9)
                            .frame(height: 28)
                            .background(LegiTheme.canvas(scheme))
                            .overlay(
                                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))

                            TextField("Description courte (optionnelle)", text: $vm.newSubtitle)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12.5))
                                .frame(maxWidth: 260)
                                .onSubmit { addQuickItem() }

                            Button("+ Ajouter") {
                                addQuickItem()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(LegiTheme.accent(scheme))
                            .controlSize(.small)
                            .disabled(vm.newNum.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }

                        // Liste déroulante de suggestions en direct (façon Google)
                        if !vm.suggestions.isEmpty {
                            VStack(spacing: 0) {
                                ForEach(vm.suggestions) { sug in
                                    HStack(spacing: 10) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 6) {
                                                Text("Article \(sug.num)")
                                                    .font(.system(size: 12.5, weight: .bold))
                                                    .foregroundColor(LegiTheme.accent(scheme))
                                                Text(sug.codeCourt)
                                                    .font(.system(size: 10, weight: .bold))
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 1.5)
                                                    .background(LegiTheme.accentSoft(scheme))
                                                    .foregroundColor(LegiTheme.accent(scheme))
                                                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                                StatusBadgeView(etat: sug.etat)
                                            }
                                            if !sug.preview.isEmpty {
                                                Text(sug.preview)
                                                    .font(.system(size: 11.5))
                                                    .foregroundColor(.secondary)
                                                    .lineLimit(1)
                                            }
                                        }
                                        Spacer()
                                        Button {
                                            addSuggestionDirectly(sug)
                                        } label: {
                                            HStack(spacing: 3) {
                                                Image(systemName: "plus")
                                                    .font(.system(size: 10, weight: .bold))
                                                Text("Ajouter")
                                                    .font(.system(size: 11, weight: .semibold))
                                            }
                                            .padding(.horizontal, 8)
                                            .frame(height: 22)
                                            .background(LegiTheme.canvas(scheme))
                                            .foregroundColor(LegiTheme.accent(scheme))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous)
                                                    .stroke(LegiTheme.accent(scheme), lineWidth: 1)
                                            )
                                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(vm.selectedSuggestion?.id == sug.id ? LegiTheme.accentSoft(scheme) : LegiTheme.canvas(scheme))
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        vm.selectedSuggestion = sug
                                        vm.newNum = sug.num
                                        if vm.newSubtitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                            vm.newSubtitle = String(sug.preview.prefix(65))
                                        }
                                        vm.suggestions = []
                                    }

                                    if sug.id != vm.suggestions.last?.id {
                                        Divider()
                                    }
                                }
                            }
                            .background(LegiTheme.canvas(scheme))
                            .overlay(
                                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                        } else if !vm.newNum.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && vm.selectedSuggestion == nil {
                            Text("Aucun article correspondant dans ce code.")
                                .font(.system(size: 11.5))
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 4)
                        }
                    }
                    .padding(12)
                    .background(LegiTheme.surface(scheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                            .stroke(LegiTheme.accent(scheme).opacity(0.35), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                }

                if !quickItems.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                        ForEach(quickItems) { item in
                            let effectiveCodeId = item.targetCodeId ?? codeId
                            let hasNote = app.hasNote(codeId: effectiveCodeId, num: item.num)
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    Text("Article \(item.num)")
                                        .font(.system(size: 14.5, weight: .bold))
                                        .foregroundColor(LegiTheme.accent(scheme))
                                    if let court = item.targetCodeCourt, effectiveCodeId != codeId {
                                        Text(court)
                                            .font(.system(size: 9.5, weight: .bold))
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1.5)
                                            .background(LegiTheme.accentSoft(scheme))
                                            .foregroundColor(LegiTheme.accent(scheme))
                                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                    }
                                    Spacer()
                                    if vm.isEditingQuick {
                                        Button {
                                            app.removeQuickAccessItem(codeId: codeId, id: item.id)
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundColor(.red)
                                                .frame(width: 20, height: 20)
                                                .background(Color.red.opacity(0.12))
                                                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                        }
                                        .buttonStyle(.plain)
                                        .help("Retirer de l'accès rapide")
                                    } else if hasNote {
                                        Text("Note")
                                            .font(.system(size: 10, weight: .bold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(LegiTheme.accentSoft(scheme))
                                            .foregroundColor(LegiTheme.accent(scheme))
                                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                    }
                                }
                                Text(item.subtitle)
                                    .font(.system(size: 12.5))
                                    .foregroundColor(.secondary)
                                    .lineLimit(2)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(LegiTheme.surface(scheme))
                            .overlay(
                                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                    .stroke(vm.isEditingQuick ? LegiTheme.accent(scheme).opacity(0.45) : LegiTheme.border(scheme), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                            .contentShape(Rectangle())
                            .onTapGesture {
                                guard !vm.isEditingQuick else { return }
                                app.openQuickAccessItem(item, fallbackCodeId: codeId, forceNewTab: AppState.isCommandClick)
                            }
                            .contextMenu {
                                Button("Ouvrir dans un nouvel onglet") {
                                    app.openQuickAccessItem(item, fallbackCodeId: codeId, forceNewTab: true)
                                }
                                Button("Ouvrir côte à côte") {
                                    app.openQuickAccessInSplit(item, fallbackCodeId: codeId)
                                }
                                Divider()
                                Button("Retirer de l'accès rapide", role: .destructive) {
                                    app.removeQuickAccessItem(codeId: codeId, id: item.id)
                                }
                            }
                        }
                    }
                } else {
                    Text(vm.isEditingQuick ? "Ajoutez votre premier article ci-dessus pour créer vos raccourcis." : "Aucun article en accès rapide. Cliquez sur « Personnaliser » pour ajouter vos articles favoris.")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }

                if !app.recentArticles.isEmpty {
                    Text("RÉCEMMENT CONSULTÉS")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(0.5)
                        .foregroundColor(.secondary)
                        .padding(.top, 8)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 10)], spacing: 10) {
                        ForEach(app.recentArticles.prefix(8)) { rec in
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Art. \(rec.num)")
                                        .font(.system(size: 13.5, weight: .bold))
                                        .foregroundColor(LegiTheme.accent(scheme))
                                    Text(rec.codeCourt)
                                        .font(.system(size: 11))
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Image(systemName: "clock")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary.opacity(0.6))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(LegiTheme.surface(scheme))
                            .overlay(
                                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                            .contentShape(Rectangle())
                            .onTapGesture {
                                app.openArticle(id: rec.articleId, forceNewTab: AppState.isCommandClick)
                            }
                            .contextMenu {
                                Button("Ouvrir dans un nouvel onglet") {
                                    app.openArticle(id: rec.articleId, forceNewTab: true)
                                }
                                Button("Ouvrir côte à côte") {
                                    app.openInSplitView(articleId: rec.articleId)
                                }
                            }
                        }
                    }
                }

                // Menu dépliant façon Légifrance : toutes les sections et tous les articles du code
                // (les articles épinglés et récents restent également présents ici, en double)
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Text("SOMMAIRE & ARTICLES DU CODE")
                            .font(.system(size: app.fsz(11), weight: .bold))
                            .tracking(0.5)
                            .foregroundColor(.secondary)

                        Spacer()

                        HStack(spacing: 6) {
                            Image(systemName: "line.3.horizontal.decrease")
                                .font(.system(size: app.fsz(11)))
                                .foregroundColor(.secondary)
                            TextField("Filtrer un livre, chapitre…", text: $vm.treeFilter)
                                .textFieldStyle(.plain)
                                .font(.system(size: app.fsz(12)))
                            if !vm.treeFilter.isEmpty {
                                Button {
                                    vm.treeFilter = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: app.fsz(11)))
                                        .foregroundColor(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 9)
                        .frame(width: 240, height: app.sz(26))
                        .background(LegiTheme.surface(scheme))
                        .overlay(
                            RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                .stroke(LegiTheme.border(scheme), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))

                        if !vm.expandedSections.isEmpty {
                            Button("Tout replier") {
                                withAnimation(.easeInOut(duration: 0.16)) {
                                    vm.collapseAll()
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }

                    let filterQuery = vm.treeFilter.trimmingCharacters(in: .whitespacesAndNewlines)
                    let displayedRoots = vm.rootSections.filter { sec in
                        guard !filterQuery.isEmpty else { return true }
                        return sec.titre.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
                            .contains(filterQuery.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR")))
                    }

                    if displayedRoots.isEmpty {
                        Text(vm.rootSections.isEmpty ? "Aucune section disponible pour cette date." : "Aucune section ne correspond à « \(filterQuery) ».")
                            .font(.system(size: app.fsz(12.5)))
                            .foregroundColor(.secondary)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(LegiTheme.surface(scheme))
                            .overlay(
                                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                    } else {
                        VStack(alignment: .leading, spacing: 0) {
                            VStack(alignment: .leading, spacing: 2) {
                                ForEach(displayedRoots) { sec in
                                    CodeAccordionNodeView(
                                        section: sec,
                                        codeId: codeId,
                                        depth: 0,
                                        vm: vm
                                    )
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)

                            Divider()

                            HStack {
                                Button {
                                    withAnimation(.easeInOut(duration: 0.16)) {
                                        if vm.expandedSections.isEmpty {
                                            vm.expandRootSections(codeId: codeId, app: app)
                                        } else {
                                            vm.collapseAll()
                                        }
                                    }
                                } label: {
                                    Text(vm.expandedSections.isEmpty ? "+ Déplier les livres" : "− Tout replier")
                                        .font(.system(size: app.fsz(12), weight: .semibold))
                                        .foregroundColor(LegiTheme.accent(scheme))
                                }
                                .buttonStyle(.plain)

                                Spacer()

                                Text("Cliquez sur un carré pour plier / déplier")
                                    .font(.system(size: app.fsz(11)))
                                    .foregroundColor(.secondary)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(LegiTheme.surface(scheme).opacity(0.6))
                        }
                        .background(LegiTheme.canvas(scheme))
                        .overlay(
                            RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                .stroke(LegiTheme.border(scheme), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                    }
                }
                .padding(.top, 10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, app.showSidebar ? 28 : 20)
            .padding(.top, app.showSidebar ? 24 : 46)
            .padding(.bottom, 60)
        }
        .background(LegiTheme.canvas(scheme))
        .onAppear {
            vm.syncIfNeeded(codeId: codeId, app: app)
        }
        .onChange(of: codeId) { _, newId in
            vm.syncIfNeeded(codeId: newId, app: app)
        }
        .onChange(of: app.selectedIsoDate) { _, _ in
            vm.syncIfNeeded(codeId: codeId, app: app)
        }
        .onChange(of: app.showAbrogated) { _, _ in
            vm.syncIfNeeded(codeId: codeId, app: app)
        }
        .onChange(of: app.dbInfo?.dbPath ?? "") { _, _ in
            vm.syncIfNeeded(codeId: codeId, app: app)
        }
    }

    private func addQuickItem() {
        let sel = vm.selectedSuggestion
        let ok = app.addQuickAccessItem(
            codeId: codeId,
            num: sel?.num ?? vm.newNum,
            subtitle: vm.newSubtitle,
            targetCodeId: sel?.codeId,
            targetCodeCourt: sel?.codeCourt,
            articleId: sel?.id
        )
        if ok {
            vm.newNum = ""
            vm.newSubtitle = ""
            vm.selectedSuggestion = nil
            vm.suggestions = []
        }
    }

    private func addSuggestionDirectly(_ sug: ArticleSuggestion) {
        let desc = vm.newSubtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        app.addQuickAccessItem(
            codeId: codeId,
            num: sug.num,
            subtitle: desc.isEmpty ? sug.preview : desc,
            targetCodeId: sug.codeId,
            targetCodeCourt: sug.codeCourt,
            articleId: sug.id
        )
        vm.newNum = ""
        vm.newSubtitle = ""
        vm.selectedSuggestion = nil
        vm.suggestions = []
    }
}

// MARK: - Flow Layout for Enriched Article Chips (Proposition n°2)

private struct FlowChipLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0

        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                y += rowHeight + verticalSpacing
                x = 0
                rowHeight = 0
            }
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
            usedWidth = max(usedWidth, x - horizontalSpacing)
        }
        return CGSize(width: maxWidth.isFinite ? maxWidth : usedWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = bounds.minX
        var y: CGFloat = bounds.minY
        var rowHeight: CGFloat = 0

        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += rowHeight + verticalSpacing
                x = bounds.minX
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Légifrance-style Collapsible Code Tree Node (Proposition n°2 — Puces enrichies)

private struct CodeAccordionNodeView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme
    let section: SectionItem
    let codeId: String
    let depth: Int
    @ObservedObject var vm: CodeHomeViewModel

    private var isExpanded: Bool { vm.expandedSections.contains(section.id) }
    private var isAbrogated: Bool {
        section.etat == "ABROGE" || (!section.dateFin.isEmpty && section.dateFin != "2999-01-01" && section.dateFin <= app.selectedIsoDate)
    }

    var body: some View {
        let s = min(CGFloat(app.uiScale), 1.25)
        let boxSize: CGFloat = (18 * s).rounded()
        let guideInset: CGFloat = (boxSize / 2).rounded()
        let isLeaf = section.childSectionCount == 0
        let children = isExpanded ? (vm.childSectionsCache[section.id] ?? []) : []
        let articles = isExpanded ? (vm.sectionArticlesCache[section.id] ?? []) : []
        let highlightRow = isExpanded && isLeaf

        VStack(alignment: .leading, spacing: 0) {
            // En-tête de section (carré encadré Bleu France + chevron, façon Légifrance)
            HStack(alignment: .center, spacing: 8 * s) {
                if isLeaf && highlightRow {
                    Rectangle()
                        .fill(LegiTheme.accent(scheme))
                        .frame(width: 3, height: (18 * s).rounded())
                        .padding(.horizontal, (boxSize - 3) / 2)
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(LegiTheme.canvas(scheme))
                            .frame(width: boxSize, height: boxSize)
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .stroke(LegiTheme.accent(scheme), lineWidth: 1)
                            .frame(width: boxSize, height: boxSize)
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: (9 * s).rounded(), weight: .semibold))
                            .foregroundColor(LegiTheme.accent(scheme))
                    }
                }

                Text(section.titre)
                    .font(.system(size: app.fsz(depth == 0 ? 13.5 : 13), weight: .bold, design: app.readingFontDesign))
                    .foregroundColor(isAbrogated ? .secondary : .primary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 8)

                if section.articleCount > 0 {
                    Text("\(section.articleCount) art.")
                        .font(.system(size: app.fsz(10.5), weight: .semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(LegiTheme.accentSoft(scheme))
                        .foregroundColor(LegiTheme.accent(scheme))
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                }

                Button("Ouvrir la section →") {
                    app.openSection(codeId: codeId, sectionId: section.id, inNewTab: AppState.isCommandClick)
                }
                .buttonStyle(.plain)
                .font(.system(size: app.fsz(11.5), weight: .semibold))
                .foregroundColor(LegiTheme.accent(scheme))
            }
            .padding(.vertical, depth == 0 ? 7 : 5.5)
            .padding(.trailing, 8)
            .padding(.leading, highlightRow ? 4 : 0)
            .background(highlightRow ? LegiTheme.accentSoft(scheme) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.16)) {
                    vm.toggleSection(section, codeId: codeId, app: app)
                }
            }
            .contextMenu {
                Button("Ouvrir la section dans un nouvel onglet") {
                    app.openSection(codeId: codeId, sectionId: section.id, inNewTab: true)
                }
            }

            // Contenu déplié avec ligne verticale d'arborescence descendant sous le carré
            if isExpanded {
                VStack(alignment: .leading, spacing: 4) {
                    // Puces d'articles enrichies (Proposition n°2) — tous les articles apparaissent, y compris épinglés et récents
                    if !articles.isEmpty {
                        FlowChipLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                            ForEach(articles) { art in
                                let isBm = app.isBookmarked(art.id)
                                let hasNote = app.hasNote(codeId: art.codeId, num: art.num)
                                let preview = art.textePlain
                                    .replacingOccurrences(of: "\n", with: " ")
                                    .split(whereSeparator: { $0.isWhitespace })
                                    .joined(separator: " ")
                                    .prefix(160)

                                HStack(spacing: 5) {
                                    Text("Article \(art.num)")
                                        .font(.system(size: app.fsz(12), weight: .semibold))
                                        .foregroundColor(LegiTheme.accent(scheme))

                                    if isBm {
                                        Text("★")
                                            .font(.system(size: app.fsz(11), weight: .bold))
                                            .foregroundColor(.orange)
                                    }

                                    if hasNote {
                                        Text("Note")
                                            .font(.system(size: app.fsz(9.5), weight: .bold))
                                            .padding(.horizontal, 4.5)
                                            .padding(.vertical, 1)
                                            .background(LegiTheme.accentSoft(scheme))
                                            .foregroundColor(LegiTheme.accent(scheme))
                                            .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                                    }

                                    if art.etat != "VIGUEUR" && !art.etat.isEmpty {
                                        Circle()
                                            .fill(art.etat == "ABROGE" || art.etat == "PERIME" ? Color.red.opacity(0.75) : Color.orange.opacity(0.8))
                                            .frame(width: 5.5, height: 5.5)
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(LegiTheme.surface(scheme))
                                .overlay(
                                    RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous)
                                        .stroke(LegiTheme.border(scheme), lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                .contentShape(Rectangle())
                                .help(preview.isEmpty ? "Ouvrir l'article \(art.num)" : "Article \(art.num) — \(preview)…")
                                .onTapGesture {
                                    app.openArticle(id: art.id, forceNewTab: AppState.isCommandClick)
                                }
                                .contextMenu {
                                    Button("Ouvrir dans un nouvel onglet") {
                                        app.openArticle(id: art.id, forceNewTab: true)
                                    }
                                    Button("Ouvrir côte à côte") {
                                        app.openInSplitView(articleId: art.id)
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 6)
                    }

                    ForEach(children) { child in
                        CodeAccordionNodeView(
                            section: child,
                            codeId: codeId,
                            depth: depth + 1,
                            vm: vm
                        )
                    }

                    if articles.isEmpty && children.isEmpty {
                        Text("Aucun article ni sous-section directement dans cette rubrique à cette date.")
                            .font(.system(size: app.fsz(12)))
                            .foregroundColor(.secondary)
                            .padding(.vertical, 5)
                    }
                }
                .padding(.leading, 18)
                .padding(.top, 2)
                .padding(.bottom, 4)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(LegiTheme.border(scheme))
                        .frame(width: 1)
                        .padding(.leading, guideInset)
                }
            }
        }
    }
}

// MARK: - Section View

struct SectionView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme
    let detail: SectionDetail

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                BreadcrumbBar(code: detail.code, nodes: detail.breadcrumb)

                VStack(alignment: .leading, spacing: 5) {
                    Text(detail.section.titre)
                        .font(.system(size: app.fsz(24), weight: .heavy, design: app.readingFontDesign))
                        .tracking(-0.4)
                    Text("État au **\(LegiFormatters.formatDateFr(app.selectedIsoDate))** · \(detail.articles.count) article(s)")
                        .font(.system(size: app.fsz(13)))
                        .foregroundColor(.secondary)
                }

                if !detail.childSections.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 10)], spacing: 10) {
                        ForEach(detail.childSections) { sub in
                            HStack {
                                Text(sub.titre)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(LegiTheme.accent(scheme))
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.secondary)
                            }
                            .padding(13)
                            .background(LegiTheme.surface(scheme))
                            .overlay(
                                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                            .contentShape(Rectangle())
                            .onTapGesture {
                                app.openSection(codeId: detail.code.id, sectionId: sub.id, inNewTab: AppState.isCommandClick)
                            }
                            .contextMenu {
                                Button("Ouvrir dans un nouvel onglet") {
                                    app.openSection(codeId: detail.code.id, sectionId: sub.id, inNewTab: true)
                                }
                            }
                        }
                    }
                }

                if detail.articles.isEmpty && detail.childSections.isEmpty {
                    Text("Aucun article directement dans cette section à la date sélectionnée.")
                        .foregroundColor(.secondary)
                        .padding(.top, 8)
                } else {
                    ForEach(detail.articles) { art in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Article \(art.num)")
                                    .font(.system(size: app.fsz(15), weight: .bold))
                                    .foregroundColor(LegiTheme.accent(scheme))
                                Spacer()
                                if app.hasNote(codeId: art.codeId, num: art.num) {
                                    Text("Note")
                                        .font(.system(size: app.fsz(10), weight: .bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(LegiTheme.accentSoft(scheme))
                                        .foregroundColor(LegiTheme.accent(scheme))
                                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                }
                                StatusBadgeView(etat: art.etat)
                            }
                            Text(LegiFormatters.formatValidity(etat: art.etat, debut: art.dateDebut, fin: art.dateFin))
                                .font(.system(size: app.fsz(12)))
                                .foregroundColor(.secondary)
                            Text(art.textePlain)
                                .font(.system(size: app.fsz(13.5), design: app.readingFontDesign))
                                .lineLimit(4)
                                .foregroundColor(.primary.opacity(0.88))
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(LegiTheme.surface(scheme))
                        .overlay(
                            RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                .stroke(LegiTheme.border(scheme), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                        .contentShape(Rectangle())
                        .onTapGesture {
                            app.openArticle(id: art.id, forceNewTab: AppState.isCommandClick)
                        }
                        .contextMenu {
                            Button("Ouvrir dans un nouvel onglet") {
                                app.openArticle(id: art.id, forceNewTab: true)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, app.showSidebar ? 28 : 20)
            .padding(.top, app.showSidebar ? 24 : 46)
            .padding(.bottom, 60)
        }
        .background(LegiTheme.canvas(scheme))
    }
}

// MARK: - Search Results View

struct SearchResultsView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme
    let results: SearchResultSet

    var body: some View {
        let total = results.exactMatches.count + results.textMatches.count
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Résultats pour « \(results.query) »")
                        .font(.system(size: app.fsz(24), weight: .heavy))
                    HStack(spacing: 8) {
                        Text("\(total) résultat(s) hors ligne")
                            .font(.system(size: app.fsz(13)))
                            .foregroundColor(.secondary)
                        if let scopeTitle = results.sectionScopeTitle {
                            Text("Dans : \(scopeTitle)")
                                .font(.system(size: app.fsz(11), weight: .semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(LegiTheme.accentSoft(scheme))
                                .foregroundColor(LegiTheme.accent(scheme))
                                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                .lineLimit(1)
                            Button("Élargir à tout le code") {
                                app.searchInCurrentSectionOnly = false
                                app.runSearch(overrideIgnoreSection: true)
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: app.fsz(11.5), weight: .semibold))
                            .foregroundColor(LegiTheme.accent(scheme))
                        }
                    }
                }

                if !results.exactMatches.isEmpty {
                    Text("ACCÈS DIRECT PAR NUMÉRO")
                        .font(.system(size: app.fsz(11), weight: .bold))
                        .foregroundColor(.secondary)
                    ForEach(results.exactMatches) { hit in
                        hitCard(hit)
                    }
                }

                if !results.textMatches.isEmpty {
                    Text("OCCURRENCES DANS LE TEXTE")
                        .font(.system(size: app.fsz(11), weight: .bold))
                        .foregroundColor(.secondary)
                        .padding(.top, 6)
                    ForEach(results.textMatches) { hit in
                        hitCard(hit)
                    }
                }

                if total == 0 {
                    Text("Aucun résultat avec ces filtres. Essayez « Toutes les versions » ou importez la base complète DILA.")
                        .foregroundColor(.secondary)
                        .padding(.top, 8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, app.showSidebar ? 28 : 20)
            .padding(.top, app.showSidebar ? 24 : 46)
            .padding(.bottom, 60)
        }
        .background(LegiTheme.canvas(scheme))
    }

    @ViewBuilder
    private func hitCard(_ hit: SearchHit) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(hit.codeTitre) — Article \(hit.num)")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(LegiTheme.accent(scheme))
                Spacer()
                if app.hasNote(codeId: hit.codeId, num: hit.num) {
                    Text("Note")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(LegiTheme.accentSoft(scheme))
                        .foregroundColor(LegiTheme.accent(scheme))
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                }
                StatusBadgeView(etat: hit.etat)
            }
            Text(LegiFormatters.formatValidity(etat: hit.etat, debut: hit.dateDebut, fin: hit.dateFin))
                .font(.system(size: 12))
                .foregroundColor(.secondary)
            Text(highlightedSnippet(hit.snippet.isEmpty ? hit.textePlain : hit.snippet, tokens: results.tokens))
                .font(.system(size: 13.5))
                .lineLimit(3)
                .foregroundColor(.primary.opacity(0.85))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LegiTheme.surface(scheme))
        .overlay(
            RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                .stroke(LegiTheme.border(scheme), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture {
            app.openArticle(id: hit.id, forceNewTab: AppState.isCommandClick)
        }
        .contextMenu {
            Button("Ouvrir dans un nouvel onglet") {
                app.openArticle(id: hit.id, forceNewTab: true)
            }
            Button("Ouvrir côte à côte") {
                app.openInSplitView(articleId: hit.id)
            }
        }
    }

    private func highlightedSnippet(_ text: String, tokens: [String]) -> AttributedString {
        let preview = String(text.prefix(420))
        var attr = AttributedString(preview)
        let lowerPreview = preview.lowercased()
        for token in tokens where token.count >= 2 {
            let t = token.lowercased()
            var searchStart = lowerPreview.startIndex
            while let range = lowerPreview.range(of: t, options: [.diacriticInsensitive, .caseInsensitive], range: searchStart..<lowerPreview.endIndex) {
                if let attrStart = AttributedString.Index(range.lowerBound, within: attr),
                   let attrEnd = AttributedString.Index(range.upperBound, within: attr) {
                    attr[attrStart..<attrEnd].inlinePresentationIntent = .stronglyEmphasized
                    attr[attrStart..<attrEnd].backgroundColor = Color.yellow.opacity(scheme == .dark ? 0.30 : 0.45)
                }
                searchStart = range.upperBound
            }
        }
        return attr
    }
}

// MARK: - Bookmarks View

private final class BookmarksFilterModel: ObservableObject {
    @Published var selectedTag: String = "ALL"
}

struct BookmarksView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme
    @StateObject private var filter = BookmarksFilterModel()

    private var filteredBookmarks: [BookmarkItem] {
        guard filter.selectedTag != "ALL" else { return app.bookmarks }
        return app.bookmarks.filter { $0.tags.contains(filter.selectedTag) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Favoris")
                        .font(.system(size: app.fsz(28), weight: .heavy))
                    Text("\(filteredBookmarks.count) article(s) épinglé(s)")
                        .font(.system(size: app.fsz(13)))
                        .foregroundColor(.secondary)
                }

                if !app.allTags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            tagFilterChip("Tous", value: "ALL", active: filter.selectedTag == "ALL") {
                                filter.selectedTag = "ALL"
                            }
                            ForEach(app.allTags, id: \.self) { tag in
                                tagFilterChip(tag, value: tag, active: filter.selectedTag == tag) {
                                    filter.selectedTag = tag
                                }
                            }
                        }
                    }
                }

                if filteredBookmarks.isEmpty {
                    Text("Aucun favori dans cette sélection. Ouvrez un article puis cliquez sur Options ▾ → Ajouter aux favoris.")
                        .foregroundColor(.secondary)
                } else {
                    ForEach(filteredBookmarks) { bm in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(bm.codeTitre) — Article \(bm.num)")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundColor(LegiTheme.accent(scheme))
                                Text(LegiFormatters.formatValidity(etat: bm.etat, debut: bm.dateDebut, fin: bm.dateFin))
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                                if !bm.tags.isEmpty {
                                    HStack(spacing: 5) {
                                        ForEach(bm.tags, id: \.self) { t in
                                            Text(t)
                                                .font(.system(size: 10, weight: .bold))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(LegiTheme.accentSoft(scheme))
                                                .foregroundColor(LegiTheme.accent(scheme))
                                                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                        }
                                    }
                                }
                            }
                            Spacer()
                            StatusBadgeView(etat: bm.etat)
                        }
                        .padding(16)
                        .background(LegiTheme.surface(scheme))
                        .overlay(
                            RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                .stroke(LegiTheme.border(scheme), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                        .contentShape(Rectangle())
                        .onTapGesture {
                            app.openArticle(id: bm.articleId, forceNewTab: AppState.isCommandClick)
                        }
                        .contextMenu {
                            Button("Ouvrir dans un nouvel onglet") {
                                app.openArticle(id: bm.articleId, forceNewTab: true)
                            }
                            Button("Ouvrir côte à côte") {
                                app.openInSplitView(articleId: bm.articleId)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, app.showSidebar ? 28 : 20)
            .padding(.top, app.showSidebar ? 24 : 46)
            .padding(.bottom, 60)
        }
        .background(LegiTheme.canvas(scheme))
    }

    @ViewBuilder
    private func tagFilterChip(_ label: String, value: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 11.5, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(active ? LegiTheme.accent(scheme) : LegiTheme.surface(scheme))
                .foregroundColor(active ? (scheme == .dark ? .black : .white) : .primary)
                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Notes Overview

private final class NotesFilterModel: ObservableObject {
    @Published var filterText: String = ""
    @Published var selectedTag: String = "ALL"
}

struct NotesOverviewView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme
    @StateObject private var filterModel = NotesFilterModel()

    private var filteredNotes: [ArticleNote] {
        var all = app.notes.values.sorted { $0.updatedAt > $1.updatedAt }
        if filterModel.selectedTag != "ALL" {
            all = all.filter { $0.tags.contains(filterModel.selectedTag) }
        }
        let q = filterModel.filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return all }
        return all.filter { n in
            let blob = "\(n.codeTitre) \(n.num) \(n.paperRef) \(n.tags.joined(separator: " ")) \(n.content) \(n.jurisprudences.map { "\($0.ref) \($0.summary)" }.joined(separator: " "))".lowercased()
            return blob.contains(q)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Mes notes & jurisprudences")
                            .font(.system(size: app.fsz(28), weight: .heavy))
                        Text("\(app.notes.count) article(s) annoté(s) · Indépendants des mises à jour DILA")
                            .font(.system(size: app.fsz(13)))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    HStack(spacing: 8) {
                        Button {
                            app.isDallozBatchSheetOpen = true
                        } label: {
                            Label("Importer JS Dalloz", systemImage: "doc.on.clipboard")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(LegiTheme.accent(scheme))

                        if !filteredNotes.isEmpty {
                            Button {
                                let title = filterModel.selectedTag == "ALL"
                                    ? "Mes notes & jurisprudences"
                                    : "Collection — \(filterModel.selectedTag)"
                                app.exportNotesPDF(title: title, items: filteredNotes)
                            } label: {
                                Label("PDF", systemImage: "doc.richtext")
                            }
                            .buttonStyle(.bordered)
                        }

                        if !app.notes.isEmpty {
                            Button {
                                app.exportNotesMarkdown()
                            } label: {
                                Label("Markdown", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }

                if !app.allTags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            Button { filterModel.selectedTag = "ALL" } label: {
                                Text("Toutes")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(filterModel.selectedTag == "ALL" ? LegiTheme.accent(scheme) : LegiTheme.surface(scheme))
                                    .foregroundColor(filterModel.selectedTag == "ALL" ? (scheme == .dark ? .black : .white) : .primary)
                                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                            }
                            .buttonStyle(.plain)

                            ForEach(app.allTags, id: \.self) { tag in
                                Button { filterModel.selectedTag = tag } label: {
                                    Text(tag)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(filterModel.selectedTag == tag ? LegiTheme.accent(scheme) : LegiTheme.surface(scheme))
                                        .foregroundColor(filterModel.selectedTag == tag ? (scheme == .dark ? .black : .white) : .primary)
                                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                if !app.notes.isEmpty {
                    TextField("Filtrer mes notes et jurisprudences...", text: $filterModel.filterText)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 400)
                }

                if filteredNotes.isEmpty {
                    Text(app.notes.isEmpty ? "Aucune note pour l'instant. Ouvrez n'importe quel article pour y ajouter vos arrêts, références Dalloz et notes de cours." : "Aucune note ne correspond à ce filtre.")
                        .foregroundColor(.secondary)
                } else {
                    ForEach(filteredNotes) { note in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("\(note.codeTitre) — Article \(note.num)")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundColor(LegiTheme.accent(scheme))
                                Spacer()
                                ForEach(note.tags, id: \.self) { t in
                                    Text(t)
                                        .font(.system(size: 10.5, weight: .bold))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(LegiTheme.accentSoft(scheme))
                                        .foregroundColor(LegiTheme.accent(scheme))
                                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                }
                                if !note.paperRef.isEmpty {
                                    Text(note.paperRef)
                                        .font(.system(size: 11, weight: .semibold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 2.5)
                                        .background(LegiTheme.accentSoft(scheme))
                                        .foregroundColor(LegiTheme.accent(scheme))
                                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                }
                                if !note.jurisprudences.isEmpty {
                                    Text("\(note.jurisprudences.count) arrêt(s)")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(.secondary)
                                }
                            }

                            if !note.jurisprudences.isEmpty {
                                Text(note.jurisprudences.map { "\($0.ref)\($0.summary.isEmpty ? "" : " — \($0.summary)")" }.joined(separator: " · "))
                                    .font(.system(size: 12.5))
                                    .foregroundColor(.secondary)
                                    .lineLimit(2)
                            }

                            if !note.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text(note.content)
                                    .font(.system(size: 13))
                                    .lineLimit(3)
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(LegiTheme.surface(scheme))
                        .overlay(
                            RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                .stroke(LegiTheme.border(scheme), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                        .contentShape(Rectangle())
                        .onTapGesture {
                            app.openArticleByNum(codeId: note.codeId, num: note.num, forceNewTab: AppState.isCommandClick)
                        }
                        .contextMenu {
                            Button("Ouvrir dans un nouvel onglet") {
                                app.openArticleByNum(codeId: note.codeId, num: note.num, forceNewTab: true)
                            }
                            Button("Ouvrir côte à côte") {
                                app.openInSplitView(codeId: note.codeId, num: note.num)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, app.showSidebar ? 28 : 20)
            .padding(.top, app.showSidebar ? 24 : 46)
            .padding(.bottom, 60)
        }
        .background(LegiTheme.canvas(scheme))
    }
}

// MARK: - Database Management Sheet

struct DatabaseSheetView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Base de données hors ligne")
                        .font(.system(size: 17, weight: .bold))
                    Text("Code civil & Code pénal — SQLite natif")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button("Fermer") { dismiss() }
                    .buttonStyle(.bordered)
            }

            if let info = app.dbInfo {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(info.isFullDila ? Color.green : Color.orange)
                            .frame(width: 8, height: 8)
                        Text("Base active : **\(info.isFullDila ? "DILA LEGI officielle" : "Base de démonstration")**")
                    }
                    Text("Versions d'articles : **\(info.totalVersions)** (\(info.uniqueArticles) articles distincts)")
                    Text("Compilée le : \(info.buildDate)")
                    Text(info.dbPath)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                        .textSelection(.enabled)
                }
                .font(.system(size: 13))
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LegiTheme.surface(scheme))
                .overlay(
                    RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                        .stroke(LegiTheme.border(scheme), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
            }

            // Official DILA Open Data Import Card
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.doc.fill")
                        .foregroundColor(LegiTheme.accent(scheme))
                    Text("Import automatique — Base officielle DILA (LEGI)")
                        .font(.system(size: 13.5, weight: .bold))
                }

                Text("Sélectionnez les codes à inclure. L'archive déjà en cache est réutilisée automatiquement sans retéléchargement.")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 6)], alignment: .leading, spacing: 6) {
                    ForEach(allDilaCodeOptions) { opt in
                        let isChecked = app.selectedDilaCodeIds.contains(opt.id)
                        Toggle(isOn: Binding(
                            get: { isChecked },
                            set: { on in
                                if on {
                                    app.selectedDilaCodeIds.insert(opt.id)
                                } else if app.selectedDilaCodeIds.count > 1 {
                                    app.selectedDilaCodeIds.remove(opt.id)
                                }
                            }
                        )) {
                            Text(opt.titre)
                                .font(.system(size: 12))
                        }
                        .toggleStyle(.checkbox)
                        .disabled(app.isDilaImporting)
                    }
                }

                if app.isDilaImporting {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(app.dilaStageLabel)
                                .font(.system(size: 11.5, weight: .bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2.5)
                                .background(LegiTheme.accentSoft(scheme))
                                .foregroundColor(LegiTheme.accent(scheme))
                                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                            Spacer()
                            Text("\(Int(app.dilaImportPercent.rounded())) %")
                                .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                                .foregroundColor(LegiTheme.accent(scheme))
                        }

                        ProgressView(value: app.dilaImportPercent, total: 100)
                            .progressViewStyle(.linear)
                            .tint(LegiTheme.accent(scheme))

                        Text(app.dilaImportMessage)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.secondary)
                            .lineLimit(2)

                        HStack {
                            Text("Vous pouvez fermer cette fenêtre : l'import continue en arrière-plan.")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                            Spacer()
                            Button("Annuler", role: .destructive) {
                                app.cancelDilaImport()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                    .padding(12)
                    .background(LegiTheme.surface(scheme))
                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                } else {
                    if app.dilaImportSucceeded {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text(app.dilaImportMessage.isEmpty ? "Base officielle DILA importée et activée." : app.dilaImportMessage)
                                .font(.system(size: 12.5, weight: .medium))
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.green.opacity(scheme == .dark ? 0.18 : 0.11))
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                    }

                    if let err = app.dilaImportError {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.red)
                            Text(err)
                                .font(.system(size: 12))
                                .foregroundColor(.primary)
                                .textSelection(.enabled)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.red.opacity(scheme == .dark ? 0.2 : 0.1))
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                    }

                    HStack(spacing: 10) {
                        Button {
                            app.startDilaImport()
                        } label: {
                            Label(
                                (app.dbInfo?.isFullDila ?? false)
                                    ? "Mettre à jour la base officielle DILA"
                                    : "Télécharger et importer la base officielle DILA",
                                systemImage: "icloud.and.arrow.down"
                            )
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(LegiTheme.accent(scheme))

                        Button("Archive .tar.gz locale...") {
                            app.pickAndImportDilaArchive()
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(
                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                    .stroke(LegiTheme.accent(scheme).opacity(0.35), lineWidth: 1)
            )

            // Manual SQLite loader
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Charger un fichier codes.sqlite existant")
                        .font(.system(size: 13, weight: .bold))
                    Text("Copie directement une base déjà compilée dans Application Support.")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button("Choisir un fichier...") {
                    app.pickAndLoadSqlite()
                    dismiss()
                }
                .buttonStyle(.bordered)
                .disabled(app.isDilaImporting)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(
                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
            )
            // Personal Data Backup / Restore Card
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sauvegarde de mes données personnelles")
                        .font(.system(size: 13, weight: .bold))
                    Text("Notes, jurisprudences, favoris, tags et surlignages (compatible iCloud Drive).")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button("Exporter...") {
                    app.exportUserDataBackup()
                }
                .buttonStyle(.bordered)
                Button("Restaurer...") {
                    app.importUserDataBackup()
                }
                .buttonStyle(.bordered)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(
                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
            )

            // Judilibre & Smart AI Card
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("API Judilibre (Cour de cassation) & Assistant IA")
                        .font(.system(size: 13, weight: .bold))
                    Text(integrationsSubtitle)
                        .font(.system(size: 11.5))
                        .foregroundColor(app.isJudilibreConfigured ? LegiTheme.vigueurFg(scheme) : .secondary)
                }
                Spacer()
                Button("Configurer...") {
                    dismiss()
                    app.isIntegrationsSheetOpen = true
                }
                .buttonStyle(.bordered)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(
                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
            )

            // App Updates Card (GitHub Releases)
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mises à jour de LégiLocal (v\(app.updater.currentVersion))")
                        .font(.system(size: 13, weight: .bold))
                    Text(updateCardSubtitle)
                        .font(.system(size: 11.5))
                        .foregroundColor(app.updater.availableRelease != nil ? LegiTheme.accent(scheme) : .secondary)
                        .lineLimit(2)
                }
                Spacer()
                if case .checking = app.updater.phase {
                    ProgressView()
                        .controlSize(.small)
                } else if let rel = app.updater.availableRelease {
                    Button("Voir la MAJ \(rel.version)") {
                        dismiss()
                        app.updater.openUpdatePopupIfAvailable()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(LegiTheme.accent(scheme))
                } else {
                    Button("Vérifier") {
                        app.updater.checkForUpdates(manual: true)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(
                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
            )
        }
        .padding(22)
        .frame(width: 620)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var integrationsSubtitle: String {
        var parts: [String] = []
        parts.append(app.isJudilibreConfigured ? "Judilibre connectée" : "Judilibre non configurée")
        if app.isSmartClipboardWatchEnabled { parts.append("Veille JS active") }
        if app.isGeminiConfigured { parts.append("Gemini active") }
        return parts.joined(separator: " · ")
    }

    private var updateCardSubtitle: String {
        if let msg = app.updater.statusMessage, !msg.isEmpty {
            return msg
        }
        if let rel = app.updater.availableRelease {
            return "Nouvelle version \(rel.version) disponible (\(rel.publishedDateFr))."
        }
        return "Vérification automatique via GitHub Releases."
    }
}

// MARK: - Split View Pane (Vue côte à côte harmonisée)

private final class SplitPaneViewModel: ObservableObject {
    @Published var jumpNum: String = ""
    @Published var currentSelection: NSRange = NSRange(location: 0, length: 0)
}

struct SplitArticlePaneView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme
    @StateObject private var vm = SplitPaneViewModel()
    let detail: ArticleDetail

    private var displayLawText: String {
        let paragraphs = detail.article.textePlain
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return paragraphs.isEmpty ? "Aucun texte disponible pour cette version." : paragraphs.joined(separator: "\n\n")
    }

    var body: some View {
        let articleHighlights = app.highlightsFor(articleId: detail.article.id)

        VStack(alignment: .leading, spacing: 0) {
            // Compact top toolbar
            HStack(spacing: 8) {
                Text("CÔTÉ À CÔTÉ")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.5)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(LegiTheme.accentSoft(scheme))
                    .foregroundColor(LegiTheme.accent(scheme))
                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))

                TextField("Aller à l'art...", text: $vm.jumpNum)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .padding(.horizontal, 8)
                    .frame(width: 112, height: 24)
                    .background(LegiTheme.canvas(scheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                            .stroke(LegiTheme.border(scheme), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                    .onSubmit {
                        let target = vm.jumpNum.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !target.isEmpty else { return }
                        app.openInSplitView(codeId: detail.article.codeId, num: target)
                        vm.jumpNum = ""
                    }

                Spacer()

                if app.currentArticle != nil {
                    Button {
                        app.swapSplitWithMain()
                    } label: {
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.system(size: 11, weight: .semibold))
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .help("Permuter avec l'article de gauche")
                }

                Button {
                    let cite = app.formattedCitation(for: detail, includeText: true)
                    app.copyText(cite, toast: "Citation copiée.")
                } label: {
                    Image(systemName: "quote.bubble")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help("Copier avec référence juridique")

                Button {
                    app.openArticle(id: detail.article.id)
                    app.closeSplitView()
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help("Ouvrir dans la vue principale")

                Button {
                    app.closeSplitView()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 22, height: 22)
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Fermer la vue côte à côte")
            }
            .padding(.horizontal, 16)
            .frame(height: 40)
            .background(LegiTheme.surface(scheme))
            .overlay(alignment: .bottom) {
                Rectangle().fill(LegiTheme.accent(scheme)).frame(height: 2)
            }

            // Editorial body matching ArticleView (Proposition B)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    BreadcrumbBar(code: detail.code, nodes: detail.breadcrumb)

                    // Elevated Statutory Card identical to ArticleView (Proposition B)
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                Text("Article \(detail.article.num)")
                                    .font(.system(size: app.fsz(20), weight: .bold))
                                    .foregroundColor(LegiTheme.accent(scheme))
                                Spacer()
                                Text(detail.article.id)
                                    .font(.system(size: app.fsz(10), design: .monospaced))
                                    .foregroundColor(.secondary.opacity(0.8))
                            }

                            let badgeText = (detail.article.etat == "VIGUEUR" && !detail.article.dateDebut.isEmpty)
                                ? "EN VIGUEUR DEPUIS LE \(LegiFormatters.formatDateFr(detail.article.dateDebut).uppercased())"
                                : LegiFormatters.formatValidity(etat: detail.article.etat, debut: detail.article.dateDebut, fin: detail.article.dateFin).uppercased()
                            StatusBadgeView(etat: detail.article.etat, customText: badgeText.isEmpty ? nil : badgeText)

                            if let mod = detail.versions.first(where: { $0.id == detail.article.id })?.modifier, !mod.isEmpty {
                                Text(mod)
                                    .font(.system(size: app.fsz(12), weight: .medium))
                                    .foregroundColor(LegiTheme.accent(scheme))
                                    .lineLimit(2)
                            }
                        }

                        HighlightableTextView(
                            text: displayLawText,
                            highlights: articleHighlights,
                            activeTool: .none,
                            colorScheme: scheme,
                            fontSize: CGFloat(app.readingFontSize),
                            fontStyle: app.readingFontStyle,
                            onApplyColor: { range, color in
                                app.applyHighlight(articleId: detail.article.id, range: range, color: color)
                            },
                            onEraseRange: { range in
                                app.removeHighlight(articleId: detail.article.id, range: range)
                            },
                            onEraseAtIndex: { idx in
                                app.removeHighlightAt(articleId: detail.article.id, charIndex: idx)
                            },
                            onSelectionChanged: { sel in
                                vm.currentSelection = sel
                            },
                            onOpenArticleRef: { refNum, targetCodeId, forceNewTab in
                                if forceNewTab {
                                    app.openArticleReference(num: refNum, targetCodeId: targetCodeId, fallbackCodeId: detail.article.codeId, forceNewTab: true)
                                } else {
                                    app.openInSplitView(codeId: targetCodeId ?? detail.article.codeId, num: refNum)
                                }
                            }
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 22)
                    .padding(.vertical, 20)
                    .background(LegiTheme.lawCardBackground(scheme))
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(LegiTheme.accent(scheme))
                            .frame(width: 4)
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                            .stroke(LegiTheme.lawCardBorder(scheme), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                    .shadow(color: LegiTheme.lawCardShadow(scheme), radius: 8, x: 0, y: 3)

                    // Official Nota (if present)
                    let notaPlain = LegiFormatters.stripHtml(detail.article.notaHtml)
                    if !notaPlain.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("NOTA OFFICIEL")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundColor(.secondary)
                            Text(notaPlain)
                                .font(.system(size: 12.5))
                                .foregroundColor(.secondary)
                                .lineSpacing(4)
                                .textSelection(.enabled)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(LegiTheme.surface(scheme))
                        .overlay(alignment: .leading) {
                            Rectangle().fill(Color.secondary.opacity(0.45)).frame(width: 3)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
                .padding(.bottom, 32)
            }
            .background(LegiTheme.canvas(scheme))
        }
        .background(LegiTheme.canvas(scheme))
    }
}

// MARK: - Dalloz Batch Import Sheet

private final class DallozBatchViewModel: ObservableObject {
    @Published var codeId: String = LegiCodeID.civil
    @Published var rawText: String = ""
    @Published var resultMessage: String?
}

struct DallozBatchImportSheetView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @StateObject private var vm = DallozBatchViewModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Importer des jurisprudences Dalloz")
                        .font(.system(size: 17, weight: .bold))
                    Text("Collez un extrait multi-articles copié depuis Dalloz en ligne (ou chargez un fichier .txt / .html).")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button("Fermer") { dismiss() }
                    .buttonStyle(.bordered)
            }

            HStack(spacing: 12) {
                Text("Code cible :")
                    .font(.system(size: 12.5, weight: .semibold))
                Picker("", selection: $vm.codeId) {
                    if app.availableCodes.isEmpty {
                        Text("Code civil").tag(LegiCodeID.civil)
                        Text("Code pénal").tag(LegiCodeID.penal)
                    } else {
                        ForEach(app.availableCodes) { c in
                            Text(c.titre).tag(c.id)
                        }
                    }
                }
                .labelsHidden()
                .frame(width: 240)

                Spacer()

                Button("Charger un fichier...") {
                    pickFile()
                }
                .buttonStyle(.bordered)
            }

            TextEditor(text: $vm.rawText)
                .font(.system(size: 12.5, design: .monospaced))
                .frame(minHeight: 220)
                .overlay(
                    RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                        .stroke(LegiTheme.border(scheme), lineWidth: 1)
                )

            Text("Format reconnu automatiquement : titres « Art. 1240 », « Article 1104 » suivis des arrêts Dalloz (puces ●, Cass. civ., Com., Crim., Ass. plén., CE, etc.).")
                .font(.system(size: 11.5))
                .foregroundColor(.secondary)

            HStack(spacing: 8) {
                Text("Portail Dalloz (ENT/proxy) :")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.secondary)
                TextField("https://www.dalloz.fr", text: $app.dallozBaseURL)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11.5, design: .monospaced))
            }

            if let msg = vm.resultMessage {
                Text(msg)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(msg.hasPrefix("Aucun") ? .orange : .green)
            }

            HStack {
                Spacer()
                Button("Analyser et importer") {
                    let res = app.importDallozBatch(rawText: vm.rawText, codeId: vm.codeId)
                    if res.entriesCount > 0 {
                        vm.resultMessage = "Importé : \(res.entriesCount) arrêt(s) ventilé(s) sur \(res.articlesCount) article(s)."
                    } else {
                        vm.resultMessage = "Aucun bloc « Art. XXX » + arrêt détecté dans le texte."
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(LegiTheme.accent(scheme))
                .disabled(vm.rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 620)
        .onAppear {
            vm.codeId = app.activeCodeId
        }
    }

    private func pickFile() {
        let panel = NSOpenPanel()
        panel.title = "Choisir un export Dalloz (.txt, .md, .html)"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url,
           let content = try? String(contentsOf: url, encoding: .utf8) {
            vm.rawText = content
        }
    }
}
