import SwiftUI

struct VersionsPanelView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme
    let detail: ArticleDetail

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                HStack(spacing: 6) {
                    Text("VERSIONS")
                        .font(.system(size: app.fsz(11), weight: .bold))
                        .tracking(0.5)
                        .foregroundColor(.secondary)
                    Text("\(detail.versions.count)")
                        .font(.system(size: app.fsz(10.5), weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(LegiTheme.accentSoft(scheme))
                        .foregroundColor(LegiTheme.accent(scheme))
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                }
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        app.showVersionsPanel = false
                    }
                } label: {
                    Image(systemName: "sidebar.right")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Replier le volet des versions (⌘⇧\\)")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(detail.versions) { ver in
                        let isActive = ver.id == detail.article.id
                        let finLabel = (ver.dateFin.isEmpty || ver.dateFin == "2999-01-01")
                            ? "aujourd'hui"
                            : LegiFormatters.formatDateFr(ver.dateFin)

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                StatusBadgeView(etat: ver.etat)
                                Spacer()
                                Text("Art. \(ver.num)")
                                    .font(.system(size: app.fsz(11)))
                                    .foregroundColor(.secondary)
                            }

                            Text("Du \(LegiFormatters.formatDateFr(ver.dateDebut)) au \(finLabel)")
                                .font(.system(size: app.fsz(12.5), weight: .semibold))
                                .fixedSize(horizontal: false, vertical: true)

                            if !ver.modifier.isEmpty {
                                Text(ver.modifier)
                                    .font(.system(size: app.fsz(11.5)))
                                    .foregroundColor(.secondary)
                                    .lineLimit(3)
                            }

                            if !isActive {
                                Button {
                                    app.toggleDiff(compareWithVersionId: ver.id)
                                } label: {
                                    Label("Comparer", systemImage: "arrow.left.arrow.right")
                                        .font(.system(size: app.fsz(11), weight: .semibold))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                                .padding(.top, 2)
                            }
                        }
                        .padding(11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(isActive ? LegiTheme.canvas(scheme) : LegiTheme.canvas(scheme).opacity(0.85))
                        .overlay(alignment: .leading) {
                            if isActive {
                                Rectangle()
                                    .fill(LegiTheme.accent(scheme))
                                    .frame(width: 3)
                            }
                        }
                        .overlay(
                            RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                                .stroke(isActive ? LegiTheme.accent(scheme) : LegiTheme.border(scheme), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if AppState.isCommandClick {
                                app.openArticle(id: ver.id, forceNewTab: true)
                            } else if !isActive {
                                app.openArticle(id: ver.id, skipTab: true)
                            }
                        }
                        .contextMenu {
                            Button("Ouvrir cette version dans un nouvel onglet") {
                                app.openArticle(id: ver.id, forceNewTab: true)
                            }
                            if !isActive {
                                Button("Comparer avec la version affichée") {
                                    app.toggleDiff(compareWithVersionId: ver.id)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 24)
            }
        }
        .frame(width: (275 * min(CGFloat(app.uiScale), 1.25)).rounded())
        .background(LegiTheme.surface(scheme))
        .overlay(alignment: .leading) {
            Rectangle().fill(LegiTheme.border(scheme)).frame(width: 1)
        }
    }
}
