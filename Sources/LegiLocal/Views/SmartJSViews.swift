import SwiftUI
import AppKit

// MARK: - Floating Detection Banner (Veille JS)

struct SmartJSBannerView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme
    let result: SmartJSAnalysisResult

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(LegiTheme.accent(scheme))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("Jurisprudence détectée")
                        .font(.system(size: 12.5, weight: .bold))
                    if !result.judilibreMatches.isEmpty {
                        Text("Judilibre vérifié")
                            .font(.system(size: 9.5, weight: .bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(LegiTheme.vigueurBg(scheme))
                            .foregroundColor(LegiTheme.vigueurFg(scheme))
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                    } else if app.isSmartAnalysisEnriching {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.75)
                    }
                }
                Text(subtitleText)
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button("Vérifier & éditer") {
                app.isSmartAnalysisSheetOpen = true
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            if !result.detectedArticleNum.isEmpty {
                Button("Créer la note") {
                    app.commitSmartAnalysis(
                        result,
                        targetCodeId: result.detectedCodeId,
                        targetArticleNum: result.detectedArticleNum,
                        selectedEntries: result.jurisprudences,
                        customNoteText: result.generatedNoteText,
                        selectedTags: result.suggestedTags,
                        paperRef: result.suggestedPaperRef
                    )
                }
                .buttonStyle(.borderedProminent)
                .tint(LegiTheme.accent(scheme))
                .controlSize(.small)
            }

            Button {
                app.dismissSmartAnalysis()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(.secondary)
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .help("Ignorer")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: 660)
        .background(LegiTheme.canvas(scheme))
        .overlay(alignment: .leading) {
            Rectangle().fill(LegiTheme.accent(scheme)).frame(width: 4)
        }
        .overlay(
            RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                .stroke(LegiTheme.accent(scheme).opacity(0.45), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
        .shadow(color: LegiTheme.lawCardShadow(scheme).opacity(1.8), radius: 12, x: 0, y: 4)
    }

    private var subtitleText: String {
        var parts: [String] = []
        if !result.jurisprudences.isEmpty {
            parts.append("\(result.jurisprudences.count) arrêt(s)")
        }
        if result.hasAnnotations {
            parts.append("annotations détectées")
        }
        let target = result.detectedArticleNum.isEmpty
            ? "choisir un article"
            : "Art. \(result.detectedArticleNum) (\(shortCodeLabel))"
        return "\(parts.joined(separator: " + ")) → \(target)"
    }

    private var shortCodeLabel: String {
        allDilaCodeOptions.first(where: { $0.id == result.detectedCodeId })?.titreCourt ?? result.detectedCodeTitre
    }
}

// MARK: - Smart JS Import & Preview Sheet

private final class SmartJSImportViewModel: ObservableObject {
    @Published var targetCodeId: String = LegiCodeID.civil
    @Published var targetArticleNum: String = ""
    @Published var entries: [JurisprudenceEntry] = []
    @Published var selectedIds: Set<UUID> = []
    @Published var noteText: String = ""
    @Published var paperRef: String = ""
    @Published var tags: [String] = []
    @Published var newTagText: String = ""
    @Published var initializedForId: UUID? = nil

    func load(from result: SmartJSAnalysisResult, fallbackArticle: ArticleDetail?) {
        guard initializedForId != result.id else { return }
        initializedForId = result.id
        targetCodeId = result.detectedCodeId
        targetArticleNum = result.detectedArticleNum.isEmpty ? (fallbackArticle?.article.num ?? "") : result.detectedArticleNum
        entries = result.jurisprudences
        selectedIds = Set(result.jurisprudences.map(\.id))
        noteText = result.generatedNoteText
        paperRef = result.suggestedPaperRef
        tags = result.suggestedTags
    }

    func applyRefinement(from result: SmartJSAnalysisResult) {
        entries = result.jurisprudences
        selectedIds = Set(result.jurisprudences.map(\.id))
        if !result.generatedNoteText.isEmpty {
            noteText = result.generatedNoteText
        }
        tags = result.suggestedTags
    }
}

struct SmartJSImportSheetView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @StateObject private var vm = SmartJSImportViewModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        Image(systemName: "sparkles")
                            .foregroundColor(LegiTheme.accent(scheme))
                        Text("Analyse intelligente — Jurisprudence & Annotations")
                            .font(.system(size: 16.5, weight: .bold))
                    }
                    Text("Vérifiez les arrêts détectés, ajustez la note générée automatiquement et enregistrez.")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button("Fermer") {
                    app.dismissSmartAnalysis()
                    dismiss()
                }
                .buttonStyle(.bordered)
            }

            if let result = app.pendingSmartAnalysis {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        // Target Article Selector
                        HStack(spacing: 10) {
                            Text("Article cible :")
                                .font(.system(size: 12.5, weight: .semibold))
                            Picker("", selection: $vm.targetCodeId) {
                                let codes = app.availableCodes.isEmpty
                                    ? [
                                        CodeItem(id: LegiCodeID.civil, titre: "Code civil", titreCourt: "C. civ.", ordre: 1),
                                        CodeItem(id: LegiCodeID.penal, titre: "Code pénal", titreCourt: "C. pén.", ordre: 2)
                                    ]
                                    : app.availableCodes
                                ForEach(codes) { c in
                                    Text(c.titre).tag(c.id)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 210)

                            TextField("N° art. (ex : 1195)", text: $vm.targetArticleNum)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12.5))
                                .frame(width: 140)

                            Spacer()

                            if app.isGeminiConfigured {
                                Button {
                                    app.refinePendingAnalysisWithGemini()
                                } label: {
                                    HStack(spacing: 5) {
                                        if app.isSmartAnalysisRefiningGemini {
                                            ProgressView().controlSize(.mini)
                                        } else {
                                            Image(systemName: "wand.and.stars")
                                        }
                                        Text(result.usedGemini ? "Resynthétiser" : "Synthétiser IA")
                                    }
                                    .font(.system(size: 11.5, weight: .semibold))
                                }
                                .buttonStyle(.bordered)
                                .disabled(app.isSmartAnalysisRefiningGemini)
                            }
                        }
                        .padding(10)
                        .background(LegiTheme.surface(scheme))
                        .overlay(
                            RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                .stroke(LegiTheme.border(scheme), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))

                        if let err = app.smartAnalysisError {
                            Text(err)
                                .font(.system(size: 11.5))
                                .foregroundColor(.red)
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.red.opacity(0.1))
                                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                        }

                        // Judilibre Verification Matches
                        if app.isSmartAnalysisEnriching {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text("Vérification des numéros de pourvoi via l'API Judilibre (Cour de cassation)...")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(LegiTheme.accentSoft(scheme))
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                        } else if !result.judilibreMatches.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    Image(systemName: "checkmark.seal.fill")
                                        .foregroundColor(LegiTheme.vigueurFg(scheme))
                                    Text("CONFIRMÉ VIA JUDILIBRE (COUR DE CASSATION)")
                                        .font(.system(size: 10.5, weight: .bold))
                                        .foregroundColor(LegiTheme.vigueurFg(scheme))
                                }
                                ForEach(result.judilibreMatches) { dec in
                                    HStack(alignment: .top, spacing: 8) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 6) {
                                                Text(dec.formattedCitation)
                                                    .font(.system(size: 12, weight: .bold))
                                                if dec.isPublishedBulletin {
                                                    Text(dec.publicationLabel)
                                                        .font(.system(size: 9.5, weight: .bold))
                                                        .padding(.horizontal, 5)
                                                        .padding(.vertical, 1)
                                                        .background(LegiTheme.vigueurBg(scheme))
                                                        .foregroundColor(LegiTheme.vigueurFg(scheme))
                                                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                                }
                                                if !dec.solution.isEmpty {
                                                    Text(dec.solution)
                                                        .font(.system(size: 10, weight: .semibold))
                                                        .foregroundColor(.secondary)
                                                }
                                            }
                                            if !dec.summary.isEmpty {
                                                Text(dec.summary)
                                                    .font(.system(size: 11.5))
                                                    .foregroundColor(.secondary)
                                                    .lineLimit(2)
                                            }
                                        }
                                        Spacer()
                                        if let url = dec.officialURL {
                                            Button("Décision") {
                                                NSWorkspace.shared.open(url)
                                            }
                                            .buttonStyle(.bordered)
                                            .controlSize(.mini)
                                        }
                                    }
                                    .padding(8)
                                    .background(LegiTheme.canvas(scheme))
                                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                }
                            }
                            .padding(10)
                            .background(LegiTheme.vigueurBg(scheme).opacity(scheme == .dark ? 0.35 : 0.45))
                            .overlay(
                                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                    .stroke(LegiTheme.vigueurFg(scheme).opacity(0.3), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                        }

                        // Extracted Jurisprudences Checklist
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("ARRÊTS EXTRAITS (\(vm.selectedIds.count) / \(vm.entries.count))")
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundColor(.secondary)
                                Spacer()
                                if result.usedGemini {
                                    Text("Structuré par Gemini")
                                        .font(.system(size: 10, weight: .bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(LegiTheme.accentSoft(scheme))
                                        .foregroundColor(LegiTheme.accent(scheme))
                                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                }
                            }

                            if vm.entries.isEmpty {
                                Text("Aucune citation d'arrêt isolée détectée — le texte peut être enregistré directement comme note ci-dessous.")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            } else {
                                ForEach(vm.entries) { entry in
                                    let isSelected = vm.selectedIds.contains(entry.id)
                                    HStack(alignment: .top, spacing: 8) {
                                        Toggle("", isOn: Binding(
                                            get: { isSelected },
                                            set: { on in
                                                if on { vm.selectedIds.insert(entry.id) }
                                                else { vm.selectedIds.remove(entry.id) }
                                            }
                                        ))
                                        .labelsHidden()
                                        .toggleStyle(.checkbox)

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(entry.ref)
                                                .font(.system(size: 12.5, weight: .bold))
                                                .foregroundColor(LegiTheme.accent(scheme))
                                            if !entry.summary.isEmpty {
                                                Text(entry.summary)
                                                    .font(.system(size: 11.5))
                                                    .foregroundColor(.secondary)
                                                    .lineLimit(3)
                                            }
                                        }
                                        Spacer()
                                    }
                                    .padding(9)
                                    .background(LegiTheme.surface(scheme))
                                    .overlay(alignment: .leading) {
                                        Rectangle().fill(isSelected ? LegiTheme.accent(scheme) : Color.clear).frame(width: 3)
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                }
                            }
                        }

                        // Auto-Generated Note for Annotations
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(result.hasAnnotations ? "NOTE D'ANNOTATIONS GÉNÉRÉE AUTOMATIQUEMENT" : "NOTE PERSONNELLE (OPTIONNELLE)")
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundColor(result.hasAnnotations ? LegiTheme.accent(scheme) : .secondary)
                                Spacer()
                                if result.hasAnnotations {
                                    Text("Annotations détectées")
                                        .font(.system(size: 10, weight: .bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(LegiTheme.accentSoft(scheme))
                                        .foregroundColor(LegiTheme.accent(scheme))
                                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                                }
                            }

                            TextEditor(text: $vm.noteText)
                                .font(.system(size: 12.5))
                                .frame(minHeight: 110)
                                .padding(6)
                                .background(LegiTheme.canvas(scheme))
                                .overlay(
                                    RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                        .stroke(LegiTheme.border(scheme), lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                        }

                        // Tags & Paper Ref
                        HStack(spacing: 12) {
                            Text("Code papier :")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.secondary)
                            TextField("Ex : Dalloz 2026, p. 1428", text: $vm.paperRef)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12))
                                .frame(width: 210)
                            Spacer()
                        }

                        HStack(spacing: 6) {
                            Text("Tags :")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.secondary)
                            ForEach(vm.tags, id: \.self) { tag in
                                HStack(spacing: 4) {
                                    Text(tag)
                                        .font(.system(size: 11, weight: .semibold))
                                    Button {
                                        vm.tags.removeAll { $0 == tag }
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 8.5, weight: .bold))
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(LegiTheme.accentSoft(scheme))
                                .foregroundColor(LegiTheme.accent(scheme))
                                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                            }
                            TextField("+ Tag", text: $vm.newTagText)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 11.5))
                                .frame(width: 110)
                                .onSubmit {
                                    let t = vm.newTagText.trimmingCharacters(in: .whitespacesAndNewlines)
                                    if !t.isEmpty && !vm.tags.contains(where: { $0.caseInsensitiveCompare(t) == .orderedSame }) {
                                        vm.tags.append(t)
                                    }
                                    vm.newTagText = ""
                                }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .frame(maxHeight: 490)
                .onAppear { vm.load(from: result, fallbackArticle: app.currentArticle) }
                .onChange(of: result.usedGemini) { _, used in
                    if used { vm.applyRefinement(from: result) }
                }

                Divider()

                HStack {
                    Button("Configurer Judilibre / IA...") {
                        app.isIntegrationsSheetOpen = true
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(LegiTheme.accent(scheme))

                    Spacer()

                    Button("Annuler") {
                        app.dismissSmartAnalysis()
                        dismiss()
                    }
                    .buttonStyle(.bordered)

                    Button("Enregistrer dans la note") {
                        let chosenEntries = vm.entries.filter { vm.selectedIds.contains($0.id) }
                        app.commitSmartAnalysis(
                            result,
                            targetCodeId: vm.targetCodeId,
                            targetArticleNum: vm.targetArticleNum,
                            selectedEntries: chosenEntries,
                            customNoteText: vm.noteText,
                            selectedTags: vm.tags,
                            paperRef: vm.paperRef
                        )
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(LegiTheme.accent(scheme))
                    .disabled(vm.targetArticleNum.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            } else {
                Text("Aucune analyse en cours. Copiez une jurisprudence ou annotation puis utilisez ⌘⇧V.")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .padding(.vertical, 24)
            }
        }
        .padding(22)
        .frame(width: 680)
    }
}

