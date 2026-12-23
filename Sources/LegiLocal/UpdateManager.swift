import Foundation
import AppKit

// MARK: - Release Models

struct AppReleaseInfo: Equatable, Identifiable {
    var id: String { tagName }
    let tagName: String
    let version: String
    let title: String
    let publishedAtISO: String
    let publishedDateFr: String
    let summaryMarkdown: String
    let htmlURL: URL
    let zipAssetURL: URL?
    let zipAssetSize: Int64

    var formattedSize: String {
        guard zipAssetSize > 0 else { return "" }
        let fmt = ByteCountFormatter()
        fmt.countStyle = .file
        return fmt.string(fromByteCount: zipAssetSize)
    }
}

enum UpdatePhase: Equatable {
    case idle
    case checking
    case upToDate(checkedVersion: String)
    case available(AppReleaseInfo)
    case downloading(progress: Double, downloadedBytes: Int64, totalBytes: Int64)
    case extracting
    case installing
    case failed(message: String)
}

enum ReleaseNoteBlock: Identifiable, Equatable {
    case heading(id: Int, text: String)
    case bullet(id: Int, text: String)
    case paragraph(id: Int, text: String)

    var id: Int {
        switch self {
        case .heading(let id, _), .bullet(let id, _), .paragraph(let id, _):
            return id
        }
    }

    static func parse(_ raw: String) -> [ReleaseNoteBlock] {
        let lines = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")

        var blocks: [ReleaseNoteBlock] = []
        var nextId = 0

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }

            if trimmed.hasPrefix("#") {
                let heading = trimmed.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)
                if !heading.isEmpty {
                    blocks.append(.heading(id: nextId, text: heading))
                    nextId += 1
                }
            } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("• ") {
                let body = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                if !body.isEmpty {
                    blocks.append(.bullet(id: nextId, text: body))
                    nextId += 1
                }
            } else if trimmed.hasPrefix("•") {
                let body = String(trimmed.dropFirst(1)).trimmingCharacters(in: .whitespaces)
                if !body.isEmpty {
                    blocks.append(.bullet(id: nextId, text: body))
                    nextId += 1
                }
            } else {
                blocks.append(.paragraph(id: nextId, text: trimmed))
                nextId += 1
            }
        }

        return blocks
    }
}

// MARK: - GitHub API Decodable DTOs

private struct GitHubReleaseDTO: Decodable {
    let tagName: String
    let name: String?
    let body: String?
    let draft: Bool
    let prerelease: Bool
    let publishedAt: String?
    let htmlURL: String
    let assets: [GitHubAssetDTO]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case draft
        case prerelease
        case publishedAt = "published_at"
        case htmlURL = "html_url"
        case assets
    }
}

private struct GitHubAssetDTO: Decodable {
    let name: String
    let size: Int64
    let browserDownloadURL: String

    enum CodingKeys: String, CodingKey {
        case name
        case size
        case browserDownloadURL = "browser_download_url"
    }
}

// MARK: - Native Fast Downloader

private final class ReleaseDownloader: NSObject, URLSessionDownloadDelegate {
    private var session: URLSession?
    private var task: URLSessionDownloadTask?
    private var destinationURL: URL?
    private var onProgress: ((Int64, Int64) -> Void)?
    private var onCompletion: ((Result<URL, Error>) -> Void)?
    private var didComplete = false
    private let lock = NSLock()

    func download(
        from url: URL,
        to destinationURL: URL,
        userAgent: String,
        onProgress: @escaping (Int64, Int64) -> Void,
        onCompletion: @escaping (Result<URL, Error>) -> Void
    ) {
        self.destinationURL = destinationURL
        self.onProgress = onProgress
        self.onCompletion = onCompletion

        let config = URLSessionConfiguration.default
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 300
        config.httpAdditionalHeaders = ["User-Agent": userAgent]

        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        self.session = session

        let task = session.downloadTask(with: url)
        self.task = task
        task.resume()
    }

    func cancel() {
        task?.cancel()
        session?.invalidateAndCancel()
        finish(.failure(CancellationError()))
    }

