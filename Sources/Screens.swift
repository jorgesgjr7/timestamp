import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Design tokens (from the Figma file; they adapt to dark mode through opacity of the primary color)

enum DS {
    /// Light = the Figma values. Dark = the standard macOS system colors.
    static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    /// Opaque black in light mode, opaque white in dark mode (used to tint the line art).
    static let base = dynamic(light: .black, dark: .white)

    static let bg = dynamic(light: .white, dark: .windowBackgroundColor)                          // BG White
    static let field = dynamic(light: .white, dark: .textBackgroundColor)                         // Field
    static let ink = Color(nsColor: .labelColor)                                                  // Text/Icons (black 85% / white 85%)
    static let secondaryLabel = Color(nsColor: .secondaryLabelColor)                              // Labels/Secondary
    static let blue = Color(red: 0, green: 0.533, blue: 1)                                        // Accents/Blue #08f
    static let tint = Color(red: 0.051, green: 0.435, blue: 1)                                    // Controls/Tint #0d6fff
    static let card = dynamic(light: NSColor(white: 0, alpha: 0.043), dark: .quaternaryLabelColor)   // #f4f4f4 on white
    static let control = dynamic(light: NSColor(white: 0, alpha: 0.05), dark: .quaternaryLabelColor)   // push / circle button BG
    static let hairline = dynamic(light: NSColor(white: 0, alpha: 0.08), dark: .separatorColor)      // field border
    static let divider = dynamic(light: NSColor(srgbRed: 0.886, green: 0.886, blue: 0.886, alpha: 1), dark: .separatorColor)
    static let panel = dynamic(light: NSColor(srgbRed: 0.051, green: 0.435, blue: 1, alpha: 0.05),
                               dark: NSColor(srgbRed: 0.051, green: 0.435, blue: 1, alpha: 0.14))
}

// MARK: - Assets (SVGs exported from Figma, copied into the app bundle's Resources)

@MainActor
enum Asset {
    private static var cache: [String: NSImage] = [:]

    static func image(_ name: String) -> NSImage? {
        if let c = cache[name] { return c }
        guard let url = Bundle.main.url(forResource: name, withExtension: "svg"),
              let img = NSImage(contentsOf: url) else { return nil }
        cache[name] = img
        return img
    }
}

struct AssetImage: View {
    let name: String
    /// When set, the image is drawn as a mask in this color (for the single-color black line art).
    var tint: Color? = nil
    var body: some View {
        if let img = Asset.image(name) {
            if let tint {
                Image(nsImage: img).renderingMode(.template).resizable().scaledToFit().foregroundStyle(tint)
            } else {
                Image(nsImage: img).resizable().scaledToFit()
            }
        } else {
            Color.clear
        }
    }
}

/// Settings gear: 24 × 24 frame, glyph inset exactly as in the design (22.31 × 22.05).
struct GearIcon: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            AssetImage(name: "gear", tint: DS.base)
                .frame(width: 22.3077, height: 22.0461)
                .offset(x: 0.84, y: 0.98)
        }
        .frame(width: 24, height: 24)
    }
}

/// "to-do-list" illustration: 40 × 40 frame, glyph 32.51 × 34.05.
struct TodoIcon: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            AssetImage(name: "todo-list")
                .frame(width: 32.5109, height: 34.0508)
                .offset(x: 3.82, y: 3.05)
        }
        .frame(width: 40, height: 40)
    }
}

// MARK: - App icons come from the system (annotation: "Get app icon from the system")

@MainActor
enum AppIcons {
    private static var cache: [String: NSImage] = [:]

    static func icon(_ bundleID: String) -> NSImage {
        if let c = cache[bundleID] { return c }
        let img: NSImage
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            img = NSWorkspace.shared.icon(forFile: url.path)
        } else {
            img = NSWorkspace.shared.icon(for: .application)
        }
        cache[bundleID] = img
        return img
    }
}

struct AppIconView: View {
    let bundleID: String
    let size: CGFloat
    var body: some View {
        Image(nsImage: AppIcons.icon(bundleID)).resizable().frame(width: size, height: size)
    }
}

