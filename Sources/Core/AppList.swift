import Foundation

/// iokig's own apps, from the list Pakyard shows (catalog/lists/iokig.json in its repository).
struct AppList: Decodable {
    struct App: Decodable, Identifiable, Equatable {
        let id: String, name: String, description: String
        var homepage: String?, platforms: [String]?
        private var sources: [String: Source]?

        /// Only a web page: the list comes from the internet.
        var link: URL? { homepage.flatMap(URL.init(string:)).flatMap { $0.scheme == "https" && $0.host() != nil ? $0 : nil } }
        /// Installed on a Mac with Homebrew, which leaves out phone games and browser extensions.
        var isForMac: Bool { platforms?.contains("macos") != false && sources?["brew"] != nil && link != nil }
    }
    /// What a source is does not matter here, only that there is one.
    private struct Source: Decodable, Equatable { init(from: Decoder) throws {} }

    let apps: [App]

    /// The others for the Mac, in the list's order. Nil when the data is not such a list.
    static func others(_ data: Data) -> [App]? {
        guard let l = try? JSONDecoder().decode(AppList.self, from: data) else { return nil }
        let a = l.apps.filter { $0.isForMac && $0.id != "undernotch" }
        return a.isEmpty ? nil : a
    }
}