    private func finish(_ result: Result<URL, Error>) {
        lock.lock()
        guard !didComplete else {
            lock.unlock()
            return
        }
        didComplete = true
        let completion = onCompletion
        onCompletion = nil
        onProgress = nil
        lock.unlock()

        session?.finishTasksAndInvalidate()
        session = nil
        task = nil
        completion?(result)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        lock.lock()
        let cb = onProgress
        lock.unlock()
        cb?(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        if let http = downloadTask.response as? HTTPURLResponse,
           !(200...299).contains(http.statusCode) {
            let err = NSError(
                domain: "LegiLocalUpdate",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "Le serveur a répondu avec le code HTTP \(http.statusCode)."]
            )
            finish(.failure(err))
            return
        }

        guard let destinationURL = destinationURL else {
            finish(.failure(NSError(
                domain: "LegiLocalUpdate",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Destination de téléchargement introuvable."]
            )))
            return
        }

        do {
            let fm = FileManager.default
            if fm.fileExists(atPath: destinationURL.path) {
                try fm.removeItem(at: destinationURL)
            }
            try fm.moveItem(at: location, to: destinationURL)
            finish(.success(destinationURL))
        } catch {
            finish(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error {
            finish(.failure(error))
        }
    }
}

// MARK: - Update Manager

@MainActor
final class UpdateManager: ObservableObject {
    static let defaultGitHubRepo = "TimCorner/LegiLocal"
    private static let skippedVersionKey = "legilocal.skippedUpdateVersion"

    @Published var phase: UpdatePhase = .idle
    @Published var availableRelease: AppReleaseInfo? = nil
    @Published var isUpdateSheetOpen: Bool = false
    @Published var lastCheckedDate: Date? = nil
    @Published var statusMessage: String? = nil

    private var downloader: ReleaseDownloader?
    private var isCheckingOrInstalling: Bool {
        switch phase {
        case .checking, .downloading, .extracting, .installing:
            return true
        case .idle, .upToDate, .available, .failed:
            return false
        }
    }

    var githubRepo: String {
        if let value = Bundle.main.infoDictionary?["LegiLocalGitHubRepo"] as? String {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return Self.defaultGitHubRepo
    }

    var currentVersion: String {
        if let value = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return "2.1"
    }

    private var skippedVersion: String? {
        get { UserDefaults.standard.string(forKey: Self.skippedVersionKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.skippedVersionKey) }
    }

    // MARK: - Version & Date Helpers

    static func normalizedVersionString(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") {
            s.removeFirst()
        }
        if let dashIndex = s.firstIndex(of: "-") {
            s = String(s[..<dashIndex])
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func isVersion(_ remote: String, newerThan local: String) -> Bool {
        let rParts = normalizedVersionString(remote).split(separator: ".").map { Int($0) ?? 0 }
        let lParts = normalizedVersionString(local).split(separator: ".").map { Int($0) ?? 0 }
        let maxCount = max(rParts.count, lParts.count)
        guard maxCount > 0 else { return false }

        for i in 0..<maxCount {
            let r = i < rParts.count ? rParts[i] : 0
            let l = i < lParts.count ? lParts[i] : 0
            if r != l { return r > l }
        }
        return false
    }

    static func formatGitHubDateFr(_ iso: String) -> String {
        guard !iso.isEmpty else { return "date inconnue" }
        let withFrac = ISO8601DateFormatter()
        withFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]

        guard let date = withFrac.date(from: iso) ?? standard.date(from: iso) else {
            return String(iso.prefix(10))
        }
        let dayIso = LegiFormatters.isoString(from: date)
        return LegiFormatters.formatDateFr(dayIso)
    }

    // MARK: - Check for Updates

    func checkForUpdates(manual: Bool) {
        if isCheckingOrInstalling {
            if manual, availableRelease != nil {
                isUpdateSheetOpen = true
            }
            return
        }

        let endpointString = "https://api.github.com/repos/\(githubRepo)/releases/latest"
        guard let url = URL(string: endpointString) else {
            if manual {
                let msg = "Adresse du dépôt GitHub invalide."
                phase = .failed(message: msg)
                statusMessage = msg
            }
            return
        }

        phase = .checking
        if manual {
            statusMessage = "Recherche de mises à jour…"
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = manual ? 15 : 8
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("LegiLocal-macOS/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        Task { [weak self] in
            guard let self = self else { return }
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    throw URLError(.badServerResponse)
                }

                if http.statusCode == 404 {
                    self.lastCheckedDate = Date()
                    self.availableRelease = nil
                    self.phase = .upToDate(checkedVersion: self.currentVersion)
                    if manual {
                        self.statusMessage = "LégiLocal \(self.currentVersion) est déjà à jour."
                    }
                    return
                }

                guard (200...299).contains(http.statusCode) else {
                    throw NSError(
                        domain: "LegiLocalUpdate",
                        code: http.statusCode,
                        userInfo: [NSLocalizedDescriptionKey: "Réponse GitHub inattendue (HTTP \(http.statusCode))."]
                    )
                }

                let dto = try JSONDecoder().decode(GitHubReleaseDTO.self, from: data)
                if dto.draft || dto.prerelease {
                    self.lastCheckedDate = Date()
                    self.availableRelease = nil
                    self.phase = .upToDate(checkedVersion: self.currentVersion)
                    if manual {
                        self.statusMessage = "LégiLocal \(self.currentVersion) est déjà à jour."
                    }
                    return
                }

                let version = Self.normalizedVersionString(dto.tagName)
                let publishedISO = dto.publishedAt ?? ""
                let htmlURL = URL(string: dto.htmlURL) ?? URL(string: "https://github.com/\(self.githubRepo)/releases")!

                let zipAssets = dto.assets.filter { $0.name.lowercased().hasSuffix(".zip") }
                let chosenAsset = zipAssets.first(where: { $0.name.localizedCaseInsensitiveContains("LegiLocal") }) ?? zipAssets.first

                let release = AppReleaseInfo(
                    tagName: dto.tagName,
                    version: version,
                    title: (dto.name?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "LégiLocal \(version)",
                    publishedAtISO: publishedISO,
                    publishedDateFr: Self.formatGitHubDateFr(publishedISO),
                    summaryMarkdown: (dto.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                    htmlURL: htmlURL,
                    zipAssetURL: chosenAsset.flatMap { URL(string: $0.browserDownloadURL) },
                    zipAssetSize: chosenAsset?.size ?? 0
                )

                self.lastCheckedDate = Date()

                if Self.isVersion(release.version, newerThan: self.currentVersion) {
                    self.availableRelease = release
                    self.phase = .available(release)
                    self.statusMessage = "Nouvelle version \(release.version) disponible."
                    if manual || self.skippedVersion != release.version {
                        self.isUpdateSheetOpen = true
                    }
                } else {
                    self.availableRelease = nil
                    self.phase = .upToDate(checkedVersion: self.currentVersion)
                    if manual {
                        self.statusMessage = "LégiLocal \(self.currentVersion) est déjà à jour."
                    }
                }
            } catch {
                if manual {
                    let msg = "Impossible de vérifier les mises à jour (hors ligne ou GitHub inaccessible)."
                    self.phase = .failed(message: msg)
                    self.statusMessage = msg
                } else {
                    // Mode hors ligne : échec silencieux garanti.
                    self.phase = self.availableRelease.map { .available($0) } ?? .idle
                }
            }
        }
    }

    // MARK: - User Actions

    func remindLater() {
        isUpdateSheetOpen = false
    }

    func skipCurrentAvailableVersion() {
        if let version = availableRelease?.version {
            skippedVersion = version
        }
        isUpdateSheetOpen = false
    }

    func openUpdatePopupIfAvailable() {
        guard availableRelease != nil else { return }
        isUpdateSheetOpen = true
    }

    func cancelDownload() {
        downloader?.cancel()
        downloader = nil
        if let rel = availableRelease {
            phase = .available(rel)
        } else {
            phase = .idle
        }
    }

    // MARK: - Download & Install

    func installAvailableUpdate() {
        guard let release = availableRelease else { return }
        guard let assetURL = release.zipAssetURL else {
            NSWorkspace.shared.open(release.htmlURL)
            phase = .failed(message: "Cette mise à jour ne contient pas de fichier installable automatiquement. La page GitHub a été ouverte.")
            return
        }

        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("LegiLocalUpdate-\(UUID().uuidString)", isDirectory: true)
        let zipURL = tempDir.appendingPathComponent("LegiLocal.app.zip")
        let extractDir = tempDir.appendingPathComponent("extracted", isDirectory: true)

        do {
            try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)
        } catch {
            phase = .failed(message: "Impossible de créer le dossier temporaire : \(error.localizedDescription)")
            return
        }

        phase = .downloading(progress: 0, downloadedBytes: 0, totalBytes: release.zipAssetSize)

        let dl = ReleaseDownloader()
        self.downloader = dl

        let userAgent = "LegiLocal-macOS/\(currentVersion)"
        dl.download(
            from: assetURL,
            to: zipURL,
            userAgent: userAgent,
            onProgress: { [weak self] downloaded, expected in
                Task { @MainActor [weak self] in
                    guard let self = self, case .downloading = self.phase else { return }
                    let total = expected > 0 ? expected : max(release.zipAssetSize, downloaded)
                    let progress = total > 0 ? min(1.0, Double(downloaded) / Double(total)) : 0
                    self.phase = .downloading(progress: progress, downloadedBytes: downloaded, totalBytes: total)
                }
            },
            onCompletion: { [weak self] result in
                Task { @MainActor [weak self] in
                    guard let self = self else { return }
                    self.downloader = nil

                    switch result {
                    case .failure(let error):
                        try? fm.removeItem(at: tempDir)
                        if error is CancellationError || (error as NSError).code == NSURLErrorCancelled {
                            self.phase = .available(release)
                        } else {
                            self.phase = .failed(message: "Téléchargement impossible : \(error.localizedDescription)")
                        }
                    case .success(let downloadedZip):
                        await self.extractAndApply(zipURL: downloadedZip, extractDir: extractDir, tempDir: tempDir)
                    }
                }
            }
        )
    }

    private func extractAndApply(zipURL: URL, extractDir: URL, tempDir: URL) async {
        phase = .extracting

        let extractionResult: Result<URL, Error> = await Task.detached(priority: .userInitiated) {
            let ditto = Process()
            ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            ditto.arguments = ["-xk", zipURL.path, extractDir.path]
            ditto.standardOutput = FileHandle.nullDevice
            ditto.standardError = FileHandle.nullDevice

            do {
                try ditto.run()
                ditto.waitUntilExit()
                guard ditto.terminationStatus == 0 else {
                    return .failure(NSError(
                        domain: "LegiLocalUpdate",
                        code: Int(ditto.terminationStatus),
                        userInfo: [NSLocalizedDescriptionKey: "Impossible de décompresser l'archive de mise à jour."]
                    ))
                }
            } catch {
                return .failure(error)
            }

            let fm = FileManager.default
            guard let newAppURL = Self.locateAppBundle(in: extractDir) else {
                return .failure(NSError(
                    domain: "LegiLocalUpdate",
                    code: -2,
                    userInfo: [NSLocalizedDescriptionKey: "L'application LegiLocal.app est introuvable dans l'archive."]
                ))
            }

            let execURL = newAppURL.appendingPathComponent("Contents/MacOS/LegiLocal")
            guard fm.isExecutableFile(atPath: execURL.path) else {
                return .failure(NSError(
                    domain: "LegiLocalUpdate",
                    code: -3,
                    userInfo: [NSLocalizedDescriptionKey: "Le fichier exécutable de la nouvelle version est invalide ou incomplet."]
                ))
            }

            // Retire d'éventuels attributs de quarantaine (best-effort).
            let xattr = Process()
            xattr.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
            xattr.arguments = ["-cr", newAppURL.path]
            xattr.standardOutput = FileHandle.nullDevice
            xattr.standardError = FileHandle.nullDevice
            try? xattr.run()
            xattr.waitUntilExit()

            return .success(newAppURL)
        }.value

        let newAppURL: URL
        switch extractionResult {
        case .success(let url):
            newAppURL = url
        case .failure(let error):
            try? FileManager.default.removeItem(at: tempDir)
            phase = .failed(message: error.localizedDescription)
            return
        }

        let targetAppURL: URL
        if Bundle.main.bundleURL.pathExtension == "app" {
            targetAppURL = Bundle.main.bundleURL
        } else {
            targetAppURL = URL(fileURLWithPath: "/Applications/LegiLocal.app")
        }

        let parentDir = targetAppURL.deletingLastPathComponent()
        let fm = FileManager.default
        guard fm.isWritableFile(atPath: parentDir.path) else {
            phase = .failed(message: "Droits d'écriture insuffisants dans « \(parentDir.path) ». Le Finder a ouvert la nouvelle version : glissez-la manuellement dans Applications.")
            NSWorkspace.shared.activateFileViewerSelecting([newAppURL])
            return
        }

        phase = .installing

        let scriptURL = tempDir.appendingPathComponent("apply_update.sh")
        let scriptContent = """
        #!/bin/bash
        set -u
        APP_PID="$1"
        NEW_APP="$2"
        TARGET_APP="$3"
        TEMP_DIR="$4"
        BACKUP_APP="$TEMP_DIR/LegiLocal_backup.app"
        TARGET_EXEC="$TARGET_APP/Contents/MacOS/LegiLocal"

        # 1. Attend la fermeture propre de l'ancienne instance (max 8s)
        for _ in $(seq 1 32); do
            if ! kill -0 "$APP_PID" 2>/dev/null; then
                break
            fi
            sleep 0.25
        done

        # 2. Si le PID est encore vivant, termine-le proprement puis force si nécessaire
        if kill -0 "$APP_PID" 2>/dev/null; then
            kill -TERM "$APP_PID" 2>/dev/null || true
            for _ in $(seq 1 8); do
                if ! kill -0 "$APP_PID" 2>/dev/null; then
                    break
                fi
                sleep 0.25
            done
        fi
        if kill -0 "$APP_PID" 2>/dev/null; then
            kill -KILL "$APP_PID" 2>/dev/null || true
            sleep 0.25
        fi

        # 3. Ferme toute autre instance encore ouverte du même exécutable (sans se tuer soi-même)
        for OTHER_PID in $(pgrep -f "$TARGET_EXEC" 2>/dev/null || true); do
            if [ "$OTHER_PID" != "$$" ]; then
                kill -TERM "$OTHER_PID" 2>/dev/null || true
            fi
        done
        sleep 0.3
        for OTHER_PID in $(pgrep -f "$TARGET_EXEC" 2>/dev/null || true); do
            if [ "$OTHER_PID" != "$$" ]; then
                kill -KILL "$OTHER_PID" 2>/dev/null || true
            fi
        done

        # 4. Sauvegarde temporaire et remplacement du bundle
        if [ -e "$TARGET_APP" ]; then
            mv "$TARGET_APP" "$BACKUP_APP" || exit 1
        fi

        if mv "$NEW_APP" "$TARGET_APP"; then
            /usr/bin/xattr -cr "$TARGET_APP" 2>/dev/null || true
            /usr/bin/open "$TARGET_APP"
            rm -rf "$TEMP_DIR"
        else
            if [ -e "$BACKUP_APP" ]; then
                mv "$BACKUP_APP" "$TARGET_APP" || true
            fi
            /usr/bin/open "$TARGET_APP"
            rm -rf "$TEMP_DIR"
            exit 1
        fi
        """

        do {
            try scriptContent.write(to: scriptURL, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
        } catch {
            try? fm.removeItem(at: tempDir)
            phase = .failed(message: "Impossible de préparer l'installation : \(error.localizedDescription)")
            return
        }

        let launcher = Process()
        launcher.executableURL = URL(fileURLWithPath: "/bin/bash")
        launcher.arguments = [
            scriptURL.path,
            String(ProcessInfo.processInfo.processIdentifier),
            newAppURL.path,
            targetAppURL.path,
            tempDir.path
        ]
        launcher.standardInput = FileHandle.nullDevice
        launcher.standardOutput = FileHandle.nullDevice
        launcher.standardError = FileHandle.nullDevice

        do {
            try launcher.run()
        } catch {
            try? fm.removeItem(at: tempDir)
            phase = .failed(message: "Impossible de lancer l'installation automatique : \(error.localizedDescription)")
            return
        }

        // Ferme d'abord la sheet modale pour que AppKit accepte la fermeture immédiate de l'app.
        isUpdateSheetOpen = false
        for window in NSApp.windows {
            for sheet in window.sheets {
                window.endSheet(sheet)
            }
        }

        try? await Task.sleep(nanoseconds: 150_000_000)
        NSApp.terminate(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            exit(0)
        }
    }

    nonisolated private static func locateAppBundle(in directory: URL) -> URL? {
        let fm = FileManager.default
        let direct = directory.appendingPathComponent("LegiLocal.app")
        if fm.fileExists(atPath: direct.path) {
            return direct
        }
        guard let enumerator = fm.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        for case let itemURL as URL in enumerator {
            if itemURL.pathExtension == "app" && itemURL.lastPathComponent.localizedCaseInsensitiveContains("LegiLocal") {
                return itemURL
            }
        }
        return nil
    }
}
