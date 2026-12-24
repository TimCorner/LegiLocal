import SwiftUI

private final class ReadingPopoverState: ObservableObject {
    @Published var isOpen: Bool = false
}

struct TopBarView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme
    @StateObject private var readingPopover = ReadingPopoverState()

    private var extraCodes: [CodeItem] {
        app.availableCodes.filter { $0.id != LegiCodeID.civil && $0.id != LegiCodeID.penal }
    }

    private var barScale: CGFloat {
        min(CGFloat(app.uiScale), 1.22)
    }

    var body: some View {
        let s = barScale
        HStack(spacing: 10 * s) {
            // Brand + Tricolor indicator (clickable -> Accueil)
            Button {
                app.goAppHome(inNewTab: AppState.isCommandClick)
            } label: {
                HStack(spacing: 8 * s) {
                    VStack(spacing: 0) {
                        LegiTheme.bleuFrance
                        Color.gray.opacity(0.35)
                        LegiTheme.rougeMarianne
                    }
                    .frame(width: 4, height: (20 * s).rounded())
                    .clipShape(Capsule())

                    Text("LégiLocal")
                        .font(.system(size: 14.5 * s, weight: .heavy))
                        .tracking(-0.3)
                        .foregroundColor(.primary)
                }
            }
            .buttonStyle(.plain)
            .help("Retour à l'accueil")
            .padding(.trailing, 2)

            // Browser-style back/forward navigation
            HStack(spacing: 2) {
                Button {
                    app.goBack()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11 * s, weight: .bold))
                        .frame(width: (24 * s).rounded(), height: (26 * s).rounded())
                        .foregroundColor(app.canGoBack ? .primary : .secondary.opacity(0.35))
                }
                .buttonStyle(.plain)
                .disabled(!app.canGoBack)
                .help("Précédent (⌘[)")

                Button {
                    app.goForward()
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11 * s, weight: .bold))
                        .frame(width: (24 * s).rounded(), height: (26 * s).rounded())
                        .foregroundColor(app.canGoForward ? .primary : .secondary.opacity(0.35))
                }
                .buttonStyle(.plain)
                .disabled(!app.canGoForward)
                .help("Suivant (⌘])")
            }

            // Segmented Flat Navigation (Accueil / Code civil / Code pénal / Autres / Favoris / Mes notes)
            HStack(spacing: 3) {
                navButton("Accueil", nav: .appHome, count: nil)
                navButton("Code civil", nav: .codeCivil, count: nil)
                navButton("Code pénal", nav: .codePenal, count: nil)
                if !extraCodes.isEmpty {
                    Menu {
                        ForEach(extraCodes) { code in
                            Button(code.titre) {
                                app.openCode(id: code.id, inNewTab: true)
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text("Autres")
                                .font(.system(size: 12.5 * s, weight: .semibold))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9 * s, weight: .bold))
                        }
                        .padding(.horizontal, 9 * s)
                        .frame(height: (26 * s).rounded())
                        .background({
                            if case .otherCode = app.activeNav { return LegiTheme.accent(scheme) }
                            return Color.clear
                        }())
                        .foregroundColor({
                            if case .otherCode = app.activeNav { return scheme == .dark ? Color.black : Color.white }
                            return Color.secondary
                        }())
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
                navButton("Favoris", nav: .bookmarks, count: app.bookmarks.count)
                navButton("Mes notes", nav: .notes, count: app.notes.count)
            }
            .padding(2)
            .background(LegiTheme.canvas(scheme))
            .overlay(
                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))

            Spacer(minLength: 10)

            // Right compact utility controls
            HStack(spacing: 7) {
                // Date trigger -> opens Date Picker + Automatic Key Dates
                Button {
                    app.isDatePopoverOpen.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "calendar")
                            .font(.system(size: 12 * s, weight: .semibold))
                        Text(LegiFormatters.formatShortDateFr(app.selectedIsoDate))
                            .font(.system(size: 12.5 * s, weight: .semibold))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9.5 * s, weight: .bold))
                            .opacity(0.65)
                    }
                    .padding(.horizontal, 10 * s)
                    .frame(height: (30 * s).rounded())
                    .background(app.isTodaySelected ? LegiTheme.surface(scheme) : Color.orange.opacity(scheme == .dark ? 0.22 : 0.14))
                    .foregroundColor(app.isTodaySelected ? .primary : (scheme == .dark ? .orange : Color(red: 0.72, green: 0.32, blue: 0.0)))
                    .overlay(
                        RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                            .stroke(app.isTodaySelected ? LegiTheme.border(scheme) : Color.orange.opacity(0.4), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                }
                .buttonStyle(.plain)
                .popover(isPresented: $app.isDatePopoverOpen, arrowEdge: .bottom) {
                    DatePopoverContent()
                        .environmentObject(app)
                }

                // Compact Search trigger -> expands full search popover (⌘K)
                Button {
                    app.isSearchPopoverOpen.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12 * s, weight: .bold))
                        Text("Rechercher")
                            .font(.system(size: 12.5 * s, weight: .semibold))
                        Text("⌘K")
                            .font(.system(size: 10.5 * s, weight: .bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(LegiTheme.accent(scheme).opacity(0.14))
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                    }
                    .padding(.horizontal, 10 * s)
                    .frame(height: (30 * s).rounded())
                    .background(LegiTheme.accentSoft(scheme))
                    .foregroundColor(LegiTheme.accent(scheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                            .stroke(LegiTheme.accent(scheme).opacity(0.35), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                }
                .buttonStyle(.plain)
                .popover(isPresented: $app.isSearchPopoverOpen, arrowEdge: .bottom) {
                    SearchPopoverContent()
                        .environmentObject(app)
                }

                // Smart JS Clipboard Watch pill (opt-in)
                Button {
                    app.isSmartClipboardWatchEnabled.toggle()
                    app.showToast(
                        app.isSmartClipboardWatchEnabled
                            ? "Veille JS activée : copiez un arrêt ou annotation pour le détecter."
                            : "Veille JS désactivée."
                    )
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11.5 * s, weight: .bold))
                        Text("Veille JS")
                            .font(.system(size: 12 * s, weight: .semibold))
                    }
                    .padding(.horizontal, 9 * s)
                    .frame(height: (30 * s).rounded())
                    .background(app.isSmartClipboardWatchEnabled ? LegiTheme.accentSoft(scheme) : LegiTheme.surface(scheme))
                    .foregroundColor(app.isSmartClipboardWatchEnabled ? LegiTheme.accent(scheme) : .secondary)
                    .overlay(
                        RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                            .stroke(app.isSmartClipboardWatchEnabled ? LegiTheme.accent(scheme) : LegiTheme.border(scheme), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Activer/désactiver la détection automatique des jurisprudences copiées (clic droit pour configurer Judilibre & IA)")
                .contextMenu {
                    Button("Analyser le presse-papiers maintenant (⌘⇧V)") {
                        app.triggerSmartPasteAnalysis()
                    }
                    Button("Configurer Judilibre & IA...") {
                        app.isIntegrationsSheetOpen = true
                    }
                }

                // DB Status pill
                Button {
                    app.isDbSheetOpen = true
                } label: {
                    HStack(spacing: 6) {
                        if app.isDilaImporting {
                            ProgressView()
                                .controlSize(.mini)
                                .scaleEffect(0.75)
                            Text("Import \(Int(app.dilaImportPercent.rounded())) %")
                                .font(.system(size: 12 * s, weight: .semibold, design: .monospaced))
                                .foregroundColor(LegiTheme.accent(scheme))
                        } else {
                            Circle()
                                .fill((app.dbInfo?.isFullDila ?? false) ? Color.green : Color.orange)
                                .frame(width: 7, height: 7)
                            Text(dbLabel)
                                .font(.system(size: 12 * s, weight: .semibold))
                        }
                    }
                    .padding(.horizontal, 10 * s)
                    .frame(height: (30 * s).rounded())
                    .background(app.isDilaImporting ? LegiTheme.accentSoft(scheme) : LegiTheme.surface(scheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                            .stroke(app.isDilaImporting ? LegiTheme.accent(scheme).opacity(0.35) : LegiTheme.border(scheme), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Gérer la base officielle DILA / SQLite")

                // Update available pill (visible only when a newer GitHub Release exists)
                if let rel = app.updater.availableRelease {
                    Button {
                        app.updater.openUpdatePopupIfAvailable()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: 12 * s, weight: .semibold))
                            Text("MAJ \(rel.version)")
                                .font(.system(size: 11.5 * s, weight: .bold))
                        }
                        .padding(.horizontal, 9 * s)
                        .frame(height: (30 * s).rounded())
                        .background(LegiTheme.accent(scheme))
                        .foregroundColor(scheme == .dark ? .black : .white)
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("Nouvelle mise à jour \(rel.version) disponible — cliquer pour voir les détails")
                }

                // Reading settings popover (Aa)
                Button {
                    readingPopover.isOpen.toggle()
                } label: {
                    Text("Aa")
                        .font(.system(size: 12 * s, weight: .bold))
                        .frame(width: (30 * s).rounded(), height: (30 * s).rounded())
                        .background(app.isFocusMode ? LegiTheme.accentSoft(scheme) : LegiTheme.surface(scheme))
                        .foregroundColor(app.isFocusMode ? LegiTheme.accent(scheme) : .primary)
                        .overlay(
                            RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                .stroke(LegiTheme.border(scheme), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Conforts de lecture (taille UI, police, texte, mode concentré)")
                .popover(isPresented: $readingPopover.isOpen, arrowEdge: .bottom) {
                    ReadingSettingsPopover()
                        .environmentObject(app)
                }

                // Theme toggle
                Button {
                    app.cycleAppearance()
                } label: {
                    Image(systemName: themeIcon)
                        .font(.system(size: 13 * s, weight: .semibold))
                        .frame(width: (30 * s).rounded(), height: (30 * s).rounded())
                        .background(LegiTheme.surface(scheme))
                        .overlay(
                            RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                .stroke(LegiTheme.border(scheme), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Apparence : \(appearanceLabel)")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 14)
        .frame(height: (48 * s).rounded())
        .background(LegiTheme.canvas(scheme))
        .overlay(alignment: .bottom) {
            Rectangle().fill(LegiTheme.border(scheme)).frame(height: 1)
        }
    }

    private var dbLabel: String {
        guard let info = app.dbInfo else { return "Base..." }
        return info.isFullDila ? "DILA (\(info.totalVersions))" : "Démo (\(info.totalVersions))"
    }

    private var themeIcon: String {
        switch app.appearance {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon.fill"
        }
    }

    private var appearanceLabel: String {
        switch app.appearance {
        case .system: return "Système"
        case .light: return "Clair"
        case .dark: return "Sombre"
        }
    }

    @ViewBuilder
    private func navButton(_ title: String, nav: PrimaryNav, count: Int?) -> some View {
        let isActive = app.activeNav == nav
        let s = barScale
        Button {
            app.selectPrimaryNav(nav, inNewTab: AppState.isCommandClick)
        } label: {
            HStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 12.5 * s, weight: .semibold))
                if let c = count {
                    Text("\(c)")
                        .font(.system(size: 10.5 * s, weight: .bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(isActive ? Color.white.opacity(0.22) : Color.gray.opacity(0.16))
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                }
            }
            .padding(.horizontal, 11 * s)
            .frame(height: (26 * s).rounded())
            .background(isActive ? LegiTheme.accent(scheme) : Color.clear)
            .foregroundColor(isActive ? (scheme == .dark ? Color.black : Color.white) : .secondary)
            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Ouvrir dans un nouvel onglet") {
                app.selectPrimaryNav(nav, inNewTab: true)
            }
        }
    }
}

// MARK: - Date Popover (Calendrier + Dates clés proposées automatiquement)

private final class DatePopoverViewModel: ObservableObject {
    @Published var dateText: String = ""
    @Published var draftDate: Date = Date()
    @Published var showCalendar: Bool = false
    @Published var errorMessage: String? = nil

    private static let displayFmt: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "dd/MM/yyyy"
        return f
    }()

    func sync(from date: Date) {
        draftDate = date
        dateText = Self.displayFmt.string(from: date)
        errorMessage = nil
    }

    func parseInput() -> Date? {
        let trimmed = dateText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Accepte une simple année (ex: "2015" -> 01/01/2015)
        if trimmed.count == 4, let year = Int(trimmed), year >= 1800, year <= 2100 {
            var comps = DateComponents()
            comps.calendar = Calendar(identifier: .gregorian)
            comps.year = year
            comps.month = 1
            comps.day = 1
            return comps.date
        }

        let normalized = trimmed
            .replacingOccurrences(of: ".", with: "/")
            .replacingOccurrences(of: "-", with: "/")
            .replacingOccurrences(of: " ", with: "/")

        let parts = normalized.split(separator: "/").map(String.init)
        guard parts.count == 3,
              let a = Int(parts[0]),
              let b = Int(parts[1]),
              let c = Int(parts[2]) else {
            return nil
        }

        let year: Int
        let month: Int
        let day: Int
        if parts[0].count == 4 {
            year = a; month = b; day = c
        } else {
            day = a; month = b; year = c
        }

        guard year >= 1800, year <= 2100, month >= 1, month <= 12, day >= 1, day <= 31 else {
            return nil
        }

        var comps = DateComponents()
        comps.calendar = Calendar(identifier: .gregorian)
        comps.year = year
        comps.month = month
        comps.day = day
        guard let date = comps.date else { return nil }

        let check = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        guard check.year == year, check.month == month, check.day == day else { return nil }
        return date
    }
}

private struct DatePopoverContent: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme
    @StateObject private var vm = DatePopoverViewModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("VERSION EN VIGUEUR À LA DATE DU")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(.secondary)
                Spacer()
                Button("Aujourd'hui") {
                    let today = Date()
                    vm.sync(from: today)
                    app.applyDate(today)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(LegiTheme.accent(scheme))
            }

            HStack(spacing: 7) {
                TextField("JJ/MM/AAAA (ex : 01/09/2016)", text: $vm.dateText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13))
                    .onSubmit {
                        submitTypedDate()
                    }
                    .onChange(of: vm.dateText) { _, _ in
                        vm.errorMessage = nil
                    }

                Button("OK") {
                    submitTypedDate()
                }
                .buttonStyle(.borderedProminent)
                .tint(LegiTheme.accent(scheme))
                .controlSize(.small)
            }

            if let err = vm.errorMessage {
                Text(err)
                    .font(.system(size: 11))
                    .foregroundColor(.red)
            }

            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    vm.showCalendar.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: vm.showCalendar ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9.5, weight: .bold))
                    Image(systemName: "calendar")
                        .font(.system(size: 11))
                    Text(vm.showCalendar ? "Masquer le calendrier" : "Choisir dans le calendrier")
                        .font(.system(size: 11.5, weight: .medium))
                    Spacer()
                }
                .foregroundColor(.secondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if vm.showCalendar {
                DatePicker(
                    "",
                    selection: Binding(
                        get: { vm.draftDate },
                        set: { newDate in
                            vm.sync(from: newDate)
                            app.applyDate(newDate, closePopover: false)
                        }
                    ),
                    displayedComponents: .date
                )
                .labelsHidden()
                .datePickerStyle(.graphical)
                .frame(maxWidth: .infinity)
            }

            Divider()

            Text("DATES CLÉS PROPOSÉES")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundColor(.secondary)

            VStack(spacing: 3) {
                ForEach(defaultKeyDates) { preset in
                    let isSelected = app.selectedIsoDate == preset.isoDate
                    Button {
                        app.applyIsoDate(preset.isoDate)
                    } label: {
                        HStack {
                            Text(preset.title)
                                .font(.system(size: 12.5, weight: .medium))
                            Spacer()
                            Text(preset.displayDate)
                                .font(.system(size: 11.5))
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(isSelected ? LegiTheme.accentSoft(scheme) : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider()

            Toggle("Afficher sections et articles abrogés", isOn: $app.showAbrogated)
                .toggleStyle(.checkbox)
                .font(.system(size: 12.5))
                .onChange(of: app.showAbrogated) { _, _ in
                    app.refreshSommaire(codeId: app.activeCodeId)
                    if case .section(let cId, let sId) = app.route {
                        app.openSection(codeId: cId, sectionId: sId, skipTab: true)
                    }
                }
        }
        .padding(14)
        .frame(width: 315)
        .onAppear {
            vm.sync(from: app.selectedDate)
        }
    }

    private func submitTypedDate() {
        if let parsed = vm.parseInput() {
            vm.sync(from: parsed)
            app.applyDate(parsed, closePopover: true)
        } else {
            vm.errorMessage = "Format invalide. Utilisez JJ/MM/AAAA (ex : 15/05/1996) ou une année (ex : 2015)."
        }
    }
}

// MARK: - Search Popover (Dépliable depuis le bouton Rechercher / ⌘K)

private struct SearchPopoverContent: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme
    @FocusState private var isInputFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                TextField("N° d'article (1240, 121-3...) ou mots-clés...", text: $app.searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .focused($isInputFocused)
                    .onSubmit {
                        app.runSearch()
                    }
                if !app.searchQuery.isEmpty {
                    Button {
                        app.searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(LegiTheme.surface(scheme))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(LegiTheme.accent(scheme).opacity(0.5), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("PÉRIMÈTRE")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.secondary)
                    Picker("", selection: $app.searchCodeScope) {
                        Text("Tous les codes").tag("ALL")
                        if app.availableCodes.isEmpty {
                            Text("Code civil").tag(LegiCodeID.civil)
                            Text("Code pénal").tag(LegiCodeID.penal)
                        } else {
                            ForEach(app.availableCodes) { code in
                                Text(code.titre).tag(code.id)
                            }
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("VERSIONS")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.secondary)
                    Picker("", selection: $app.searchStatus) {
                        ForEach(SearchStatusFilter.allCases) { st in
                            Text(st.label).tag(st)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                }
            }

            if let scope = app.activeSectionScope {
                Toggle(isOn: $app.searchInCurrentSectionOnly) {
                    Text("Limiter au chapitre courant : « \(scope.title) »")
                        .font(.system(size: 11.5, weight: .medium))
                        .lineLimit(1)
                }
                .toggleStyle(.checkbox)
            }

            HStack {
                Text("\"phrase\" · OR · -exclu · NEAR/5")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundColor(.secondary)
                Spacer()
                Button("Rechercher") {
                    app.runSearch()
                }
                .buttonStyle(.borderedProminent)
                .tint(LegiTheme.accent(scheme))
                .controlSize(.regular)
                .disabled(app.searchQuery.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(14)
        .frame(width: 440)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                isInputFocused = true
            }
        }
    }
}

// MARK: - Reading Settings Popover

private struct ReadingSettingsPopover: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme

    private let uiPresets: [Double] = [1.0, 1.15, 1.30]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("CONFORTS DE LECTURE")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(.secondary)
                Spacer()
                Button("Réinitialiser") {
                    app.resetReadingPreferences()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(LegiTheme.accent(scheme))
            }

            // Interface (UI) scale
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    Text("Interface (UI) :")
                        .font(.system(size: 12.5, weight: .semibold))
                    Spacer()
                    Button("−") { app.decreaseUIScale() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(app.uiScale <= 0.901)
                    Text("\(app.uiScalePercent) %")
                        .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                        .frame(width: 54)
                    Button("+") { app.increaseUIScale() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(app.uiScale >= 1.399)
                }

                HStack(spacing: 6) {
                    ForEach(uiPresets, id: \.self) { preset in
                        let pct = Int((preset * 100).rounded())
                        let isSelected = abs(app.uiScale - preset) < 0.01
                        Button {
                            app.setUIScale(preset)
                        } label: {
                            Text("\(pct) %")
                                .font(.system(size: 11.5, weight: isSelected ? .bold : .medium, design: .monospaced))
                                .frame(maxWidth: .infinity)
                                .frame(height: 24)
                                .background(isSelected ? LegiTheme.accentSoft(scheme) : LegiTheme.surface(scheme))
                                .foregroundColor(isSelected ? LegiTheme.accent(scheme) : .secondary)
                                .overlay(
                                    RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous)
                                        .stroke(isSelected ? LegiTheme.accent(scheme) : LegiTheme.border(scheme), lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Divider()

            HStack(spacing: 8) {
                Text("Taille du texte :")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Button("−") { app.decreaseFontSize() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Text("\(Int(app.readingFontSize)) pt")
                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                    .frame(width: 46)
                Button("+") { app.increaseFontSize() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Police (articles & accueil)")
                    .font(.system(size: 12, weight: .semibold))
                Picker("", selection: $app.readingFontStyle) {
                    ForEach(ReadingFontStyle.allCases) { st in
                        Text(st.label).tag(st)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            Divider()

            Button {
                app.toggleFocusMode()
            } label: {
                HStack {
                    Image(systemName: app.isFocusMode ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    Text(app.isFocusMode ? "Quitter le mode concentré" : "Mode lecture concentrée")
                        .font(.system(size: 12.5, weight: .semibold))
                    Spacer()
                    Text("⌘⇧F")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(app.isFocusMode ? LegiTheme.accentSoft(scheme) : LegiTheme.surface(scheme))
                .foregroundColor(app.isFocusMode ? LegiTheme.accent(scheme) : .primary)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .frame(width: 310)
    }
}

// MARK: - Tabs Strip

struct TabsStripView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let s = min(CGFloat(app.uiScale), 1.22)
        if app.tabs.count > 1 {
            HStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(app.tabs) { tab in
                            let isActive = tab.id == app.activeTabId
                            HStack(spacing: 6) {
                                Text(tab.title)
                                    .font(.system(size: 11.5 * s, weight: isActive ? .semibold : .regular))
                                    .lineLimit(1)
                                Button {
                                    app.closeTab(tab)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9 * s, weight: .bold))
                                        .foregroundColor(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 10 * s)
                            .frame(height: (24 * s).rounded())
                            .background(isActive ? LegiTheme.canvas(scheme) : Color.clear)
                            .foregroundColor(isActive ? LegiTheme.accent(scheme) : .secondary)
                            .overlay(
                                RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous)
                                    .stroke(isActive ? LegiTheme.border(scheme) : Color.clear, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                            .contentShape(Rectangle())
                            .onTapGesture {
                                app.activateTab(tab)
                            }
                            .contextMenu {
                                Button("Fermer l'onglet") {
                                    app.closeTab(tab)
                                }
                                Button("Fermer les autres onglets") {
                                    app.closeOtherTabs(except: tab)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                }

                Button {
                    app.openNewBlankTab()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11.5 * s, weight: .semibold))
                        .foregroundColor(.secondary)
                        .frame(width: (26 * s).rounded(), height: (24 * s).rounded())
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, 8)
                .help("Nouvel onglet (⌘T)")
            }
            .background(LegiTheme.surface(scheme))
            .overlay(alignment: .bottom) {
                Rectangle().fill(LegiTheme.border(scheme)).frame(height: 1)
            }
        }
    }
}
