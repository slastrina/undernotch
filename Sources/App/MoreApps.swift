import AppKit
import SwiftUI

/// The other iokig apps, on the last page of the welcome window.
@MainActor final class MoreApps: ObservableObject {
    static let shared = MoreApps()
    /// The list as it was when this version was made, until the present one is here.
    @Published private(set) var apps = Bundle.main.url(forResource: "iokig", withExtension: "json").flatMap { try? Data(contentsOf: $0) }.flatMap(AppList.others) ?? []
    private var asked = false

    func load() async {
        guard !asked else { return }
        asked = true
        var r = URLRequest(url: URL(string: "https://raw.githubusercontent.com/slastrina/pakyard/main/catalog/lists/iokig.json")!, timeoutInterval: 10)
        r.setValue("Undernotch/\(Updates.version)", forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(for: r), (response as? HTTPURLResponse)?.statusCode == 200, let now = AppList.others(data) else { asked = false; return }
        if now != apps { apps = now }
    }
}

struct MoreAppsView: View {
    @ObservedObject var more = MoreApps.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Discover more from iokig").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Link("All apps", destination: URL(string: "https://iokig.com")!).font(.callout)
            }
            if let p = more.apps.first(where: { $0.id == "pakyard" }), let link = p.link {
                Link(destination: link) {
                    HStack(spacing: 12) {
                        AppPicture(app: p, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.name).fontWeight(.semibold)
                            Text("Keeps every app on your Mac up to date, Undernotch too.").font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        Text("Get").fontWeight(.medium).padding(.horizontal, 14).padding(.vertical, 5).background(Capsule().fill(Look.accent.opacity(0.18)))
                    }
                    .padding(10).contentShape(Rectangle())
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
                }
                .buttonStyle(.plain)
            }
            HStack(alignment: .top, spacing: 6) {
                ForEach(more.apps.filter { $0.id != "pakyard" }.prefix(5)) { a in
                    Link(destination: a.link!) {
                        VStack(spacing: 5) { AppPicture(app: a, size: 36); Text(a.name).font(.caption).lineLimit(2).multilineTextAlignment(.center) }
                            .frame(maxWidth: .infinity).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help(a.description).accessibilityHint(a.description)
                }
            }
        }
        .task { await more.load() }
    }
}

/// An app that is newer than this version has no picture here, so it gets its first letter.
private struct AppPicture: View {
    let app: AppList.App
    let size: CGFloat
    var body: some View {
        if let i = NSImage(named: "app-\(app.id)") { Image(nsImage: i).resizable().interpolation(.high).scaledToFit().frame(width: size, height: size).shadow(color: .black.opacity(0.35), radius: 1) } else {
            Text(app.name.prefix(1)).font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(.white).frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: size * 0.23).fill(Look.accent))
        }
    }
}
