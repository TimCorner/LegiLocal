import SwiftUI
import AppKit

enum LegiTheme {
    static let bleuFrance = Color(red: 0.0, green: 0.0, blue: 0.569)          // #000091
    static let bleuFranceLight = Color(red: 0.52, green: 0.52, blue: 0.96)  // #8585F6 (dark mode)
    static let rougeMarianne = Color(red: 0.882, green: 0.0, blue: 0.059)   // #E1000F

    // Rayons DSFR × macOS Moderne (Proposition B)
    static let radius: CGFloat = 4
    static let badgeRadius: CGFloat = 3

    static func accent(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? bleuFranceLight : bleuFrance
    }

    static func accentSoft(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? bleuFranceLight.opacity(0.16) : bleuFrance.opacity(0.08)
    }

    static func surface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.11) : Color(red: 0.965, green: 0.965, blue: 0.972)
    }

    static func canvas(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.075) : Color.white
    }

    static func border(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.12) : Color(white: 0.85)
    }

    // Carte éditoriale épurée pour le texte législatif (Proposition B : coins 4pt + filet Bleu France 4pt)
    static func lawCardBackground(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.125) : Color.white
    }

    static func lawCardBorder(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.14) : Color(white: 0.84)
    }

    static func lawCardShadow(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.black.opacity(0.32) : Color(red: 0.0, green: 0.0, blue: 0.35).opacity(0.06)
    }

    // Badges DSFR officiels (vert menthe #B8FEC9 / #18753C)
    static func vigueurBg(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.12, green: 0.36, blue: 0.20)
            : Color(red: 0.722, green: 0.996, blue: 0.788)
    }

    static func vigueurFg(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.62, green: 0.96, blue: 0.72)
            : Color(red: 0.094, green: 0.459, blue: 0.235)
    }

    static func swatchColor(_ color: HighlightColor) -> Color {
        switch color {
        case .yellow: return Color(red: 0.99, green: 0.85, blue: 0.22)
        case .green:  return Color(red: 0.38, green: 0.84, blue: 0.52)
        case .pink:   return Color(red: 0.98, green: 0.55, blue: 0.72)
        case .blue:   return Color(red: 0.42, green: 0.74, blue: 0.99)
        }
    }

    static func highlightNSColor(_ color: HighlightColor, dark: Bool) -> NSColor {
        if dark {
            switch color {
            case .yellow: return NSColor(calibratedRed: 0.95, green: 0.78, blue: 0.12, alpha: 0.34)
            case .green:  return NSColor(calibratedRed: 0.22, green: 0.82, blue: 0.44, alpha: 0.32)
            case .pink:   return NSColor(calibratedRed: 0.96, green: 0.38, blue: 0.62, alpha: 0.34)
            case .blue:   return NSColor(calibratedRed: 0.26, green: 0.64, blue: 0.98, alpha: 0.34)
            }
        } else {
            switch color {
            case .yellow: return NSColor(calibratedRed: 1.00, green: 0.93, blue: 0.48, alpha: 0.78)
            case .green:  return NSColor(calibratedRed: 0.72, green: 0.96, blue: 0.78, alpha: 0.78)
            case .pink:   return NSColor(calibratedRed: 1.00, green: 0.80, blue: 0.88, alpha: 0.80)
            case .blue:   return NSColor(calibratedRed: 0.75, green: 0.90, blue: 1.00, alpha: 0.80)
            }
        }
    }
}

enum LegiFormatters {
    private static let isoFmt: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let frMonths = [
        "janvier", "février", "mars", "avril", "mai", "juin",
        "juillet", "août", "septembre", "octobre", "novembre", "décembre"
    ]
    private static let frShortMonths = [
        "janv.", "févr.", "mars", "avr.", "mai", "juin",
        "juil.", "août", "sept.", "oct.", "nov.", "déc."
    ]

    static func isoString(from date: Date) -> String {
        isoFmt.string(from: date)
    }

    static func date(fromIso iso: String) -> Date? {
        isoFmt.date(from: iso)
    }

    static func formatDateFr(_ iso: String) -> String {
        if iso.isEmpty || iso == "2999-01-01" { return "aujourd'hui" }
        let parts = iso.split(separator: "-")
        guard parts.count == 3,
              let m = Int(parts[1]), m >= 1, m <= 12,
              let d = Int(parts[2]) else { return iso }
        let dayStr = d == 1 ? "1er" : String(format: "%02d", d)
        return "\(dayStr) \(frMonths[m - 1]) \(parts[0])"
    }

