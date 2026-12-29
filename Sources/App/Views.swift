import AppKit
import SwiftUI

enum Look {
    static let accent = Color(red: 0.96, green: 0.45, blue: 0.29)
    static let panel = Color(red: 0.11, green: 0.10, blue: 0.11)
}

struct ItemIcon: View {
    @ObservedObject var model = Model.shared
    let item: MenuItem
    var maxWidth: CGFloat = 200
    var body: some View {
        if let icon = model.icons[item.id] {
            Image(nsImage: icon).resizable().interpolation(.high).scaledToFit()
                .frame(width: min(icon.size.width, maxWidth), height: min(icon.size.height, 33))
        } else if let pid = item.appPID, let app = NSRunningApplication(processIdentifier: pid)?.icon {
            Image(nsImage: app).resizable().frame(width: 18, height: 18)
        } else {
            Image(systemName: "app.dashed").font(.system(size: 15)).frame(height: 33)
        }
    }
}

/// How the open view looks at this moment: how far it has opened, and the item the arrow keys are on.
@MainActor final class Stage: ObservableObject {
    @Published var shown = false
    @Published var pick: Int?
    /// Where along its top edge the view grows from.
    var from = UnitPoint.top
}

/// The part of the notch panel that shows while it grows out of the notch.
struct Growing: Shape {
    var progress: CGFloat
    let start: CGSize
    var animatableData: CGFloat { get { progress } set { progress = newValue } }
    func path(in r: CGRect) -> Path {
        let w = start.width + (r.width - start.width) * progress, h = start.height + (r.height - start.height) * progress
        let round = min(10 + 14 * progress, h / 2)
        return UnevenRoundedRectangle(bottomLeadingRadius: round, bottomTrailingRadius: round).path(in: CGRect(x: r.midX - w / 2, y: r.minY, width: w, height: h))
    }
}

/// How the other views come and go.
struct Arriving: ViewModifier {
    @ObservedObject var stage: Stage
    var small = 0.9
    func body(content: Content) -> some View {
        content.scaleEffect(stage.shown ? 1 : small, anchor: stage.from).opacity(stage.shown ? 1 : 0)
    }
}

/// A clickable item: click opens its menu, right-click passes a right-click on. A hidden one can be dragged out.
struct ItemButton<Label: View>: View {
    @ObservedObject var model = Model.shared
    let item: MenuItem
    var picked = false
    var leaves = false
    @ViewBuilder var label: () -> Label
    @State private var over = false
    var body: some View {
        Button { model.press(item) } label: {
            label().contentShape(Rectangle())
                .background(RoundedRectangle(cornerRadius: 7).fill(.white.opacity(over || picked ? 0.18 : 0)))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Look.accent, lineWidth: picked ? 2 : 0))
        }
        .buttonStyle(.plain)
        .highPriorityGesture(DragGesture(minimumDistance: 6).onChanged { _ in Carry.shared.move(item) }.onEnded { _ in Carry.shared.drop() }, isEnabled: leaves)
        .onHover { over = $0 }
        .overlay(RightClick { model.press(item, right: true) })
        .help(model.name(item))
        .accessibilityLabel(model.name(item))
        .accessibilityActions { if leaves { Button("Show in the menu bar") { Panels.shared.closeAll(); Task { await Tidy.shared.show(item) } } } }
    }
}

struct RightClick: NSViewRepresentable {
    let act: () -> Void
    final class V: NSView {
        var act: () -> Void = {}
        override func rightMouseUp(with e: NSEvent) { act() }
        override func rightMouseDown(with e: NSEvent) {}
        override func hitTest(_ p: NSPoint) -> NSView? {
            switch NSApp.currentEvent?.type { case .rightMouseDown, .rightMouseUp: super.hitTest(p); default: nil }
        }
    }
    func makeNSView(context: Context) -> V { V() }
    func updateNSView(_ v: V, context: Context) { v.act = act }
}

