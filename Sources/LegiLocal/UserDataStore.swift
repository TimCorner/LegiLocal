import Foundation

final class UserDataStore {
    let appSupportDir: URL
    let notesURL: URL
    let bookmarksURL: URL
    let highlightsURL: URL
    let recentsURL: URL
    let quickAccessURL: URL
    let judilibreCacheURL: URL
    let userDbURL: URL

    init() {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        self.appSupportDir = base.appendingPathComponent("LegiLocal", isDirectory: true)
        try? fm.createDirectory(at: appSupportDir, withIntermediateDirectories: true)
        self.notesURL = appSupportDir.appendingPathComponent("notes.json")
        self.bookmarksURL = appSupportDir.appendingPathComponent("bookmarks.json")
        self.highlightsURL = appSupportDir.appendingPathComponent("highlights.json")
        self.recentsURL = appSupportDir.appendingPathComponent("recents.json")
        self.quickAccessURL = appSupportDir.appendingPathComponent("quick_access.json")
        self.judilibreCacheURL = appSupportDir.appendingPathComponent("judilibre_cache.json")
        self.userDbURL = appSupportDir.appendingPathComponent("codes.sqlite")
    }

    func loadNotes() -> [String: ArticleNote] {
        guard let data = try? Data(contentsOf: notesURL),
              let decoded = try? JSONDecoder().decode([String: ArticleNote].self, from: data) else {
            return [:]
        }
        return decoded
    }

    func saveNotes(_ notes: [String: ArticleNote]) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(notes) {
            try? data.write(to: notesURL, options: .atomic)
        }
    }

    func loadBookmarks() -> [BookmarkItem] {
        guard let data = try? Data(contentsOf: bookmarksURL),
              let decoded = try? JSONDecoder().decode([BookmarkItem].self, from: data) else {
            return []
        }
        return decoded
    }

    func saveBookmarks(_ items: [BookmarkItem]) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted]
        if let data = try? enc.encode(items) {
            try? data.write(to: bookmarksURL, options: .atomic)
        }
    }

    func loadHighlights() -> [String: [TextHighlight]] {
        guard let data = try? Data(contentsOf: highlightsURL),
              let decoded = try? JSONDecoder().decode([String: [TextHighlight]].self, from: data) else {
            return [:]
        }
        return decoded
    }

    func saveHighlights(_ map: [String: [TextHighlight]]) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(map) {
            try? data.write(to: highlightsURL, options: .atomic)
        }
    }

    func loadRecents() -> [RecentArticleItem] {
        guard let data = try? Data(contentsOf: recentsURL),
              let decoded = try? JSONDecoder().decode([RecentArticleItem].self, from: data) else {
            return []
        }
        return decoded
    }

    func saveRecents(_ items: [RecentArticleItem]) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted]
        if let data = try? enc.encode(items) {
            try? data.write(to: recentsURL, options: .atomic)
        }
    }

    func loadQuickAccess() -> [String: [QuickAccessItem]] {
        guard let data = try? Data(contentsOf: quickAccessURL),
              let decoded = try? JSONDecoder().decode([String: [QuickAccessItem]].self, from: data) else {
            return [:]
        }
        return decoded
    }

    func saveQuickAccess(_ map: [String: [QuickAccessItem]]) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(map) {
            try? data.write(to: quickAccessURL, options: .atomic)
        }
    }

    func loadJudilibreCache() -> [String: [JudilibreDecision]] {
        guard let data = try? Data(contentsOf: judilibreCacheURL),
              let decoded = try? JSONDecoder().decode([String: [JudilibreDecision]].self, from: data) else {
            return [:]
        }
        return decoded
    }

    func saveJudilibreCache(_ map: [String: [JudilibreDecision]]) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(map) {
            try? data.write(to: judilibreCacheURL, options: .atomic)
        }
    }

    func exportBackupData(
        notes: [String: ArticleNote],
        bookmarks: [BookmarkItem],
        highlights: [String: [TextHighlight]]
    ) -> Data? {
        let backup = UserDataBackup(
            version: 1,
            exportedAt: ISO8601DateFormatter().string(from: Date()),
            notes: notes,
            bookmarks: bookmarks,
            highlights: highlights
        )
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? enc.encode(backup)
    }

    func decodeBackupData(_ data: Data) -> UserDataBackup? {
        try? JSONDecoder().decode(UserDataBackup.self, from: data)
    }

    func generateMarkdownExport(notes: [String: ArticleNote]) -> String {
        let sorted = notes.values.sorted { ($0.codeTitre + $0.num) < ($1.codeTitre + $1.num) }
        var lines: [String] = ["# Mes notes & jurisprudences — LégiLocal\n"]
        for n in sorted {
            lines.append("## \(n.codeTitre) — Article \(n.num)")
            if !n.tags.isEmpty {
                lines.append("*Collections :* \(n.tags.joined(separator: ", "))")
            }
            if !n.paperRef.trimmingCharacters(in: .whitespaces).isEmpty {
                lines.append("*Code papier :* \(n.paperRef)")
            }
            if !n.jurisprudences.isEmpty {
                lines.append("\n### Jurisprudences")
                for jp in n.jurisprudences {
                    let sum = jp.summary.trimmingCharacters(in: .whitespaces)
                    lines.append("- **\(jp.ref)**\(sum.isEmpty ? "" : " : \(sum)")")
                }
            }
            let body = n.content.trimmingCharacters(in: .whitespacesAndNewlines)
            if !body.isEmpty {
                lines.append("\n### Notes personnelles\n\(body)")
            }
            lines.append("\n---\n")
        }
        return lines.joined(separator: "\n")
    }
}