    static func formatShortDateFr(_ iso: String) -> String {
        if iso.isEmpty || iso == isoString(from: Date()) { return "Aujourd'hui" }
        let parts = iso.split(separator: "-")
        guard parts.count == 3,
              let m = Int(parts[1]), m >= 1, m <= 12,
              let d = Int(parts[2]) else { return iso }
        return "\(d) \(frShortMonths[m - 1]) \(parts[0])"
    }

    static func formatValidity(etat: String, debut: String, fin: String) -> String {
        let hasFin = !fin.isEmpty && fin != "2999-01-01"
        if etat == "VIGUEUR" && !hasFin {
            return debut.isEmpty ? "En vigueur" : "En vigueur depuis le \(formatDateFr(debut))"
        }
        if !debut.isEmpty && hasFin {
            return "En vigueur du \(formatDateFr(debut)) au \(formatDateFr(fin))"
        }
        if !debut.isEmpty {
            return "À compter du \(formatDateFr(debut))"
        }
        return ""
    }

    static func stripHtml(_ html: String) -> String {
        html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private struct UIScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1.0
}

extension EnvironmentValues {
    var uiScale: CGFloat {
        get { self[UIScaleKey.self] }
        set { self[UIScaleKey.self] = newValue }
    }
}

struct StatusBadgeView: View {
    let etat: String
    var customText: String? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.uiScale) private var uiScale

    var body: some View {
        let upper = etat.uppercased()
        let display = customText ?? label(for: upper)
        let s = min(uiScale, 1.3)
        if !display.isEmpty {
            Text(display)
                .font(.system(size: 10.5 * s, weight: .bold))
                .tracking(0.3)
                .textCase(.uppercase)
                .padding(.horizontal, 7 * s)
                .padding(.vertical, 3 * s)
                .background(bgColor(for: upper))
                .foregroundColor(fgColor(for: upper))
                .clipShape(RoundedRectangle(cornerRadius: LegiTheme.badgeRadius, style: .continuous))
        }
    }

    private func label(for e: String) -> String {
        switch e {
        case "VIGUEUR": return "En vigueur"
        case "ABROGE": return "Abrogé"
        case "PERIME": return "Périmé"
        case "VIGUEUR_DIFF": return "Version future"
        case "MODIFIE", "MODIFIE_MORT_NE": return "Modifié"
        default: return e
        }
    }

    private func fgColor(for e: String) -> Color {
        switch e {
        case "VIGUEUR": return LegiTheme.vigueurFg(scheme)
        case "ABROGE", "PERIME": return scheme == .dark ? Color(red: 0.98, green: 0.52, blue: 0.52) : Color(red: 0.80, green: 0.11, blue: 0.11)
        case "VIGUEUR_DIFF": return scheme == .dark ? Color(red: 0.78, green: 0.55, blue: 0.98) : Color(red: 0.45, green: 0.12, blue: 0.74)
        default: return LegiTheme.accent(scheme)
        }
    }

    private func bgColor(for e: String) -> Color {
        if e == "VIGUEUR" { return LegiTheme.vigueurBg(scheme) }
        return fgColor(for: e).opacity(scheme == .dark ? 0.20 : 0.12)
    }
}

struct DsfrOutlineButton: View {
    let title: String
    let icon: String
    var isActive: Bool = false
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.uiScale) private var uiScale

    var body: some View {
        let s = min(uiScale, 1.25)
        Button(action: action) {
            HStack(spacing: 6 * s) {
                Image(systemName: icon)
                    .font(.system(size: 11.5 * s, weight: .semibold))
                Text(title)
                    .font(.system(size: 12 * s, weight: .semibold))
            }
            .padding(.horizontal, 12 * s)
            .frame(height: (31 * s).rounded())
            .background(isActive ? LegiTheme.accent(scheme) : LegiTheme.canvas(scheme))
            .foregroundColor(isActive ? (scheme == .dark ? .black : .white) : LegiTheme.accent(scheme))
            .overlay(
                RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous)
                    .stroke(LegiTheme.accent(scheme), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: LegiTheme.radius, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