struct NothingHidden: View {
    @ObservedObject var model = Model.shared
    var body: some View {
        Text(model.area == nil ? "No display with a notch" : "Everything fits in the menu bar")
            .font(.system(size: 13)).foregroundStyle(.white.opacity(0.8)).padding(.horizontal, 12).fixedSize()
    }
}

struct ShelfView: View {
    @ObservedObject var model = Model.shared
    @ObservedObject var stage: Stage
    static var rows: [[MenuItem]] { Layout.rows(Model.shared.hidden, width: 640) { max(34, Model.shared.icons[$0.id]?.size.width ?? 0) + 10 } }
    var body: some View {
        let rows = Self.rows, picked = stage.pick.flatMap { model.hidden.indices.contains($0) ? model.hidden[$0].id : nil }
        VStack(alignment: .trailing, spacing: 2) {
            if model.hidden.isEmpty { NothingHidden() }
            ForEach(rows, id: \.first?.id) { row in
                HStack(spacing: 0) {
                    ForEach(row) { i in
                        ItemButton(item: i, picked: i.id == picked, leaves: true) { ItemIcon(item: i).frame(minWidth: 34).padding(.horizontal, 5).frame(height: 32) }
                    }
                }
            }
        }
        .padding(4)
        .frame(minHeight: 40)
        .background(RoundedRectangle(cornerRadius: 12).fill(Look.panel))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.16)))
        .modifier(Arriving(stage: stage))
        .environment(\.colorScheme, .dark)
    }
}

struct NotchView: View {
    @ObservedObject var model = Model.shared
    @ObservedObject var stage: Stage
    let notch: CGSize
    static let cell: CGFloat = 108
    /// Wider once three columns would hang far down the screen.
    static var columns: Int { let n = Model.shared.hidden.count; return n > 18 ? 6 : n > 12 ? 4 : 3 }
    var body: some View {
        let columns = Self.columns
        VStack(spacing: 0) {
            Color.clear.frame(height: notch.height + 8)
            if model.hidden.isEmpty { NothingHidden().padding(.bottom, 10).frame(height: 40) }
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(Self.cell), spacing: 8), count: columns), spacing: 8) {
                ForEach(Array(model.hidden.enumerated()), id: \.element.id) { n, i in
                    ItemButton(item: i, picked: n == stage.pick, leaves: true) {
                        VStack(spacing: 2) {
                            ItemIcon(item: i, maxWidth: 88)
                            Text(model.name(i)).font(.system(size: 12, weight: .medium)).lineLimit(1).truncationMode(.tail).padding(.horizontal, 6)
                        }
                        .foregroundStyle(.white)
                        .frame(width: Self.cell, height: 68)
                        .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.09)))
                    }
                }
            }
        }
        .padding(.horizontal, 14).padding(.bottom, 14)
        .frame(width: (Self.cell + 8) * CGFloat(columns) + 20)
        .opacity(stage.shown ? 1 : 0)
        .background(.black)
        .clipShape(Growing(progress: stage.shown ? 1 : 0, start: notch))
        .environment(\.colorScheme, .dark)
    }
}

