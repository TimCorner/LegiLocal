import SwiftUI

struct SidebarView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(activeCodeTitleUpper)
                    .font(.system(size: app.fsz(11), weight: .bold))
                    .tracking(0.5)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        app.showSidebar = false
                    }
                } label: {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Replier le sommaire (⌘\\)")
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 8)

            // Filter box
            HStack(spacing: 6) {
                Image(systemName: "line.3.horizontal.decrease")
                    .font(.system(size: app.fsz(11)))
                    .foregroundColor(.secondary)
                TextField("Filtrer le sommaire...", text: $app.sidebarFilter)
                    .textFieldStyle(.plain)
                    .font(.system(size: app.fsz(12)))
                if !app.sidebarFilter.isEmpty {
                    Button { app.sidebarFilter = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(LegiTheme.canvas(scheme))
            .overlay(
                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                    .stroke(LegiTheme.border(scheme), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
            .padding(.horizontal, 10)
            .padding(.bottom, 8)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    let roots = app.childSections(of: app.activeCodeId)
                    if roots.isEmpty {
                        Text("Aucune section pour cette date.")
                            .font(.system(size: app.fsz(12)))
                            .foregroundColor(.secondary)
                            .padding(12)
                    } else {
                        ForEach(roots) { sec in
                            SectionTreeNodeView(section: sec, depth: 0)
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 24)
            }
        }
        .frame(width: (280 * min(CGFloat(app.uiScale), 1.25)).rounded())
        .background(LegiTheme.surface(scheme))
        .overlay(alignment: .trailing) {
            Rectangle().fill(LegiTheme.border(scheme)).frame(width: 1)
        }
    }
    private var activeCodeTitleUpper: String {
        if let found = app.availableCodes.first(where: { $0.id == app.activeCodeId }) {
            return found.titre.uppercased()
        }
        return app.activeCodeId == LegiCodeID.penal ? "CODE PÉNAL" : "CODE CIVIL"
    }
}

private struct SectionTreeNodeView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme
    let section: SectionItem
    let depth: Int

    private var isExpanded: Bool { app.expandedSections.contains(section.id) }
    private var isActive: Bool { app.activeSectionId == section.id }
    private var isAbrogated: Bool {
        section.etat == "ABROGE" || (!section.dateFin.isEmpty && section.dateFin != "2999-01-01" && section.dateFin <= app.selectedIsoDate)
    }

    private var matchesFilter: Bool {
        let f = app.sidebarFilter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if f.isEmpty { return true }
        return section.titre.lowercased().contains(f)
    }

    var body: some View {
        let children = isExpanded ? app.childSections(of: section.id) : []
        if matchesFilter || !children.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .top, spacing: 5) {
                    Button {
                        if section.childSectionCount > 0 {
                            app.toggleTreeSection(section.id)
                        }
                    } label: {
                        Image(systemName: section.childSectionCount > 0 ? (isExpanded ? "chevron.down" : "chevron.right") : "circle.fill")
                            .font(.system(size: section.childSectionCount > 0 ? 9.5 : 4.5, weight: .bold))
                            .foregroundColor(.secondary)
                            .frame(width: 14, height: 16)
                    }
                    .buttonStyle(.plain)

                    Text(section.titre)
                        .font(.system(size: app.fsz(12.5), weight: isActive ? .semibold : .regular))
                        .foregroundColor(isActive ? LegiTheme.accent(scheme) : .primary)
                        .opacity(isAbrogated ? 0.58 : 1.0)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 5.5)
                .padding(.horizontal, 7)
                .padding(.leading, CGFloat(depth * 12))
                .background(isActive ? LegiTheme.accentSoft(scheme) : Color.clear)
                .overlay(alignment: .leading) {
                    if isActive {
                        Rectangle()
                            .fill(LegiTheme.accent(scheme))
                            .frame(width: 2.5)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
                .contentShape(Rectangle())
                .onTapGesture {
                    if section.childSectionCount > 0 && !isExpanded {
                        app.toggleTreeSection(section.id)
                    }
                    app.openSection(codeId: app.activeCodeId, sectionId: section.id, inNewTab: AppState.isCommandClick)
                }
                .contextMenu {
                    Button("Ouvrir dans un nouvel onglet") {
                        app.openSection(codeId: app.activeCodeId, sectionId: section.id, inNewTab: true)
                    }
                }

                if isExpanded {
                    ForEach(children) { child in
                        SectionTreeNodeView(section: child, depth: depth + 1)
                    }
                }
            }
        }
    }
}