// MARK: - Controls

struct PillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17)).tracking(-0.43)
            .foregroundStyle(Color.white)
            .padding(.horizontal, 20).padding(.vertical, 14)
            .background(DS.blue, in: Capsule(style: .circular))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct SmallPushStyle: ButtonStyle {
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(prominent ? Color.white : DS.ink)
            .padding(.horizontal, 16).frame(height: 24)
            .background(prominent ? DS.tint : DS.control, in: RoundedRectangle(cornerRadius: 6))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct CircleGlyphButton: View {
    let glyph: String
    var enabled = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(glyph).font(.system(size: 13, weight: .bold))
                .frame(width: 24, height: 24)
                .background(DS.control, in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
    }
}

struct DSField: ViewModifier {
    var height: CGFloat
    /// Completed state: the field is tinted once the phase has a name and its apps are chosen.
    var completed = false
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(DS.ink)
            .padding(.leading, 8).padding(.trailing, completed ? 28 : 8)
            .frame(height: height)
            .background(RoundedRectangle(cornerRadius: 6).fill(completed ? DS.tint.opacity(0.10) : DS.field))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(completed ? DS.tint.opacity(0.5) : DS.hairline, lineWidth: 1))
    }
}

struct GlassCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.92))
                    .shadow(color: .black.opacity(0.12), radius: 20, y: 8)
            )
    }
}

/// Pinned bottom area (the pill button). A gradient from clear to the panel background sits behind it, so content
/// scrolling underneath fades out as if it were passing behind the button. 20 pt below the button, 28 pt of fade above.
struct FadeBottomBar<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        content
            .padding(.top, 28).padding(.bottom, 20)
            .frame(maxWidth: .infinity)
            .background(
                LinearGradient(stops: [
                    .init(color: DS.bg.opacity(0), location: 0),
                    .init(color: DS.bg.opacity(0.9), location: 0.4),
                    .init(color: DS.bg, location: 0.65),
                ], startPoint: .top, endPoint: .bottom)
            )
    }
}

struct ScreenTitle: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 24, weight: .bold)).tracking(-0.28).foregroundStyle(DS.ink).lineLimit(1)
    }
}

// MARK: - Gear menu: "Quit and settings should live here"

/// Keeps a closure alive as the target of an NSMenuItem.
final class MenuAction: NSObject {
    private let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
    @objc func fire() { run() }
}

/// A plain button (so the gear keeps its tint in light and dark) that pops up a real macOS menu.
struct GearMenu: View {
    @EnvironmentObject var store: Store
    @Binding var screen: Screen

    var body: some View {
        Button(action: showMenu) { GearIcon() }
            .buttonStyle(.plain)
            .contentShape(Rectangle())
    }

    private func showMenu() {
        let menu = NSMenu()
        let settings = MenuAction { screen = .settings }
        let quit = MenuAction { store.quit() }
        let settingsItem = NSMenuItem(title: "Settings", action: #selector(MenuAction.fire), keyEquivalent: "")
        settingsItem.target = settings
        settingsItem.representedObject = settings   // keeps the action alive while the menu is open
        let quitItem = NSMenuItem(title: "Quit TimeStamp", action: #selector(MenuAction.fire), keyEquivalent: "")
        quitItem.target = quit
        quitItem.representedObject = quit
        menu.addItem(settingsItem)
        menu.addItem(.separator())
        menu.addItem(quitItem)
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
}

// MARK: - 01 Empty list / 02 Project list

struct ListView: View {
    @EnvironmentObject var store: Store
    @Binding var screen: Screen

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                HStack {
                    ScreenTitle(text: store.projects.isEmpty ? "Welcome!" : "Projects")
                    Spacer()
                    GearMenu(screen: $screen)
                }
                .frame(height: 40)

                if store.projects.isEmpty {
                    Spacer(minLength: 0)
                    emptyState
                    Spacer(minLength: 0)
                } else {
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(store.projects) { p in
                                Button { screen = .detail(p.id) } label: { ProjectCard(project: p) }
                                    .buttonStyle(.plain)
                            }
                        }
                        .padding(.top, 24)
                        .padding(.bottom, 90)   // room for the button bar, so the last card can scroll clear of it
                    }
                }
            }
            .padding(.top, 20).padding(.horizontal, 20)
            .padding(.bottom, store.projects.isEmpty ? 70 : 0)   // keeps the empty state centered above the button

