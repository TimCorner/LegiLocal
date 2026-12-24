import SwiftUI

private final class ArticleViewModel: ObservableObject {
    @Published var draftNote: ArticleNote?
    @Published var newJpRef: String = ""
    @Published var newJpSummary: String = ""
    @Published var newTagText: String = ""
    @Published var savedFlash: Bool = false
    @Published var showLiens: Bool = false
    @Published var liensTab: Int = 0
    @Published var isNotesExpanded: Bool = false
    @Published var isJudilibreExpanded: Bool = false
    @Published var showHighlighterBar: Bool = false
    @Published var activeTool: HighlighterTool = .none
    @Published var currentSelection: NSRange = NSRange(location: 0, length: 0)
}

struct ArticleView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme
    let detail: ArticleDetail
    let notFoundAtDate: String?

    @StateObject private var vm = ArticleViewModel()

    private var article: ArticleItem { detail.article }
    private var isHistorical: Bool { article.etat != "VIGUEUR" }
    private var currentVigueur: ArticleVersion? { detail.versions.first(where: { $0.etat == "VIGUEUR" }) }
    private var activeModifier: String {
        detail.versions.first(where: { $0.id == article.id })?.modifier ?? ""
    }

    private var headerBadgeText: String {
        if article.etat == "VIGUEUR" && !article.dateDebut.isEmpty {
            return "EN VIGUEUR DEPUIS LE \(LegiFormatters.formatDateFr(article.dateDebut).uppercased())"
        }
        let val = LegiFormatters.formatValidity(etat: article.etat, debut: article.dateDebut, fin: article.dateFin)
        return val.isEmpty ? article.etat : val.uppercased()
    }

    private var displayLawText: String {
        let paragraphs = article.textePlain
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return paragraphs.isEmpty ? "Aucun texte disponible pour cette version." : paragraphs.joined(separator: "\n\n")
    }

    var body: some View {
        let articleHighlights = app.highlightsFor(articleId: article.id)
        let activeNote = vm.draftNote ?? app.noteFor(detail: detail)

        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // Institutional DSFR × macOS Header (separated by iconic 2pt Bleu France horizontal rule)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top, spacing: 14) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(detail.code.titre)
                                    .font(.system(size: app.fsz(19), weight: .heavy))
                                    .tracking(-0.3)

                                StatusBadgeView(
                                    etat: "VIGUEUR",
                                    customText: "EN VIGUEUR AU \(LegiFormatters.formatDateFr(app.selectedIsoDate).uppercased())"
                                )

                                BreadcrumbBar(code: detail.code, nodes: detail.breadcrumb)
                            }

                            Spacer()

                            VStack(alignment: .trailing, spacing: 10) {
                                Menu {
                                    Button {
                                        app.copyText(article.textePlain, toast: "Texte de l'article copié.")
                                    } label: {
                                        Label("Copier le texte", systemImage: "doc.on.doc")
                                    }

                                    Button {
                                        let ref = app.formattedCitation(for: detail, includeText: false)
                                        app.copyText(ref, toast: "Citation courte copiée.")
                                    } label: {
                                        Label("Copier la citation courte", systemImage: "text.quote")
                                    }

                                    Button {
                                        let ref = app.formattedCitation(for: detail, includeText: true)
                                        app.copyText(ref, toast: "Copié avec référence juridique.")
                                    } label: {
                                        Label("Copier avec référence juridique", systemImage: "quote.bubble")
                                    }

                                    Button {
                                        app.openInSplitView(articleId: article.id)
                                    } label: {
                                        Label("Ouvrir côte à côte (Split View)", systemImage: "rectangle.split.2x1")
                                    }

                                    Button {
                                        app.exportArticlePDF(detail: detail)
                                    } label: {
                                        Label("Exporter en fiche PDF...", systemImage: "doc.richtext")
                                    }

                                    Divider()

                                    Menu {
                                        Button("Ouvrir le code sur Dalloz.fr") {
                                            app.openOnDalloz(detail: detail)
                                        }
                                        if let url = ExternalLegalLinks.judilibreURL(codeTitre: detail.code.titre, num: article.num) {
                                            Button("Judilibre (Cour de cassation)") {
                                                NSWorkspace.shared.open(url)
                                            }
                                        }
                                        if let url = ExternalLegalLinks.legifranceURL(articleId: article.id) {
                                            Button("Ouvrir sur Légifrance") {
                                                NSWorkspace.shared.open(url)
                                            }
                                        }
                                    } label: {
                                        Label("Ouvrir en ligne", systemImage: "globe")
                                    }

                                    Divider()

                                    Button {
                                        app.toggleBookmark(for: detail)
                                    } label: {
                                        let isBm = app.isBookmarked(article.id)
                                        Label(isBm ? "Retirer des favoris" : "Ajouter aux favoris", systemImage: isBm ? "star.fill" : "star")
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        Text("Options")
                                            .font(.system(size: 12, weight: .semibold))
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 9.5, weight: .bold))
                                    }
                                    .foregroundColor(LegiTheme.accent(scheme))
                                    .padding(.horizontal, 10)
                                    .frame(height: 26)
                                    .background(LegiTheme.canvas(scheme))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                            .stroke(LegiTheme.border(scheme), lineWidth: 1)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                                }
                                .menuStyle(.borderlessButton)
                                .fixedSize()

                                HStack(spacing: 6) {
                                    Button {
                                        app.isDatePopoverOpen = true
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "checkmark.circle")
                                                .font(.system(size: 12, weight: .semibold))
                                            Text(app.isTodaySelected ? "Version à la date d'aujourd'hui" : "Version au \(LegiFormatters.formatShortDateFr(app.selectedIsoDate))")
                                                .font(.system(size: 12, weight: .semibold))
                                        }
                                        .padding(.horizontal, 12)
                                        .frame(height: 30)
                                        .background(LegiTheme.accent(scheme))
                                        .foregroundColor(scheme == .dark ? .black : .white)
                                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        app.exportArticlePDF(detail: detail)
                                    } label: {
                                        Image(systemName: "printer")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundColor(LegiTheme.accent(scheme))
                                            .frame(width: 30, height: 30)
                                            .background(LegiTheme.canvas(scheme))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
                                            )
                                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                    .help("Exporter en fiche PDF")

                                    Button {
                                        let ref = app.formattedCitation(for: detail, includeText: true)
                                        app.copyText(ref, toast: "Copié avec référence juridique.")
                                    } label: {
                                        Image(systemName: "doc.on.doc")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundColor(LegiTheme.accent(scheme))
                                            .frame(width: 30, height: 30)
                                            .background(LegiTheme.canvas(scheme))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
                                            )
                                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                    .help("Copier avec référence juridique")
                                }
                            }
                        }

                        // < Article précédent  –  Article suivant >
                        HStack(spacing: 10) {
                            Button {
                                if let prev = detail.prevArticle { app.openArticle(id: prev.id) }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 10, weight: .bold))
                                    Text("Article précédent")
                                }
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(detail.prevArticle == nil ? .secondary.opacity(0.45) : LegiTheme.accent(scheme))
                            }
                            .buttonStyle(.plain)
                            .disabled(detail.prevArticle == nil)

                            Text("–")
                                .foregroundColor(.secondary.opacity(0.5))

                            Button {
                                if let next = detail.nextArticle { app.openArticle(id: next.id) }
                            } label: {
                                HStack(spacing: 4) {
                                    Text("Article suivant")
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 10, weight: .bold))
                                }
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(detail.nextArticle == nil ? .secondary.opacity(0.45) : LegiTheme.accent(scheme))
                            }
                            .buttonStyle(.plain)
                            .disabled(detail.nextArticle == nil)

                            Spacer()
                        }
                        .padding(.top, 2)
                    }
                    .padding(.horizontal, app.showSidebar ? 26 : 20)
                    .padding(.top, (!app.showSidebar || !app.showVersionsPanel) ? 44 : 18)
                    .padding(.bottom, 14)
                    .background(LegiTheme.canvas(scheme))
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(LegiTheme.accent(scheme))
                            .frame(height: 2)
                    }

                    // Main Content Stack
                    VStack(alignment: .leading, spacing: 16) {
                        // Optional notice if no version existed at selected date
                        if let nf = notFoundAtDate {
                            HStack(spacing: 12) {
                                Image(systemName: "info.circle.fill")
                                    .foregroundColor(.orange)
                                Text("Aucune version de l'article \(article.num) n'était en vigueur le **\(LegiFormatters.formatDateFr(nf))**. Version affichée : \(LegiFormatters.formatValidity(etat: article.etat, debut: article.dateDebut, fin: article.dateFin)).")
                                    .font(.system(size: 13))
                                Spacer()
                            }
                            .padding(12)
                            .background(Color.orange.opacity(scheme == .dark ? 0.16 : 0.11))
                            .overlay(
                                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                    .stroke(Color.orange.opacity(0.35), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                        }

                        // Historical version banner
                        if isHistorical {
                            HStack(spacing: 12) {
                                Image(systemName: "clock.arrow.circlepath")
                                    .foregroundColor(.orange)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Version historique (\(article.etat.isEmpty ? "Ancienne version" : article.etat))")
                                        .font(.system(size: 13, weight: .bold))
                                    Text(LegiFormatters.formatValidity(etat: article.etat, debut: article.dateDebut, fin: article.dateFin))
                                        .font(.system(size: 12.5))
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                if let vig = currentVigueur {
                                    Button("Voir la version en vigueur") {
                                        app.openArticle(id: vig.id, skipTab: true)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(LegiTheme.accent(scheme))
                                    .controlSize(.small)
                                }
                            }
                            .padding(12)
                            .background(Color.orange.opacity(scheme == .dark ? 0.16 : 0.11))
                            .overlay(
                                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                    .stroke(Color.orange.opacity(0.35), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                        }

                        // Filiation / Concordance banner (ex-art. <-> nouvel art.)
                        if !detail.filiations.isEmpty {
                            filiationBanner
                        }

                        // Proposition B Editorial Statutory Text Card (4pt radius + 4pt Bleu France Left Bar)
                        VStack(alignment: .leading, spacing: 0) {
                            if vm.showHighlighterBar {
                                highlighterToolbar(highlightsCount: articleHighlights.count)
                                Divider()
                            }

                            VStack(alignment: .leading, spacing: 14) {
                                // Internal Légifrance Article Header
                                VStack(alignment: .leading, spacing: 7) {
                                    HStack(alignment: .firstTextBaseline) {
                                        Text("Article \(article.num)")
                                            .font(.system(size: app.fsz(21), weight: .bold))
                                            .foregroundColor(LegiTheme.accent(scheme))
                                        Spacer()
                                        Text(article.id)
                                            .font(.system(size: app.fsz(10.5), design: .monospaced))
                                            .foregroundColor(.secondary.opacity(0.8))
                                    }

                                    StatusBadgeView(etat: article.etat, customText: headerBadgeText)

                                    if !activeModifier.isEmpty {
                                        Text(activeModifier)
                                            .font(.system(size: app.fsz(12.5), weight: .medium))
                                            .foregroundColor(LegiTheme.accent(scheme))
                                            .lineLimit(2)
                                    }
                                }

                                HighlightableTextView(
                                    text: displayLawText,
                                    highlights: articleHighlights,
                                    activeTool: vm.activeTool,
                                    colorScheme: scheme,
                                    fontSize: CGFloat(app.readingFontSize),
                                    fontStyle: app.readingFontStyle,
                                    onApplyColor: { range, color in
                                        app.applyHighlight(articleId: article.id, range: range, color: color)
                                    },
                                    onEraseRange: { range in
                                        app.removeHighlight(articleId: article.id, range: range)
                                    },
                                    onEraseAtIndex: { idx in
                                        app.removeHighlightAt(articleId: article.id, charIndex: idx)
                                    },
                                    onSelectionChanged: { sel in
                                        vm.currentSelection = sel
                                    },
                                    onOpenArticleRef: { refNum, targetCodeId, forceNewTab in
                                        app.openArticleReference(num: refNum, targetCodeId: targetCodeId, fallbackCodeId: article.codeId, forceNewTab: forceNewTab)
                                    }
                                )
                                .frame(maxWidth: .infinity, alignment: .leading)

                                // Row of DSFR Rectangular Outlined Buttons directly below statutory text
                                HStack(spacing: 8) {
                                    DsfrOutlineButton(
                                        title: "Voir les versions",
                                        icon: "clock",
                                        isActive: app.showVersionsPanel
                                    ) {
                                        withAnimation(.easeInOut(duration: 0.18)) {
                                            app.showVersionsPanel.toggle()
                                        }
                                    }

                                    if detail.versions.count > 1 {
                                        DsfrOutlineButton(
                                            title: "Comparer les versions",
                                            icon: "arrow.left.arrow.right",
                                            isActive: app.isDiffOpen
                                        ) {
                                            app.toggleDiff()
                                            if app.isDiffOpen {
                                                withAnimation { proxy.scrollTo("diff-anchor", anchor: .top) }
                                            }
                                        }
                                    }

                                    if !detail.liens.isEmpty {
                                        DsfrOutlineButton(
                                            title: "Textes liés",
                                            icon: "list.bullet",
                                            isActive: vm.showLiens
                                        ) {
                                            withAnimation(.easeInOut(duration: 0.18)) {
                                                vm.showLiens.toggle()
                                            }
                                            if vm.showLiens {
                                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                                                    withAnimation { proxy.scrollTo("liens-anchor", anchor: .top) }
                                                }
                                            }
                                        }
                                    }

                                    DsfrOutlineButton(
                                        title: activeNote.jurisprudences.isEmpty ? "Mes notes" : "Mes notes (\(activeNote.jurisprudences.count))",
                                        icon: "note.text",
                                        isActive: vm.isNotesExpanded
                                    ) {
                                        withAnimation(.easeInOut(duration: 0.18)) {
                                            vm.isNotesExpanded.toggle()
                                        }
                                        if vm.isNotesExpanded {
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                                                withAnimation { proxy.scrollTo("notes-anchor", anchor: .top) }
                                            }
                                        }
                                    }

                                    DsfrOutlineButton(
                                        title: {
                                            let c = app.judilibreDecisionsFor(detail: detail).count
                                            return c > 0 ? "Judilibre (\(c))" : "Judilibre"
                                        }(),
                                        icon: "building.columns",
                                        isActive: vm.isJudilibreExpanded
                                    ) {
                                        withAnimation(.easeInOut(duration: 0.18)) {
                                            vm.isJudilibreExpanded.toggle()
                                        }
                                        if vm.isJudilibreExpanded {
                                            app.loadJudilibreForArticle(detail)
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                                                withAnimation { proxy.scrollTo("judilibre-anchor", anchor: .top) }
                                            }
                                        }
                                    }

                                    DsfrOutlineButton(
                                        title: articleHighlights.isEmpty ? "Surligner" : "Surligner (\(articleHighlights.count))",
                                        icon: "highlighter",
                                        isActive: vm.showHighlighterBar
                                    ) {
                                        withAnimation(.easeInOut(duration: 0.16)) {
                                            vm.showHighlighterBar.toggle()
                                            if vm.showHighlighterBar && vm.activeTool == .none {
                                                vm.activeTool = .color(.yellow)
                                            } else if !vm.showHighlighterBar {
                                                vm.activeTool = .none
                                            }
                                        }
                                    }

                                    Spacer(minLength: 0)
                                }
                                .padding(.top, 4)
                            }
                            .padding(.horizontal, 26)
                            .padding(.vertical, 22)
                        }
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

                        // Inline Word-Level Diff Comparator
                        if app.isDiffOpen && detail.versions.count > 1 {
                            DiffComparatorBox(detail: detail)
                                .id("diff-anchor")
                        }

                        // Official Nota (if present)
                        let notaPlain = LegiFormatters.stripHtml(article.notaHtml)
                        if !notaPlain.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("NOTA OFFICIEL")
                                    .font(.system(size: app.fsz(10.5), weight: .bold))
                                    .foregroundColor(.secondary)
                                Text(notaPlain)
                                    .font(.system(size: app.fsz(13)))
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

                        // Collapsible Card 1: Mes notes & jurisprudences
                        notesCard
                            .id("notes-anchor")

                        // Collapsible Card 2: Jurisprudence officielle Judilibre (Cour de cassation)
                        judilibreCard
                            .id("judilibre-anchor")

                        // Collapsible Card 3: Liens législatifs & Rétroliens
                        if !detail.liens.isEmpty || !detail.backlinks.isEmpty {
                            liensCard
                                .id("liens-anchor")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, app.showSidebar ? 26 : 20)
                    .padding(.top, 18)
                    .padding(.bottom, 64)
                }
            }
        }
        .background(LegiTheme.canvas(scheme))
        .onAppear { loadDraftNote() }
        .onChange(of: detail.article.id) { _, _ in
            loadDraftNote()
            vm.showLiens = false
            vm.isNotesExpanded = false
            vm.isJudilibreExpanded = false
            vm.currentSelection = NSRange(location: 0, length: 0)
        }
    }

    // MARK: - Inline Highlighter Toolbar

    @ViewBuilder
    private func highlighterToolbar(highlightsCount: Int) -> some View {
        HStack(spacing: 10) {
            Text("Mode fluo :")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.secondary)

            HStack(spacing: 6) {
                ForEach(HighlightColor.allCases) { color in
                    let isSelected = (vm.activeTool == .color(color))
                    Button {
                        if vm.currentSelection.length > 0 {
                            app.applyHighlight(articleId: article.id, range: vm.currentSelection, color: color)
                            vm.currentSelection = NSRange(location: 0, length: 0)
                        }
                        vm.activeTool = .color(color)
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(LegiTheme.swatchColor(color))
                                .frame(width: 12, height: 12)
                                .overlay(Circle().stroke(Color.black.opacity(0.18), lineWidth: 0.8))
                            Text(color.label)
                                .font(.system(size: 11.5, weight: isSelected ? .bold : .medium))
                        }
                        .padding(.horizontal, 9)
                        .frame(height: 26)
                        .background(isSelected ? LegiTheme.accentSoft(scheme) : LegiTheme.canvas(scheme))
                        .foregroundColor(isSelected ? LegiTheme.accent(scheme) : .primary)
                        .overlay(
                            RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous)
                                .stroke(isSelected ? LegiTheme.accent(scheme) : LegiTheme.border(scheme), lineWidth: isSelected ? 1.3 : 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                // Eraser tool
                let isEraser = (vm.activeTool == .eraser)
                Button {
                    if vm.currentSelection.length > 0 {
                        app.removeHighlight(articleId: article.id, range: vm.currentSelection)
                        vm.currentSelection = NSRange(location: 0, length: 0)
                    }
                    vm.activeTool = isEraser ? .none : .eraser
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "eraser")
                            .font(.system(size: 11.5))
                        Text("Gomme")
                            .font(.system(size: 11.5, weight: isEraser ? .bold : .medium))
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 26)
                    .background(isEraser ? Color.red.opacity(0.14) : LegiTheme.canvas(scheme))
                    .foregroundColor(isEraser ? .red : .primary)
                    .overlay(
                        RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous)
                            .stroke(isEraser ? Color.red.opacity(0.5) : LegiTheme.border(scheme), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Cliquez ou sélectionnez un passage fluoté pour l'effacer")
            }

            Spacer()

            Text(vm.activeTool == .eraser ? "Cliquez sur un surlignage" : "Sélectionnez du texte pour fluoter")
                .font(.system(size: 11))
                .foregroundColor(.secondary)

            if highlightsCount > 0 {
                Button("Tout effacer") {
                    app.clearHighlights(articleId: article.id)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(.red.opacity(0.85))
            }

            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    vm.showHighlighterBar = false
                    vm.activeTool = .none
                }
            } label: {
                Text("Terminer")
                    .font(.system(size: 11.5, weight: .semibold))
                    .padding(.horizontal, 9)
                    .frame(height: 25)
                    .background(LegiTheme.canvas(scheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous)
                            .stroke(LegiTheme.border(scheme), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(LegiTheme.surface(scheme))
    }

    // MARK: - Filiation Banner (ex-art. <-> nouvel art.)

    @ViewBuilder
    private var filiationBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(detail.filiations) { item in
                HStack(spacing: 8) {
                    Image(systemName: "arrow.triangle.branch")
                        .font(.system(size: app.fsz(11.5), weight: .bold))
                        .foregroundColor(LegiTheme.accent(scheme))

                    Text(item.badgeLabel.uppercased())
                        .font(.system(size: app.fsz(9.5), weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(LegiTheme.accent(scheme).opacity(0.14))
                        .foregroundColor(LegiTheme.accent(scheme))
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))

                    Text("Art. \(item.targetNum)\(item.targetCodeCourt.isEmpty ? "" : " (\(item.targetCodeCourt))")")
                        .font(.system(size: app.fsz(12.5), weight: .bold))
                        .foregroundColor(LegiTheme.accent(scheme))

                    if !item.note.isEmpty {
                        Text("— \(item.note)")
                            .font(.system(size: app.fsz(12)))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    Button("Ouvrir") {
                        if let tid = item.targetArticleId {
                            app.openArticle(id: tid, forceNewTab: AppState.isCommandClick)
                        } else {
                            app.openArticleReference(num: item.targetNum, targetCodeId: item.targetCodeId, fallbackCodeId: article.codeId, forceNewTab: AppState.isCommandClick)
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                    Button("Côte à côte") {
                        if let tid = item.targetArticleId {
                            app.openInSplitView(articleId: tid)
                        } else {
                            app.openInSplitView(codeId: item.targetCodeId, num: item.targetNum)
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LegiTheme.accentSoft(scheme))
        .overlay(alignment: .leading) {
            Rectangle().fill(LegiTheme.accent(scheme)).frame(width: 3)
        }
        .overlay(
            RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                .stroke(LegiTheme.accent(scheme).opacity(0.28), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
    }

    // MARK: - Collapsible Card 1: Notes & Jurisprudences

    @ViewBuilder
    private var notesCard: some View {
        if let note = vm.draftNote {
            let hasTextNote = !note.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasPaperRef = !note.paperRef.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let anachronismCount = note.jurisprudences.filter { jp in
                if case .anteriorToVersion = DallozParser.evaluateChronology(ref: jp.ref, article: article) { return true }
                if case .posteriorToVersion = DallozParser.evaluateChronology(ref: jp.ref, article: article) { return true }
                return false
            }.count

            VStack(alignment: .leading, spacing: vm.isNotesExpanded ? 14 : 0) {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        vm.isNotesExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: vm.isNotesExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.secondary)
                            .frame(width: 14)

                        Text("Mes notes & jurisprudences")
                            .font(.system(size: app.fsz(14), weight: .bold))
                            .foregroundColor(.primary)

                        if note.jurisprudences.count > 0 {
                            Text("\(note.jurisprudences.count) arrêt(s)")
                                .font(.system(size: app.fsz(11), weight: .bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(LegiTheme.accentSoft(scheme))
                                .foregroundColor(LegiTheme.accent(scheme))
                                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                        }

                        if anachronismCount > 0 {
                            HStack(spacing: 3) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: app.fsz(9.5)))
                                Text("\(anachronismCount) décalage(s)")
                                    .font(.system(size: app.fsz(11), weight: .bold))
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(scheme == .dark ? 0.24 : 0.16))
                            .foregroundColor(scheme == .dark ? .orange : Color(red: 0.72, green: 0.32, blue: 0.0))
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                        }

                        if hasTextNote {
                            Text("Note")
                                .font(.system(size: 11, weight: .bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(LegiTheme.accentSoft(scheme))
                                .foregroundColor(LegiTheme.accent(scheme))
                                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                        }

                        if hasPaperRef && !vm.isNotesExpanded {
                            Text(note.paperRef)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        if vm.savedFlash {
                            Text("Enregistré ✓")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(.green)
                        } else {
                            Text(vm.isNotesExpanded ? "Replier" : "Déplier")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if vm.isNotesExpanded {
                    // Code papier reference field
                    HStack(spacing: 10) {
                        Text("Code papier :")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.secondary)
                        TextField("Ex : Dalloz 2026, p. 1428", text: Binding(
                            get: { vm.draftNote?.paperRef ?? "" },
                            set: { val in
                                vm.draftNote?.paperRef = val
                                persistDraft()
                            }
                        ))
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12.5))
                    }

                    // Collections / Tags
                    HStack(spacing: 8) {
                        Text("Collections :")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.secondary)
                        ForEach(note.tags, id: \.self) { tag in
                            HStack(spacing: 4) {
                                Text(tag)
                                    .font(.system(size: 11, weight: .semibold))
                                Button {
                                    vm.draftNote?.tags.removeAll { $0 == tag }
                                    persistDraft()
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 8.5, weight: .bold))
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(LegiTheme.accentSoft(scheme))
                            .foregroundColor(LegiTheme.accent(scheme))
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                        }
                        TextField("+ Tag (ex : Obligations)", text: $vm.newTagText)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11.5))
                            .frame(width: 150)
                            .onSubmit { addTag() }
                    }

                    // Jurisprudences list
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("JURISPRUDENCES ASSOCIÉES")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundColor(.secondary)
                            Spacer()
                            Button {
                                app.triggerSmartPasteAnalysis()
                            } label: {
                                Label("Coller & analyser (IA)", systemImage: "sparkles")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(LegiTheme.accent(scheme))
                            .controlSize(.mini)
                            .help("Analyse le presse-papiers (⌘⇧V), extrait les arrêts, vérifie les pourvois sur Judilibre et crée une note structurée si des annotations sont détectées")

                            Button {
                                if app.importDallozFromClipboard(into: detail) > 0 {
                                    vm.draftNote = app.noteFor(detail: detail)
                                }
                            } label: {
                                Label("Coller JS rapide", systemImage: "doc.on.clipboard")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            .help("Import direct sans aperçu des arrêts copiés dans le presse-papiers")

                            Button {
                                app.openOnDalloz(detail: detail)
                            } label: {
                                Label("Dalloz.fr", systemImage: "arrow.up.right.square")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            .help("Ouvre le code officiel sur Dalloz.fr et copie « art. \(article.num) » pour ⌘F")
                        }

                        if note.jurisprudences.isEmpty {
                            Text("Aucune jurisprudence enregistrée pour cet article.")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        } else {
                            ForEach(note.jurisprudences) { jp in
                                let chrono = DallozParser.evaluateChronology(ref: jp.ref, article: article)
                                HStack(alignment: .top, spacing: 10) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(jp.ref)
                                            .font(.system(size: app.fsz(13), weight: .bold))
                                            .foregroundColor(LegiTheme.accent(scheme))
                                            .textSelection(.enabled)

                                        if let chrono = chrono {
                                            jurisprudenceChronologyBadge(chrono)
                                        }

                                        if !jp.summary.isEmpty {
                                            Text(jp.summary)
                                                .font(.system(size: app.fsz(12.5)))
                                                .foregroundColor(.secondary)
                                                .textSelection(.enabled)
                                        }
                                    }
                                    Spacer()
                                    Button {
                                        vm.draftNote?.jurisprudences.removeAll { $0.id == jp.id }
                                        persistDraft()
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 10.5, weight: .bold))
                                            .foregroundColor(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Supprimer cette jurisprudence")
                                }
                                .padding(10)
                                .background(LegiTheme.surface(scheme))
                                .overlay(alignment: .leading) {
                                    Rectangle().fill(LegiTheme.accent(scheme)).frame(width: 3)
                                }
                                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                            }
                        }

                        // Add new jurisprudence row
                        HStack(spacing: 8) {
                            TextField("Réf. arrêt (ex : Civ. 1re, 12 mai 2021)", text: $vm.newJpRef)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12.5))
                                .frame(width: 220)
                            TextField("Portée de l'arrêt, principe dégagé...", text: $vm.newJpSummary)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12.5))
                                .onSubmit { addJurisprudence() }
                            Button("+ Ajouter") {
                                addJurisprudence()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(vm.newJpRef.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }

                    // Course / doctrine notes
                    VStack(alignment: .leading, spacing: 6) {
                        Text("COMMENTAIRES / COURS")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(.secondary)

                        TextEditor(text: Binding(
                            get: { vm.draftNote?.content ?? "" },
                            set: { val in
                                vm.draftNote?.content = val
                                persistDraft()
                            }
                        ))
                        .font(.system(size: 13.5))
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .frame(minHeight: 90)
                        .background(LegiTheme.surface(scheme))
                        .overlay(
                            RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                .stroke(LegiTheme.border(scheme), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, vm.isNotesExpanded ? 18 : 13)
            .background(LegiTheme.canvas(scheme))
            .overlay(
                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
        }
    }

    // MARK: - Jurisprudence Chronology Badge (Anachronism Detector)

    @ViewBuilder
    private func jurisprudenceChronologyBadge(_ status: DallozParser.JurisprudenceChronologyStatus) -> some View {
        switch status {
        case .contemporary(let date):
            HStack(spacing: 4) {
                Circle()
                    .fill(LegiTheme.vigueurFg(scheme))
                    .frame(width: 5.5, height: 5.5)
                Text("Contemporain (\(date.displayFr))")
                    .font(.system(size: app.fsz(10.5), weight: .semibold))
                    .foregroundColor(LegiTheme.vigueurFg(scheme))
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(LegiTheme.vigueurBg(scheme))
            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))

        case .anteriorToVersion(let date, let artStart):
            HStack(spacing: 6) {
                HStack(spacing: 3) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: app.fsz(9.5)))
                    Text("Antérieur à cette version (arrêt : \(date.displayFr), texte depuis \(LegiFormatters.formatDateFr(artStart)))")
                        .font(.system(size: app.fsz(10.5), weight: .semibold))
                }
                .foregroundColor(scheme == .dark ? .orange : Color(red: 0.72, green: 0.32, blue: 0.0))

                if date.isExactDay {
                    Button("Voir au \(date.displayFr)") {
                        app.applyIsoDate(date.isoDate)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: app.fsz(10.5), weight: .bold))
                    .foregroundColor(LegiTheme.accent(scheme))
                } else {
                    Button("Voir en \(date.year)") {
                        app.applyIsoDate(date.isoDate)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: app.fsz(10.5), weight: .bold))
                    .foregroundColor(LegiTheme.accent(scheme))
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(Color.orange.opacity(scheme == .dark ? 0.22 : 0.14))
            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))

        case .posteriorToVersion(let date, let artEnd):
            HStack(spacing: 6) {
                HStack(spacing: 3) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: app.fsz(9.5)))
                    Text("Postérieur à cette version (arrêt : \(date.displayFr), fin le \(LegiFormatters.formatDateFr(artEnd)))")
                        .font(.system(size: app.fsz(10.5), weight: .semibold))
                }
                .foregroundColor(scheme == .dark ? .orange : Color(red: 0.72, green: 0.32, blue: 0.0))

                if let vig = currentVigueur {
                    Button("Version en vigueur") {
                        app.openArticle(id: vig.id, skipTab: true)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: app.fsz(10.5), weight: .bold))
                    .foregroundColor(LegiTheme.accent(scheme))
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(Color.orange.opacity(scheme == .dark ? 0.22 : 0.14))
            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))

        case .articleAbrogatedAfter(let date, let artEnd):
            HStack(spacing: 6) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: app.fsz(9.5)))
                Text("Version modifiée/abrogée le \(LegiFormatters.formatDateFr(artEnd)) (arrêt : \(date.displayFr))")
                    .font(.system(size: app.fsz(10.5), weight: .semibold))
            }
            .foregroundColor(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(LegiTheme.canvas(scheme))
            .overlay(
                RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous)
                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
        }
    }

    // MARK: - Collapsible Card 2: Liens législatifs & Rétroliens (« Cité par… »)

    // MARK: - Collapsible Card 2: Jurisprudence officielle Judilibre (Cour de cassation)

    @ViewBuilder
    private var judilibreCard: some View {
        let decisions = app.judilibreDecisionsFor(detail: detail)
        let cardKey = app.noteKey(codeId: article.codeId, numNorm: article.numNorm)
        let isLoading = (app.judilibreLoadingKey == cardKey)

        VStack(alignment: .leading, spacing: vm.isJudilibreExpanded ? 14 : 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    vm.isJudilibreExpanded.toggle()
                }
                if vm.isJudilibreExpanded {
                    app.loadJudilibreForArticle(detail)
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: vm.isJudilibreExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.secondary)
                        .frame(width: 14)

                    Text("Jurisprudence officielle — Judilibre (Cour de cassation)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.primary)

                    if isLoading {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.75)
                    } else if !decisions.isEmpty {
                        Text("\(decisions.count) arrêt(s)")
                            .font(.system(size: 11, weight: .bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(LegiTheme.vigueurBg(scheme))
                            .foregroundColor(LegiTheme.vigueurFg(scheme))
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                    } else if !app.isJudilibreConfigured {
                        Text("API à configurer")
                            .font(.system(size: 10.5, weight: .semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(LegiTheme.accentSoft(scheme))
                            .foregroundColor(LegiTheme.accent(scheme))
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                    }

                    Spacer()

                    Text(vm.isJudilibreExpanded ? "Replier" : "Déplier")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if vm.isJudilibreExpanded {
                if !app.isJudilibreConfigured {
                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: "building.columns")
                            .font(.system(size: 16))
                            .foregroundColor(LegiTheme.accent(scheme))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Connectez l'API officielle et gratuite Judilibre (portail PISTE)")
                                .font(.system(size: 12.5, weight: .bold))
                            Text("Charge automatiquement les arrêts de la Cour de cassation citant l'article \(article.num) et vérifie les numéros de pourvoi de vos copier-coller.")
                                .font(.system(size: 11.5))
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Button("Configurer l'API") {
                            app.isIntegrationsSheetOpen = true
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(LegiTheme.accent(scheme))
                        .controlSize(.small)

                        if let webURL = ExternalLegalLinks.judilibreURL(codeTitre: detail.code.titre, num: article.num) {
                            Button("Ouvrir en ligne") {
                                NSWorkspace.shared.open(webURL)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                    .padding(12)
                    .background(LegiTheme.surface(scheme))
                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                } else {
                    HStack(spacing: 8) {
                        Text("Décisions publiques de la Cour de cassation citant cet article (mises en cache hors ligne).")
                            .font(.system(size: 11.5))
                            .foregroundColor(.secondary)
                        Spacer()
                        Button {
                            app.loadJudilibreForArticle(detail, forceRefresh: true)
                        } label: {
                            Label("Actualiser", systemImage: "arrow.clockwise")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .disabled(isLoading)

                        Button {
                            app.isIntegrationsSheetOpen = true
                        } label: {
                            Image(systemName: "gearshape")
                                .font(.system(size: 11))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .help("Paramètres API Judilibre & IA")
                    }

                    if let err = app.judilibreError {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.red)
                            Text(err)
                                .font(.system(size: 12))
                                .textSelection(.enabled)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.red.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                    } else if isLoading && decisions.isEmpty {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Recherche des arrêts de la Cour de cassation...")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 8)
                    } else if decisions.isEmpty {
                        Text("Aucune décision trouvée via Judilibre pour l'article \(article.num) du \(detail.code.titre).")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(decisions) { dec in
                                HStack(alignment: .top, spacing: 10) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 6) {
                                            Text(dec.formattedCitation)
                                                .font(.system(size: app.fsz(12.5), weight: .bold))
                                                .foregroundColor(LegiTheme.accent(scheme))
                                                .textSelection(.enabled)

                                            if dec.isPublishedBulletin {
                                                Text(dec.publicationLabel)
                                                    .font(.system(size: 9.5, weight: .bold))
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 1.5)
                                                    .background(LegiTheme.vigueurBg(scheme))
                                                    .foregroundColor(LegiTheme.vigueurFg(scheme))
                                                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                            }

                                            if !dec.solution.isEmpty {
                                                Text(dec.solution)
                                                    .font(.system(size: 10, weight: .semibold))
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 1.5)
                                                    .background(LegiTheme.canvas(scheme))
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous)
                                                            .stroke(LegiTheme.border(scheme), lineWidth: 1)
                                                    )
                                                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                            }
                                        }

                                        if !dec.summary.isEmpty {
                                            Text(dec.summary)
                                                .font(.system(size: app.fsz(12)))
                                                .foregroundColor(.secondary)
                                                .lineLimit(3)
                                                .textSelection(.enabled)
                                        }
                                    }

                                    Spacer(minLength: 6)

                                    VStack(alignment: .trailing, spacing: 5) {
                                        Button {
                                            app.addJudilibreDecisionToNote(dec, for: detail)
                                            vm.draftNote = app.noteFor(detail: detail)
                                        } label: {
                                            Label("Ajouter", systemImage: "plus")
                                                .font(.system(size: 11, weight: .semibold))
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(LegiTheme.accent(scheme))
                                        .controlSize(.mini)

                                        if let url = dec.officialURL {
                                            Button("Décision") {
                                                NSWorkspace.shared.open(url)
                                            }
                                            .buttonStyle(.bordered)
                                            .controlSize(.mini)
                                        }
                                    }
                                }
                                .padding(10)
                                .background(LegiTheme.surface(scheme))
                                .overlay(alignment: .leading) {
                                    Rectangle()
                                        .fill(dec.isPublishedBulletin ? LegiTheme.vigueurFg(scheme) : LegiTheme.accent(scheme))
                                        .frame(width: 3)
                                }
                                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, vm.isJudilibreExpanded ? 18 : 13)
        .background(LegiTheme.canvas(scheme))
        .overlay(
            RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                .stroke(LegiTheme.border(scheme), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
    }

    @ViewBuilder
    private var liensCard: some View {
        let hasOutgoing = !detail.liens.isEmpty
        let hasBacklinks = !detail.backlinks.isEmpty
        let activeTab = (hasOutgoing && hasBacklinks) ? vm.liensTab : (hasOutgoing ? 0 : 1)

        VStack(alignment: .leading, spacing: vm.showLiens ? 14 : 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    vm.showLiens.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: vm.showLiens ? "chevron.down" : "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.secondary)
                        .frame(width: 14)

                    Text("Liens relatifs à cet article")
                        .font(.system(size: app.fsz(14), weight: .bold))
                        .foregroundColor(.primary)

                    if hasOutgoing {
                        Text("\(detail.liens.count) lien(s)")
                            .font(.system(size: app.fsz(11), weight: .bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(LegiTheme.accentSoft(scheme))
                            .foregroundColor(LegiTheme.accent(scheme))
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                    }

                    if hasBacklinks {
                        Text("\(detail.backlinks.count) cité par")
                            .font(.system(size: app.fsz(11), weight: .bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(LegiTheme.vigueurBg(scheme))
                            .foregroundColor(LegiTheme.vigueurFg(scheme))
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                    }

                    Spacer()

                    Text(vm.showLiens ? "Replier" : "Déplier")
                        .font(.system(size: app.fsz(11.5), weight: .medium))
                        .foregroundColor(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if vm.showLiens {
                if hasOutgoing && hasBacklinks {
                    Picker("", selection: $vm.liensTab) {
                        Text("Liens officiels (\(detail.liens.count))").tag(0)
                        Text("Cité par… (\(detail.backlinks.count))").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 360)
                }

                if activeTab == 0 {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(detail.liens) { lien in
                            let canOpenLocal = lien.resolvedArticleId != nil || (lien.resolvedCodeId != nil && !lien.cibleNum.isEmpty)
                            HStack(alignment: .top, spacing: 10) {
                                Text(lien.typeLien.isEmpty ? "LIEN" : lien.typeLien)
                                    .font(.system(size: app.fsz(11), weight: .bold))
                                    .foregroundColor(LegiTheme.accent(scheme))
                                    .frame(width: 112, alignment: .leading)

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        if let court = lien.resolvedCodeCourt, !court.isEmpty {
                                            Text(court)
                                                .font(.system(size: app.fsz(9.5), weight: .bold))
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(LegiTheme.accentSoft(scheme))
                                                .foregroundColor(LegiTheme.accent(scheme))
                                                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                        }

                                        if canOpenLocal {
                                            Button {
                                                openLien(lien, forceNewTab: AppState.isCommandClick)
                                            } label: {
                                                Text(lien.libelle.isEmpty ? (lien.cibleNum.isEmpty ? lien.cibleId : "Article \(lien.cibleNum)") : lien.libelle)
                                                    .font(.system(size: app.fsz(12.5), weight: .medium))
                                                    .foregroundColor(LegiTheme.accent(scheme))
                                                    .multilineTextAlignment(.leading)
                                                    .underline()
                                            }
                                            .buttonStyle(.plain)
                                            .contextMenu {
                                                Button("Ouvrir dans un nouvel onglet") {
                                                    openLien(lien, forceNewTab: true)
                                                }
                                                Button("Ouvrir côte à côte") {
                                                    openLienInSplit(lien)
                                                }
                                            }
                                        } else {
                                            Text(lien.libelle.isEmpty ? lien.cibleId : lien.libelle)
                                                .font(.system(size: app.fsz(12.5)))
                                                .foregroundColor(.secondary)
                                                .textSelection(.enabled)
                                        }
                                    }
                                }

                                Spacer(minLength: 4)

                                if canOpenLocal {
                                    Button {
                                        openLienInSplit(lien)
                                    } label: {
                                        Image(systemName: "rectangle.split.2x1")
                                            .font(.system(size: app.fsz(10.5)))
                                            .foregroundColor(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Ouvrir côte à côte")
                                } else if let extURL = ExternalLegalLinks.legifranceURL(articleId: lien.cibleId) {
                                    Button {
                                        NSWorkspace.shared.open(extURL)
                                    } label: {
                                        Image(systemName: "arrow.up.right.square")
                                            .font(.system(size: app.fsz(11)))
                                            .foregroundColor(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Ouvrir sur Légifrance")
                                }
                            }
                            if lien.id != detail.liens.last?.id {
                                Divider()
                            }
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(detail.backlinks) { bl in
                            HStack(spacing: 8) {
                                Text(bl.codeCourt)
                                    .font(.system(size: app.fsz(10), weight: .bold))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(LegiTheme.accentSoft(scheme))
                                    .foregroundColor(LegiTheme.accent(scheme))
                                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))

                                Button {
                                    app.openArticle(id: bl.id, forceNewTab: AppState.isCommandClick)
                                } label: {
                                    Text("Article \(bl.num)")
                                        .font(.system(size: app.fsz(12.5), weight: .bold))
                                        .foregroundColor(LegiTheme.accent(scheme))
                                }
                                .buttonStyle(.plain)

                                StatusBadgeView(etat: bl.etat)

                                if !bl.typeLien.isEmpty {
                                    Text(bl.typeLien)
                                        .font(.system(size: app.fsz(10.5)))
                                        .foregroundColor(.secondary)
                                }

                                Spacer()

                                Button {
                                    app.openInSplitView(articleId: bl.id)
                                } label: {
                                    Image(systemName: "rectangle.split.2x1")
                                        .font(.system(size: app.fsz(10.5)))
                                        .foregroundColor(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help("Ouvrir côte à côte")
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                            .contextMenu {
                                Button("Ouvrir dans un nouvel onglet") {
                                    app.openArticle(id: bl.id, forceNewTab: true)
                                }
                                Button("Ouvrir côte à côte") {
                                    app.openInSplitView(articleId: bl.id)
                                }
                            }
                            if bl.id != detail.backlinks.last?.id {
                                Divider()
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, vm.showLiens ? 18 : 13)
        .background(LegiTheme.canvas(scheme))
        .overlay(
            RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                .stroke(LegiTheme.border(scheme), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
    }

    private func openLien(_ lien: ArticleLien, forceNewTab: Bool) {
        if let artId = lien.resolvedArticleId {
            app.openArticle(id: artId, forceNewTab: forceNewTab)
        } else if let cid = lien.resolvedCodeId, !lien.cibleNum.isEmpty {
            app.openArticleReference(num: lien.cibleNum, targetCodeId: cid, fallbackCodeId: article.codeId, forceNewTab: forceNewTab)
        }
    }

    private func openLienInSplit(_ lien: ArticleLien) {
        if let artId = lien.resolvedArticleId {
            app.openInSplitView(articleId: artId)
        } else if let cid = lien.resolvedCodeId, !lien.cibleNum.isEmpty {
            app.openInSplitView(codeId: cid, num: lien.cibleNum)
        }
    }

    private func loadDraftNote() {
        vm.draftNote = app.noteFor(detail: detail)
        vm.newJpRef = ""
        vm.newJpSummary = ""
        vm.newTagText = ""
    }

    private func addTag() {
        let clean = vm.newTagText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        if !(vm.draftNote?.tags.contains(where: { $0.caseInsensitiveCompare(clean) == .orderedSame }) ?? false) {
            vm.draftNote?.tags.append(clean)
            persistDraft()
        }
        vm.newTagText = ""
    }

    private func addJurisprudence() {
        let ref = vm.newJpRef.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ref.isEmpty else { return }
        let entry = JurisprudenceEntry(ref: ref, summary: vm.newJpSummary.trimmingCharacters(in: .whitespacesAndNewlines))
        vm.draftNote?.jurisprudences.append(entry)
        vm.newJpRef = ""
        vm.newJpSummary = ""
        persistDraft()
    }

    private func persistDraft() {
        guard let n = vm.draftNote else { return }
        app.saveNote(n)
        vm.savedFlash = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            vm.savedFlash = false
        }
    }
}

// MARK: - Breadcrumb

struct BreadcrumbBar: View {
    @EnvironmentObject var app: AppState
    let code: CodeItem
    let nodes: [BreadcrumbNode]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Button(code.titre) {
                    app.goHome(codeId: code.id)
                }
                .buttonStyle(.plain)
                .foregroundColor(.secondary)

                ForEach(nodes) { node in
                    Text("/").foregroundColor(.secondary.opacity(0.45))
                    Button(node.titre) {
                        app.openSection(codeId: code.id, sectionId: node.id)
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                }
            }
            .font(.system(size: app.fsz(12)))
        }
    }
}

// MARK: - Word-Level Diff Box

private struct DiffComparatorBox: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme
    let detail: ArticleDetail

    var body: some View {
        let leftVer = detail.versions.first(where: { $0.id == app.diffLeftId }) ?? detail.versions.last
        let rightVer = detail.versions.first(where: { $0.id == app.diffRightId }) ?? detail.versions.first

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text("Comparateur :")
                    .font(.system(size: 12.5, weight: .bold))

                Picker("", selection: $app.diffLeftId) {
                    ForEach(detail.versions) { v in
                        Text("\(v.dateDebut.isEmpty ? "?" : v.dateDebut) (\(v.etat))").tag(v.id)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 190)

                Text("→")

                Picker("", selection: $app.diffRightId) {
                    ForEach(detail.versions) { v in
                        Text("\(v.dateDebut.isEmpty ? "?" : v.dateDebut) (\(v.etat))").tag(v.id)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 190)

                Spacer()

                Button("Fermer") {
                    app.isDiffOpen = false
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(12)
            .background(LegiTheme.accentSoft(scheme))

            HStack(spacing: 12) {
                Text("Supprimé")
                    .font(.system(size: 11, weight: .semibold))
                    .strikethrough()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.red.opacity(0.18))
                    .foregroundColor(.red)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                Text("Ajouté")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.green.opacity(0.18))
                    .foregroundColor(.green)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(LegiTheme.surface(scheme))

            Divider()

            let attributed = DiffEngine.diffAttributed(
                oldText: leftVer?.textePlain ?? "",
                newText: rightVer?.textePlain ?? ""
            )
            Text(attributed)
                .font(.system(size: 14.5))
                .lineSpacing(6)
                .textSelection(.enabled)
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(LegiTheme.canvas(scheme))
        .overlay(
            RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                .stroke(LegiTheme.accent(scheme).opacity(0.45), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
    }
}
