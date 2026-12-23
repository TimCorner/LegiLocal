import SwiftUI
import AppKit

struct UpdateSheetView: View {
    @ObservedObject var updater: UpdateManager
    @Environment(\.colorScheme) private var scheme

    private var isBusy: Bool {
        switch updater.phase {
        case .downloading, .extracting, .installing:
            return true
        default:
            return false
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let release = updater.availableRelease {
                headerSection(release)
                notesCard(release)
                safetyNote
                dynamicStatusSection(release)
                footerButtons(release)
            } else {
                fallbackView
            }
        }
        .padding(22)
        .frame(width: 500)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Header

    @ViewBuilder
    private func headerSection(_ release: AppReleaseInfo) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                    .fill(LegiTheme.accentSoft(scheme))
                    .frame(width: 44, height: 44)
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 23, weight: .semibold))
                    .foregroundColor(LegiTheme.accent(scheme))
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("Nouvelle mise à jour disponible")
                    .font(.system(size: 17, weight: .bold))

                HStack(spacing: 8) {
                    Text("Version \(release.version)")
                        .font(.system(size: 11.5, weight: .bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(LegiTheme.accent(scheme))
                        .foregroundColor(scheme == .dark ? .black : .white)
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))

                    Text("Publiée le \(release.publishedDateFr)")
                        .font(.system(size: 12.5))
                        .foregroundColor(.secondary)

                    if !release.formattedSize.isEmpty {
                        Text("· \(release.formattedSize)")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                }

                Text("Version actuelle : \(updater.currentVersion)")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary.opacity(0.85))
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: - Release Notes Card

    @ViewBuilder
    private func notesCard(_ release: AppReleaseInfo) -> some View {
        let blocks = ReleaseNoteBlock.parse(release.summaryMarkdown)

        VStack(alignment: .leading, spacing: 8) {
            Text("NOUVEAUTÉS ET INFORMATIONS")
                .font(.system(size: 10.5, weight: .bold))
                .tracking(0.5)
                .foregroundColor(.secondary)

            ScrollView {
                VStack(alignment: .leading, spacing: 7) {
                    if blocks.isEmpty {
                        Text("Améliorations générales et corrections de bugs.")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(blocks) { block in
                            switch block {
                            case .heading(_, let text):
                                Text(formattedInline(text))
                                    .font(.system(size: 13, weight: .bold))
                                    .padding(.top, 2)
                            case .bullet(_, let text):
                                HStack(alignment: .top, spacing: 8) {
                                    Circle()
                                        .fill(LegiTheme.accent(scheme))
                                        .frame(width: 5, height: 5)
                                        .padding(.top, 6)
                                    Text(formattedInline(text))
                                        .font(.system(size: 13))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            case .paragraph(_, let text):
                                Text(formattedInline(text))
                                    .font(.system(size: 13))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 2)
            }
            .frame(maxHeight: 220)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LegiTheme.surface(scheme))
        .overlay(
            RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                .stroke(LegiTheme.border(scheme), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
    }

    // MARK: - Data Safety Note

    private var safetyNote: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 13))
                .foregroundColor(.green)
            Text("Vos notes, favoris, surlignages et votre base DILA restent intacts.")
                .font(.system(size: 12))
                .foregroundColor(.secondary)
        }
    }

    // MARK: - Dynamic Phase Section

    @ViewBuilder
    private func dynamicStatusSection(_ release: AppReleaseInfo) -> some View {
        switch updater.phase {
        case .downloading(let progress, let downloaded, let total):
            VStack(alignment: .leading, spacing: 7) {
                ProgressView(value: progress, total: 1.0)
                    .progressViewStyle(.linear)
                    .tint(LegiTheme.accent(scheme))

                HStack {
                    Text(downloadLabel(progress: progress, downloaded: downloaded, total: total))
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(.secondary)
                    Spacer()
                    Button("Annuler") {
                        updater.cancelDownload()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(12)
            .background(LegiTheme.surface(scheme))
            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))

        case .extracting:
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                Text("Décompression et vérification…")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(.secondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LegiTheme.surface(scheme))
            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))

        case .installing:
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                Text("Installation et redémarrage de LégiLocal…")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(.secondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LegiTheme.surface(scheme))
            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))

        case .failed(let message):
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                    Text(message)
                        .font(.system(size: 12))
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    Spacer()
                    Button("Ouvrir sur GitHub") {
                        NSWorkspace.shared.open(release.htmlURL)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.red.opacity(scheme == .dark ? 0.2 : 0.1))
            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))

        default:
            EmptyView()
        }
    }

    // MARK: - Footer Buttons

    @ViewBuilder
    private func footerButtons(_ release: AppReleaseInfo) -> some View {
        HStack(spacing: 10) {
            Button("Ignorer cette version") {
                updater.skipCurrentAvailableVersion()
            }
            .buttonStyle(.plain)
            .font(.system(size: 12))
            .foregroundColor(.secondary)
            .disabled(isBusy)

            Spacer()

            Button("Plus tard") {
                updater.remindLater()
            }
            .buttonStyle(.bordered)
            .disabled(isBusy)

            Button("Installer et relancer") {
                updater.installAvailableUpdate()
            }
            .buttonStyle(.borderedProminent)
            .tint(LegiTheme.accent(scheme))
            .disabled(isBusy)
        }
    }

    // MARK: - Fallback View

    private var fallbackView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Aucune mise à jour disponible")
                .font(.system(size: 16, weight: .bold))
            Text("Vous utilisez déjà la dernière version de LégiLocal (\(updater.currentVersion)).")
                .font(.system(size: 13))
                .foregroundColor(.secondary)
            HStack {
                Spacer()
                Button("Fermer") {
                    updater.isUpdateSheetOpen = false
                }
                .buttonStyle(.borderedProminent)
                .tint(LegiTheme.accent(scheme))
            }
        }
    }

    // MARK: - Helpers

    private func formattedInline(_ text: String) -> AttributedString {
        if let attr = try? AttributedString(
            markdown: text,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return attr
        }
        return AttributedString(text)
    }

    private func downloadLabel(progress: Double, downloaded: Int64, total: Int64) -> String {
        let fmt = ByteCountFormatter()
        fmt.countStyle = .file
        let downStr = fmt.string(fromByteCount: downloaded)
        if total > 0 {
            let totalStr = fmt.string(fromByteCount: total)
            let pct = Int((progress * 100).rounded())
            return "Téléchargement… \(downStr) / \(totalStr) (\(pct) %)"
        }
        return "Téléchargement… \(downStr)"
    }
}