// MARK: - Integrations Settings Sheet (API Judilibre + IA / Veille JS)

private final class IntegrationsViewModel: ObservableObject {
    @Published var isTesting: Bool = false
    @Published var testSuccess: Bool? = nil
    @Published var testMessage: String = ""
}

struct IntegrationsSheetView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @StateObject private var vm = IntegrationsViewModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("API Judilibre & Assistant IA")
                        .font(.system(size: 17, weight: .bold))
                    Text("Cour de cassation (PISTE — gratuit & officiel) et veille intelligente au copier-coller.")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button("Fermer") { dismiss() }
                    .buttonStyle(.bordered)
            }

            // Section 1 : Judilibre
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "building.columns.fill")
                        .foregroundColor(LegiTheme.accent(scheme))
                    Text("API officielle Judilibre (Cour de cassation)")
                        .font(.system(size: 13.5, weight: .bold))
                    Spacer()
                    StatusBadgeView(
                        etat: app.isJudilibreConfigured ? "VIGUEUR" : "MODIFIE",
                        customText: app.isJudilibreConfigured ? "CONFIGURÉE" : "NON CONFIGURÉE"
                    )
                }

                HStack(spacing: 12) {
                    Picker("Authentification", selection: $app.judilibreAuthMode) {
                        ForEach(JudilibreAuthMode.allCases) { m in
                            Text(m.label).tag(m)
                        }
                    }
                    .frame(width: 280)

                    Picker("Environnement", selection: $app.judilibreEnvironment) {
                        ForEach(JudilibreEnvironment.allCases) { e in
                            Text(e.label).tag(e)
                        }
                    }
                    .frame(width: 210)
                }

                if app.judilibreAuthMode == .keyId {
                    HStack(spacing: 8) {
                        Text("KeyId :")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 90, alignment: .leading)
                        SecureField("Collez votre clé API KeyId fournie par PISTE", text: $app.judilibreKeyId)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12, design: .monospaced))
                    }
                } else {
                    VStack(spacing: 6) {
                        HStack(spacing: 8) {
                            Text("Client ID :")
                                .font(.system(size: 12, weight: .semibold))
                                .frame(width: 90, alignment: .leading)
                            TextField("Client ID OAuth2 PISTE", text: $app.judilibreClientId)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12, design: .monospaced))
                        }
                        HStack(spacing: 8) {
                            Text("Client Secret :")
                                .font(.system(size: 12, weight: .semibold))
                                .frame(width: 90, alignment: .leading)
                            SecureField("Client Secret OAuth2 PISTE", text: $app.judilibreClientSecret)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12, design: .monospaced))
                        }
                    }
                }

                HStack(spacing: 10) {
                    Button {
                        runTest()
                    } label: {
                        HStack(spacing: 6) {
                            if vm.isTesting {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "network")
                            }
                            Text("Tester la connexion")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(LegiTheme.accent(scheme))
                    .disabled(vm.isTesting || !app.isJudilibreConfigured)

                    Button("Ouvrir piste.gouv.fr") {
                        if let url = URL(string: "https://piste.gouv.fr/") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.bordered)

                    Spacer()
                }

                if let ok = vm.testSuccess {
                    HStack(spacing: 6) {
                        Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundColor(ok ? .green : .red)
                        Text(vm.testMessage)
                            .font(.system(size: 11.5))
                            .textSelection(.enabled)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background((ok ? Color.green : Color.red).opacity(0.11))
                    .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                }

                Text("Obtention gratuite (2 min) : créez un compte sur piste.gouv.fr → créez une application → abonnez-la à l'API Judilibre (acceptez les CGU) → copiez la clé KeyId.")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .background(LegiTheme.surface(scheme))
            .overlay(
                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))

            // Section 2 : Assistant IA & Veille copier-coller
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "sparkles")
                        .foregroundColor(LegiTheme.accent(scheme))
                    Text("Assistant IA — Détection JS & Annotations")
                        .font(.system(size: 13.5, weight: .bold))
                }

                Toggle(isOn: $app.isSmartClipboardWatchEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Activer la veille automatique du presse-papiers (✨ Veille JS)")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text("Dès que vous copiez vous-même une jurisprudence ou annotation (⌘C), LégiLocal propose de créer la note et de vérifier les pourvois sur Judilibre. 100 % local, désactivable à tout moment.")
                            .font(.system(size: 11.5))
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(.switch)

                Divider()

                VStack(alignment: .leading, spacing: 4) {
                    Text("Clé API Gemini (optionnelle — pour la synthèse IA avancée des annotations longues)")
                        .font(.system(size: 12, weight: .semibold))
                    HStack(spacing: 8) {
                        SecureField("AIza... (optionnel, l'analyse hors ligne fonctionne sans clé)", text: $app.geminiApiKey)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12, design: .monospaced))
                        if app.isGeminiConfigured {
                            Text("Active")
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(LegiTheme.vigueurBg(scheme))
                                .foregroundColor(LegiTheme.vigueurFg(scheme))
                                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                        }
                    }
                }
            }
            .padding(14)
            .background(LegiTheme.surface(scheme))
            .overlay(
                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
        }
        .padding(22)
        .frame(width: 620)
    }

    private func runTest() {
        vm.isTesting = true
        vm.testSuccess = nil
        vm.testMessage = ""
        Task {
            let result = await app.testJudilibreConnection()
            vm.isTesting = false
            switch result {
            case .success(let total):
                vm.testSuccess = true
                vm.testMessage = "Connexion réussie ! API Judilibre accessible (\(total.formatted()) décisions sur « contrat »)."
            case .failure(let error):
                vm.testSuccess = false
                vm.testMessage = error.localizedDescription
            }
        }
    }
}