            FadeBottomBar {
                Button { screen = .form(nil) } label: {
                    HStack(spacing: 4) {
                        Text("+")
                        Text("New Project")
                    }
                }
                .buttonStyle(PillButtonStyle())
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            AssetImage(name: "stopwatch", tint: DS.base).frame(width: 106.61, height: 143.913)
            VStack(spacing: 4) {
                Text("No Projects yet")
                    .font(.system(size: 22, weight: .semibold)).foregroundStyle(Color(nsColor: .labelColor))
                Text("Create a project, pick the apps to track, then hit play.")
                    .font(.system(size: 14, weight: .medium)).foregroundStyle(DS.secondaryLabel)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .frame(width: 280)   // matches the design's line break after "track,"
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct ProjectCard: View {
    @EnvironmentObject var store: Store
    let project: Project

    private var description: String {
        let n = project.tracks.count
        return "\(n) \(n == 1 ? "phase" : "phases") · \(project.apps.count) \(project.apps.count == 1 ? "app" : "apps")"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                TodoIcon()
                VStack(alignment: .leading, spacing: 0) {
                    Text(project.name).font(.system(size: 15, weight: .semibold)).tracking(-0.23).lineLimit(1)
                    Text(description).font(.system(size: 15)).tracking(-0.23).lineLimit(1)
                }
                .foregroundStyle(DS.ink)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(DS.ink)
                    .frame(width: 24, height: 24)
                statusSlot
            }
            // "App Icons": the apps this project tracks, taken from the system, overlapping by 8.
            HStack(spacing: -8) {
                ForEach(project.apps.prefix(12)) { a in AppIconView(bundleID: a.bundleID, size: 18) }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .background(DS.card, in: RoundedRectangle(cornerRadius: 24))
        .contentShape(RoundedRectangle(cornerRadius: 24))
    }

    /// The 18 × 18 slot at the right edge of the design shows whether this project is recording.
    @ViewBuilder
    private var statusSlot: some View {
        if store.activeProjectID == project.id {
            Image(systemName: store.isRunning ? "record.circle.fill" : "pause.circle.fill")
                .font(.system(size: 16)).foregroundStyle(store.isRunning ? Color.red : Color.orange)
                .frame(width: 18, height: 18)
        } else {
            Color.clear.frame(width: 18, height: 18)
        }
    }
}

// MARK: - 03 New project (also used to edit a project)

/// Segmented control from the design: 24 high, radius 6, tint fill on the selected segment.
struct KindSegment: View {
    @Binding var kind: AppKind

    var body: some View {
        HStack(spacing: 0) {
            segment("Tools", .tool)
            segment("Utilities", .utility)
        }
        .background(DS.control, in: RoundedRectangle(cornerRadius: 6))
    }

    private func segment(_ title: String, _ value: AppKind) -> some View {
        let on = kind == value
        return Button { kind = value } label: {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(on ? Color.white : DS.ink)
                .padding(.horizontal, 10).frame(height: 24)
                .background(on ? DS.tint : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Lets the screenshot harness render the inline chooser already open.
enum PreviewFlags {
    static var chooserOpen = false
    /// Renders the new-project form as it looks after "Done": drawers closed, phases filled in.
    static var afterDone = false
    /// Renders the locked edit form with a phase added during the task.
    static var addPhase = false
}

/// Apps installed on this Mac, scanned once in the background. Used by the inline chooser and the suggestions,
/// so choosing an app never opens a second window (which would close the menu bar panel).
@MainActor
final class InstalledApps: ObservableObject {
    static let shared = InstalledApps()
    @Published private(set) var apps: [TrackedApp] = []
    @Published private(set) var loaded = false
    private var loading = false

    func loadIfNeeded() {
        guard !loaded, !loading else { return }
        loading = true
        DispatchQueue.global(qos: .utility).async {
            let found = InstalledApps.scan()
            DispatchQueue.main.async {
                self.apps = found
                self.loaded = true
                self.loading = false
            }
        }
    }

    nonisolated static func scan() -> [TrackedApp] {
        let fm = FileManager.default
        var dirs = ["/Applications", "/Applications/Utilities", "/System/Applications",
                    "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"]
        // Adobe apps live one level down, in folders such as "/Applications/Adobe Photoshop 2025".
        if let subs = try? fm.contentsOfDirectory(atPath: "/Applications") {
            for n in subs where !n.hasSuffix(".app") { dirs.append("/Applications/" + n) }
        }
        var seen = Set<String>()
        var out: [TrackedApp] = []
        for d in dirs {
            guard let items = try? fm.contentsOfDirectory(atPath: d) else { continue }
            for n in items where n.hasSuffix(".app") {
                let url = URL(fileURLWithPath: d + "/" + n)
                guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier,
                      id != Bundle.main.bundleIdentifier, !seen.contains(id) else { continue }
                seen.insert(id)
                let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                    ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                    ?? url.deletingPathExtension().lastPathComponent
                out.append(TrackedApp(bundleID: id, name: name))
            }
        }
        return out.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

/// Suggested apps: Tools = Figma + the Adobe apps that are installed; Utilities = Slack and Chrome.
enum Suggestions {
    static let figma = TrackedApp(bundleID: "com.figma.Desktop", name: "Figma")
    static let slack = TrackedApp(bundleID: "com.tinyspeck.slackmacgap", name: "Slack")
    static let chrome = TrackedApp(bundleID: "com.google.Chrome", name: "Google Chrome")
    private static let adobeSkip = ["Creative Cloud", "Uninstall", "Installer", "Updater", "Helper",
                                    "Desktop Service", "Sync", "Crash", "Genuine", "Distiller"]

    static func suggested(_ kind: AppKind, installed: [TrackedApp]) -> [TrackedApp] {
        switch kind {
        case .tool:
            var out = installed.filter { $0.bundleID == figma.bundleID }
            let adobe = installed.filter { app in
                app.bundleID.hasPrefix("com.adobe.")
                    && !adobeSkip.contains { app.name.localizedCaseInsensitiveContains($0) }
            }
            out += adobe.prefix(8)
            return out
        case .utility:
            return [slack, chrome].compactMap { s in installed.first { $0.bundleID == s.bundleID } }
        }
    }

    static func shortName(_ name: String) -> String {
        var n = name.hasPrefix("Adobe ") ? String(name.dropFirst(6)) : name
        if let r = n.range(of: #" (19|20)\d\d$"#, options: .regularExpression) { n.removeSubrange(r) }
        return n
    }

    /// Fixed samples for the design screenshots (they must not depend on what is installed here).
    static func preview(_ kind: AppKind) -> [TrackedApp] {
        switch kind {
        case .tool:
            return [figma,
                    TrackedApp(bundleID: "com.adobe.Photoshop", name: "Adobe Photoshop 2025"),
                    TrackedApp(bundleID: "com.adobe.illustrator", name: "Adobe Illustrator 2025"),
                    TrackedApp(bundleID: "com.adobe.InDesign", name: "Adobe InDesign 2025"),
                    TrackedApp(bundleID: "com.adobe.AfterEffects", name: "Adobe After Effects 2025")]
        case .utility:
            return [slack, chrome]
        }
    }
}

/// Wrapping row of chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > maxW { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing
            widest = max(widest, x - spacing)
            rowH = max(rowH, sz.height)
        }
        return CGSize(width: widest, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + sz.width > bounds.maxX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
    }
}

struct SuggestionChip: View {
    let app: TrackedApp
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                AppIconView(bundleID: app.bundleID, size: 16)
                Text(Suggestions.shortName(app.name)).font(.system(size: 12, weight: .medium)).lineLimit(1)
                Image(systemName: "plus").font(.system(size: 9, weight: .bold))
            }
            .foregroundStyle(DS.ink)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(DS.control, in: Capsule(style: .circular))
        }
        .buttonStyle(.plain)
        .help("Add \(app.name)")
    }
}

struct AppPanel: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var installed = InstalledApps.shared
    @Binding var draft: TrackDraft
    @Binding var kind: AppKind
    let onDone: () -> Void
    let onPick: (TrackedApp, AppKind) -> Void
    var onChooserOpen: () -> Void = {}
    @State private var chooserOpen = PreviewFlags.chooserOpen
    @State private var query = ""

    private var shown: [TrackedApp] { draft.apps.filter { draft.kind(of: $0.bundleID) == kind } }

    private var suggestions: [TrackedApp] {
        let pool = store.isPreview ? Suggestions.preview(kind) : Suggestions.suggested(kind, installed: installed.apps)
        return pool.filter { p in !draft.apps.contains { $0.bundleID == p.bundleID } }
    }

    private var chooserApps: [TrackedApp] {
        let source = store.isPreview ? Suggestions.preview(.tool) + Suggestions.preview(.utility) : installed.apps
        let q = query.trimmingCharacters(in: .whitespaces)
        return source.filter { a in
            !draft.apps.contains { $0.bundleID == a.bundleID } && (q.isEmpty || a.name.localizedCaseInsensitiveContains(q))
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Select apps to track").font(.system(size: 15, weight: .semibold)).tracking(-0.23)
                    Text("Tools = work. Utilities = Support").font(.system(size: 10, weight: .medium))
                }
                .foregroundStyle(DS.ink)
                Spacer(minLength: 0)
                Button("Done", action: onDone).buttonStyle(SmallPushStyle(prominent: true))
            }
            // Divider from the design (262 × 0.5, single color): drawn from the exported asset.
            AssetImage(name: "divider", tint: DS.divider).frame(width: 262, height: 0.5)
            HStack(spacing: 10) {
                KindSegment(kind: $kind)
                // Annotation: tooltip explaining the tag system and why one app can fall into both categories.
                Text("?")
                    .font(.system(size: 8, weight: .medium)).foregroundStyle(DS.ink)
                    .frame(width: 16, height: 16).background(DS.control, in: Circle())
                    .help("Tools are the apps you work in. Utilities support the work (browser, email, chat). The tag belongs to each phase, so the same app can be a Tool in one phase and a Utility in another, for example Chrome as your AI tool in one phase and for research in another.")
            }
            .frame(maxWidth: .infinity)

            VStack(spacing: 6) {
                ForEach(shown) { app in
                    HStack(spacing: 13) {
                        AppIconView(bundleID: app.bundleID, size: 32)
                        Text(app.name).font(.system(size: 13, weight: .bold)).tracking(-0.26).lineLimit(1)
                            .foregroundStyle(DS.ink)
                        Spacer(minLength: 0)
                        if !draft.frozen.contains(app.bundleID) {
                            CircleGlyphButton(glyph: "−") {
                                draft.apps.removeAll { $0.bundleID == app.bundleID }
                                draft.kinds.removeValue(forKey: app.bundleID)
                            }
                        } else {
                            Image(systemName: "lock.fill").font(.system(size: 10)).foregroundStyle(DS.secondaryLabel)
                                .frame(width: 24, height: 24)
                                .help("Locked after the first play. You can still add apps.")
                        }
                    }
                    .padding(.leading, 13).padding(.trailing, 9).padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .modifier(GlassCard())
                }

                if !suggestions.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Suggested").font(.system(size: 11, weight: .medium)).foregroundStyle(DS.secondaryLabel)
                        FlowLayout(spacing: 6) {
                            ForEach(suggestions) { app in
                                SuggestionChip(app: app) { onPick(app, kind) }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
                }

                // Opens an inline list inside the drawer. A separate window would close the menu bar panel.
                Button {
                    chooserOpen.toggle()
                    if chooserOpen {
                        installed.loadIfNeeded()
                        DispatchQueue.main.async { onChooserOpen() }
                    }
                } label: {
                    HStack(spacing: 12) {
                        Text(chooserOpen ? "−" : "+").font(.system(size: 17)).tracking(-0.43)
                        Text("Add App").font(.system(size: 13, weight: .bold)).tracking(-0.26)
                    }
                    .foregroundStyle(DS.ink)
                    .padding(.leading, 13).padding(.trailing, 9).padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .modifier(GlassCard())
                }
                .buttonStyle(.plain)

                if chooserOpen { chooser }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(DS.panel, in: RoundedRectangle(cornerRadius: 8))
        .onAppear { installed.loadIfNeeded() }
    }

    private var chooser: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .leading) {
                TextField("", text: $query).modifier(DSField(height: 24))
                if query.isEmpty {
                    Text("Search installed apps").font(.system(size: 13, weight: .medium))
                        .foregroundStyle(DS.ink.opacity(0.25)).padding(.horizontal, 8).allowsHitTesting(false)
                }
            }
            if !store.isPreview && !installed.loaded {
                Text("Loading apps…").font(.caption).foregroundStyle(DS.secondaryLabel).padding(.vertical, 8)
            } else if chooserApps.isEmpty {
                Text("No matching apps").font(.caption).foregroundStyle(DS.secondaryLabel).padding(.vertical, 8)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(chooserApps.prefix(80)) { app in
                            Button {
                                onPick(app, kind)
                                chooserOpen = false
                                query = ""
                            } label: {
                                HStack(spacing: 8) {
                                    AppIconView(bundleID: app.bundleID, size: 22)
                                    Text(app.name).font(.system(size: 13, weight: .medium)).lineLimit(1).foregroundStyle(DS.ink)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 6).padding(.vertical, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 150)
            }
        }
        .padding(8)
        .modifier(GlassCard())
        .id("app-chooser")
    }
}

struct FormView: View {
    @EnvironmentObject var store: Store
    let projectID: UUID?
    @Binding var screen: Screen
    @State private var name = ""
    @State private var drafts: [TrackDraft] = [TrackDraft(), TrackDraft()]
    @State private var openPhase: UUID?
    @State private var panelKind: AppKind = .tool
    @State private var showDelete: Bool
    @State private var locked = false
    @State private var chooserScroll = 0
    @FocusState private var focused: UUID?

    private let openPhaseIndex: Int?

    init(projectID: UUID?, screen: Binding<Screen>, showDelete: Bool = false, openPhaseIndex: Int? = nil) {
        self.projectID = projectID
        _screen = screen
        _showDelete = State(initialValue: showDelete)
        self.openPhaseIndex = openPhaseIndex
    }

    private var isEdit: Bool { projectID != nil }

    var body: some View {
        if showDelete, let pid = projectID, let p = store.project(pid) {
            DeleteConfirmView(project: p, onCancel: { showDelete = false }) {
                store.delete(pid)
                screen = .list
            }
        } else {
            form
        }
    }

    private var form: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    Button { screen = projectID.map { .detail($0) } ?? .list } label: {
                        Image(systemName: "chevron.left").font(.system(size: 10, weight: .semibold)).frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    ScreenTitle(text: isEdit ? "Edit Project" : "New Project")
                    Spacer(minLength: 0)
                }
                .foregroundStyle(DS.ink)
                .frame(height: 40)

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 24) {
                            if locked { lockNotice }
                            field("Project Name", text: $name, height: 32)
                            phasesSection
                            if isEdit {
                                Button("Delete project…", role: .destructive) { showDelete = true }
                                    .buttonStyle(.plain).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.red)
                            }
                        }
                        .padding(.top, 24)
                        .padding(.bottom, 90)   // room for the button bar, so the last row can scroll clear of it
                    }
                    // Opening the inline app list can push it out of view: bring it back, clear of the button bar.
                    .onChange(of: chooserScroll) { _ in
                        withAnimation { proxy.scrollTo("app-chooser", anchor: .center) }
                    }
                }
            }
            .padding(.top, 20).padding(.horizontal, 20)

            FadeBottomBar {
                Button(action: save) {
                    HStack(spacing: 4) {
                        Text(isEdit ? "✓" : "▶")
                        Text(isEdit ? "Save" : "Start Project")
                    }
                }
                .buttonStyle(PillButtonStyle())
                .disabled(!valid)
                .opacity(valid ? 1 : 0.35)
                .help(valid ? "" : "Name the project and choose at least one app in every phase")
            }
        }
        .onAppear(perform: load)
        .onChange(of: focused) { id in
            // Annotation: clicking a phase opens its "select apps" panel.
            if let id { openPhase = id }
        }
    }

    private var lockNotice: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "lock.fill").foregroundStyle(.secondary)
            Text("Existing phases, the apps already added and their tags are locked after the first play so results stay comparable. You can still add apps and new phases: they count only from the moment you add them.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.card, in: RoundedRectangle(cornerRadius: 8))
    }

    private var phasesSection: some View {
        VStack(spacing: 16) {
            HStack {
                Text("Project Phases (Min. 1)").font(.system(size: 13, weight: .medium)).foregroundStyle(DS.ink)
                Spacer()
                if drafts.count < 4 {
                    Button("+ Phase") { addPhase() }.buttonStyle(SmallPushStyle())
                }
            }
            VStack(spacing: 8) {
                ForEach($drafts) { $d in
                    VStack(spacing: 8) {
                        HStack(spacing: 8) {
                            field(placeholder(for: d), text: $d.name, height: 24, focusID: d.id,
                                  disabled: locked && d.existingID != nil, completed: isComplete(d))
                            // The pencil does the same as clicking the phase name: it opens the apps drawer.
                            CircleGlyphButton(glyph: "✏️") {
                                openPhase = d.id
                            }
                            CircleGlyphButton(glyph: "❌", enabled: drafts.count > 1 && d.removable && (!locked || d.existingID == nil)) {
                                if openPhase == d.id { openPhase = nil }
                                drafts.removeAll { $0.id == d.id }
                            }
                        }
                        if openPhase == d.id {
                            AppPanel(draft: $d, kind: $panelKind, onDone: {
                                openPhase = nil
                                focused = nil
                            }, onPick: { app, kind in addApp(app, kind: kind, to: d.id) },
                               onChooserOpen: { chooserScroll += 1 })
                        }
                    }
                }
            }
        }
    }

    /// Text field with the design's placeholder (25% ink), drawn by hand because the system ignores prompt styling.
    @ViewBuilder
    private func field(_ placeholder: String, text: Binding<String>, height: CGFloat,
                       focusID: UUID? = nil, disabled: Bool = false, completed: Bool = false) -> some View {
        ZStack(alignment: .leading) {
            if let focusID {
                TextField("", text: text).modifier(DSField(height: height, completed: completed))
                    .focused($focused, equals: focusID).disabled(disabled)
            } else {
                TextField("", text: text).modifier(DSField(height: height, completed: completed)).disabled(disabled)
            }
            if text.wrappedValue.isEmpty {
                Text(placeholder).font(.system(size: 13, weight: .medium))
                    .foregroundStyle(DS.ink.opacity(0.25))
                    .padding(.horizontal, 8).allowsHitTesting(false)
            }
        }
        .overlay(alignment: .trailing) {
            if completed {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13)).foregroundStyle(DS.tint).padding(.trailing, 8)
                    .allowsHitTesting(false)
            }
        }
    }

    /// A phase is complete once it has a name, at least one app, and its drawer has been closed with Done.
    private func isComplete(_ d: TrackDraft) -> Bool {
        !d.name.trimmingCharacters(in: .whitespaces).isEmpty && !d.apps.isEmpty && openPhase != d.id
    }

    private func placeholder(for d: TrackDraft) -> String {
        "Phase \((drafts.firstIndex { $0.id == d.id } ?? 0) + 1)"
    }

    private var valid: Bool {
        let named = !name.trimmingCharacters(in: .whitespaces).isEmpty
        if locked { return named && drafts.filter { $0.existingID == nil }.allSatisfy { !$0.apps.isEmpty } }
        return named && drafts.allSatisfy { !$0.apps.isEmpty }
    }

    private func addPhase() {
        let d = TrackDraft()
        drafts.append(d)
        openPhase = d.id
    }

    private func load() {
        if let pid = projectID, let p = store.project(pid) {
            name = p.name
            locked = p.isLocked
            drafts = p.tracks.map { t in
                let apps = p.apps(for: t)
                var kinds: [String: AppKind] = [:]
                for a in apps { kinds[a.bundleID] = t.kind(of: a.bundleID) }
                return TrackDraft(existingID: t.id, name: t.name, removable: t.total == 0, apps: apps, kinds: kinds,
                                  frozen: p.isLocked ? Set(apps.map(\.bundleID)) : [])
            }
            if store.isPreview && PreviewFlags.addPhase {
                var d = TrackDraft(name: "With a new tool",
                                   apps: [TrackedApp(bundleID: "com.adobe.Photoshop", name: "Adobe Photoshop 2025")],
                                   kinds: ["com.adobe.Photoshop": .tool])
                d.removable = true
                drafts.append(d)
            }
            if store.isPreview, let i = openPhaseIndex, drafts.indices.contains(i) {
                // Screenshot sample: one app added after the lock (removable), the rest frozen.
                drafts[i].apps.append(TrackedApp(bundleID: "com.tinyspeck.slackmacgap", name: "Slack"))
                drafts[i].kinds["com.tinyspeck.slackmacgap"] = .tool
                openPhase = drafts[i].id
            }
        } else {
            if store.isPreview {
                for i in drafts.indices {   // sample content so the screenshot matches the design's filled state
                    drafts[i].apps = [TrackedApp(bundleID: "com.figma.Desktop", name: "Figma")]
                    drafts[i].kinds["com.figma.Desktop"] = .tool
                }
                drafts[1].name = "With AI"   // phase 2: named + apps chosen + drawer closed = completed state
                if PreviewFlags.afterDone {   // the form right after tapping Done
                    name = "Promo Kit"
                    drafts[0].name = "From scratch"
                    drafts[1].name = ""       // apps chosen but not named yet: not completed
                    openPhase = nil
                    return
                }
            }
            openPhase = drafts[0].id
        }
    }

    private func resolvedDrafts() -> [TrackDraft] {
        drafts.enumerated().map { i, d in
            var d = d
            let n = d.name.trimmingCharacters(in: .whitespaces)
            d.name = n.isEmpty ? "Phase \(i + 1)" : n
            return d
        }
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespaces)
        if let pid = projectID {
            store.update(pid, name: n, drafts: resolvedDrafts())
            screen = .detail(pid)
        } else {
            let id = store.add(name: n, drafts: resolvedDrafts())
            if let first = store.project(id)?.tracks.first { store.start(id, first.id) }
            screen = .detail(id)
        }
    }

    /// Adds an app to a phase under the selected tab. Frozen apps keep their phase and tag.
    private func addApp(_ app: TrackedApp, kind: AppKind, to id: UUID) {
        guard let i = drafts.firstIndex(where: { $0.id == id }),
              app.bundleID != Bundle.main.bundleIdentifier,
              !drafts[i].frozen.contains(app.bundleID) else { return }
        if !drafts[i].apps.contains(app) { drafts[i].apps.append(app) }
        drafts[i].kinds[app.bundleID] = kind   // adding an app already in the other tab moves it
    }
}

/// The app drawer on its own (component view for the design reference, with the inline chooser open).
struct DrawerPreview: View {
    @State private var draft = TrackDraft(name: "", apps: [Suggestions.figma], kinds: ["com.figma.Desktop": .tool])
    @State private var kind = AppKind.tool

    var body: some View {
        AppPanel(draft: $draft, kind: $kind, onDone: {}, onPick: { _, _ in })
            .padding(20)
            .frame(width: 340)
            .background(DS.bg)
    }
}