struct StripView: View {
    @ObservedObject var model = Model.shared
    @ObservedObject var scroll = StripScroll.shared
    @ObservedObject var stage: Stage
    let size: CGSize
    var body: some View {
        let items = Layout.stripItems(model.items)
        HStack(spacing: 0) {
            arrow("chevron.left", "Scroll left", -120)
            GeometryReader { g in
                HStack(spacing: 0) {
                    ForEach(items) { i in
                        ItemButton(item: i) { ItemIcon(item: i).frame(minWidth: 26).padding(.horizontal, 6).frame(height: size.height) }
                    }
                }
                .fixedSize()
                .background(GeometryReader { c in Color.clear
                    .onAppear { scroll.fit(content: c.size.width, view: g.size.width) }
                    .onChange(of: c.size.width) { _, w in scroll.fit(content: w, view: g.size.width) } })
                .offset(x: -scroll.x)
                .frame(width: g.size.width, alignment: .leading)
            }
            .clipped()
            arrow("chevron.right", "Scroll right", 120)
        }
        .frame(width: size.width, height: size.height)
        .background(UnevenRoundedRectangle(bottomTrailingRadius: 10).fill(.black))
        .modifier(Arriving(stage: stage, small: 1))
        .environment(\.colorScheme, .dark)
    }
    func arrow(_ symbol: String, _ label: String, _ by: CGFloat) -> some View {
        let live = by < 0 ? scroll.x > 0.5 : scroll.x < scroll.limit - 0.5
        return Button { withAnimation(.easeOut(duration: 0.18)) { scroll.move(by) } } label: {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(live ? Look.accent : .white.opacity(0.35))
                .frame(width: 26, height: size.height).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!live).accessibilityLabel(label)
    }
}

@MainActor final class StripScroll: ObservableObject {
    static let shared = StripScroll()
    @Published var x: CGFloat = 0
    @Published private(set) var limit: CGFloat = 0
    func fit(content: CGFloat, view: CGFloat) {
        let first = limit == 0
        limit = max(0, content - view)
        x = first ? limit : min(x, limit)   // start where the real menu bar is
    }
    func move(_ by: CGFloat) { x = min(max(0, x + by), limit) }
    func reset() { limit = 0; x = 0 }
}

struct FinderView: View {
    @ObservedObject var model = Model.shared
    @ObservedObject var stage: Stage
    @State private var query = ""
    @State private var pick = 0
    @FocusState private var focused: Bool
    var hits: [MenuItem] {
        let off = Set(model.hidden.map(\.id))
        let all = model.hidden + model.items.filter { !off.contains($0.id) && !$0.isSystem }
        return Array(Finder.rank(all, query: query, name: model.name, hidden: { off.contains($0.id) }).prefix(8))
    }
    var body: some View {
        let hits = hits, off = Set(model.hidden.map(\.id))
        VStack(spacing: 2) {
            TextField("Find a menu bar item", text: $query)
                .textFieldStyle(.plain).font(.system(size: 20)).focused($focused)
                .padding(.horizontal, 12).frame(height: 46)
                .onSubmit { if hits.indices.contains(pick) { model.press(hits[pick]) } }
                .onChange(of: query) { pick = 0 }
                .onKeyPress(.downArrow) { pick = min(pick + 1, hits.count - 1); return .handled }
                .onKeyPress(.upArrow) { pick = max(pick - 1, 0); return .handled }
                .onKeyPress(.escape) { Panels.shared.closeAll(); return .handled }
            Divider().padding(.bottom, 4)
            if hits.isEmpty { Text("No matching item").foregroundStyle(.secondary).frame(height: 40) }
            ForEach(Array(hits.enumerated()), id: \.element.id) { n, i in
                Button { model.press(i) } label: {
                    HStack(spacing: 10) {
                        ItemIcon(item: i, maxWidth: 70).frame(width: 74)
                        Text(model.name(i)).font(.system(size: 14, weight: .medium)).lineLimit(1)
                        Spacer()
                        if off.contains(i.id) { Text("Hidden").font(.system(size: 12)).foregroundStyle(.white.opacity(0.75)) }
                    }
                    .padding(.trailing, 12).frame(height: 38).contentShape(Rectangle())
                    .background(RoundedRectangle(cornerRadius: 8).fill(n == pick ? Color(red: 0.62, green: 0.22, blue: 0.13) : .clear))
                }
                .buttonStyle(.plain).onHover { if $0 { pick = n } }
            }
        }
        .foregroundStyle(.white).padding(8).frame(width: 440)
        .background(RoundedRectangle(cornerRadius: 16).fill(Look.panel))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.16)))
        .modifier(Arriving(stage: stage, small: 0.96))
        .environment(\.colorScheme, .dark)
        .onAppear { focused = true }
    }
}
