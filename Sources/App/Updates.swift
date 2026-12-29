import AppKit

/// Asks GitHub once a day for a newer release and says so in the menu. Nothing is downloaded:
/// Homebrew copies are told the command, others get the release page.
@MainActor final class Updates: ObservableObject {
    static let shared = Updates()
    enum State: Equatable { case idle, checking, current, failed(String) }
    @Published private(set) var state = State.idle
    @Published private(set) var latest = Prefs.d.string(forKey: "updateLatest") ?? ""

    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    static let brew = "brew update && brew upgrade --cask undernotch"
    private static let page = "https://github.com/slastrina/undernotch/releases"
    private struct Answer: Decodable { var tag_name: String, html_url: String, body: String? }
    private struct Problem: LocalizedError { var errorDescription: String? }

    /// The newer version, if there is one.
    var available: String? { Release.isNewer(latest, than: Self.version) ? latest : nil }
    /// The cask leaves its record there.
    static var fromHomebrew: Bool { ["/opt/homebrew", "/usr/local"].contains { FileManager.default.fileExists(atPath: "\($0)/Caskroom/undernotch") } }

    func start() {
        Task {
            try? await Task.sleep(for: .seconds(30))
            var atLaunch = true
            while true {
                let last = Date(timeIntervalSince1970: Prefs.d.double(forKey: "updateChecked"))
                // An automatic check fails quietly; the next hour tries again.
                if Prefs.d.bool(forKey: "updateCheck"), Release.isDue(last: last, now: Date(), atLaunch: atLaunch) { _ = try? await ask() }
                atLaunch = false
                try? await Task.sleep(for: .seconds(3600))
            }
        }
    }

    private func ask() async throws -> Answer {
        // For trying the message out: UNDERNOTCH_FAKE_LATEST=9.9.9
        if let fake = ProcessInfo.processInfo.environment["UNDERNOTCH_FAKE_LATEST"] {
            latest = fake
            return Answer(tag_name: fake, html_url: Self.page, body: "- One thing that is new.\n- Another one.")
        }
        var r = URLRequest(url: URL(string: "https://api.github.com/repos/slastrina/undernotch/releases/latest")!, timeoutInterval: 10)
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        r.setValue("Undernotch/\(Self.version)", forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: r)
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: break
        case 403, 429: throw Problem(errorDescription: "GitHub is limiting requests. Try again later.")
        case let code: throw Problem(errorDescription: "GitHub answered with error \(code).")
        }
        guard let a = try? JSONDecoder().decode(Answer.self, from: data), let v = Release.parse(a.tag_name) else { throw Problem(errorDescription: "GitHub's answer was not understood.") }
        latest = v.map(String.init).joined(separator: ".")
        Prefs.d.set(latest, forKey: "updateLatest")
        Prefs.d.set(Date().timeIntervalSince1970, forKey: "updateChecked")
        return a
    }

    /// Asks now, whatever the setting, and shows what it found.
    func check() {
        guard state != .checking else { return }
        state = .checking
        Task {
            do {
                let a = try await ask()
                state = available == nil ? .current : .idle
                if let v = available { offer(v, a) } else { say("You have the latest version", "Undernotch \(Self.version) is up to date.") }
            } catch {
                state = .failed(error.localizedDescription)
                say("Couldn't check for updates", error.localizedDescription)
            }
        }
    }

    private func say(_ title: String, _ text: String) {
        let a = NSAlert(); a.messageText = title; a.informativeText = text
        NSApp.activate(ignoringOtherApps: true); a.runModal()
    }

    private func offer(_ version: String, _ answer: Answer) {
        let brew = Self.fromHomebrew, a = NSAlert()
        a.messageText = "Undernotch \(version) is available"
        let notes = String((answer.body ?? "").replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "**", with: "").prefix(900)).trimmingCharacters(in: .whitespacesAndNewlines)
        a.informativeText = ["You have \(Self.version).", notes, brew ? "You installed it with Homebrew. To update, run this in Terminal:\n\(Self.brew)" : ""].filter { !$0.isEmpty }.joined(separator: "\n\n")
        a.addButton(withTitle: brew ? "Copy Command" : "Download…")
        a.addButton(withTitle: "Later")
        if brew { a.addButton(withTitle: "Release Page…") }
        NSApp.activate(ignoringOtherApps: true)
        let pick = a.runModal()
        if brew, pick == .alertFirstButtonReturn { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(Self.brew, forType: .string) }
        if pick == (brew ? .alertThirdButtonReturn : .alertFirstButtonReturn) {
            // Only ever our own release page, whatever the answer says.
            NSWorkspace.shared.open(URL(string: answer.html_url.hasPrefix(Self.page + "/") ? answer.html_url : Self.page + "/latest") ?? URL(string: Self.page)!)
        }
    }
}
