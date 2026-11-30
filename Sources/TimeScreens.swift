import SwiftUI
import AppKit
import CoreText

// MARK: - Digital display style (Figma nodes 17:79 "04-project-time" and 21:237 "11-finish-task-confirm")

extension Color {
    /// 0xRRGGBB
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

enum LCD {
    // The card is dark in both appearances (same values in the Figma file for light and dark).
    /// Card background per section (1 to 4), in the order the phases appear.
    static let cardColors: [Color] = [
        Color(hex: 0x2F2B39), Color(hex: 0x2B3139), Color(hex: 0x2B3938), Color(hex: 0x392B2B),
    ]
    static func cardBG(_ index: Int) -> Color { cardColors[max(0, index) % cardColors.count] }
    static let border = Color(red: 0.714, green: 0.714, blue: 0.714)     // #b6b6b6
    static let well = Color(red: 0.110, green: 0.110, blue: 0.110)       // #1c1c1c
    static let gold = Color(red: 0.631, green: 0.584, blue: 0.455)       // #a19574
    static let label = Color(red: 0.635, green: 0.631, blue: 0.643)      // #a2a1a4
    static let muted = Color(red: 0.435, green: 0.424, blue: 0.459)      // #6f6c75
    static let heading = Color(red: 0.714, green: 0.714, blue: 0.714).opacity(0.85)

    /// Preferred first (the Figma font), then the one bundled in `Assets/`.
    static let familyCandidates = ["Digital Numbers", "DS-Digital"]

    /// Registers any .ttf/.otf shipped in the bundle's Resources (put fonts in `Assets/`) and picks the
    /// first candidate family that is installed. `nil` means a monospaced system font is used instead.
    static let family: String? = {
        for ext in ["ttf", "otf", "TTF", "OTF"] {
            for url in Bundle.main.urls(forResourcesWithExtension: ext, subdirectory: nil) ?? [] {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
        let installed = Set(NSFontManager.shared.availableFontFamilies)
        return familyCandidates.first { installed.contains($0) }
    }()

    static var available: Bool { family != nil }

    static func font(_ size: CGFloat) -> Font {
        if let family { return .custom(family, size: size) }
        return .system(size: size, weight: .semibold, design: .monospaced)
    }

    private static func nsFont(_ size: CGFloat) -> NSFont? {
        guard let family else { return nil }
        return NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: size)
    }

    /// Sizes for the big digits and the small ones so that "00:00" + "00" fill `width` like a watch face.
    /// 7-segment fonts have fixed-width digits, so the result does not change while the time runs.
    static func fittedSizes(width: CGFloat, gap: CGFloat = 4) -> (big: CGFloat, small: CGFloat) {
        let ratio: CGFloat = 0.36      // small digits relative to the big ones
        let ref: CGFloat = 100
        guard let bigFont = nsFont(ref), let smallFont = nsFont(ref * ratio) else { return (66, 24) }
        let digitalNumbers = family == "Digital Numbers"
        func w(_ text: String, _ font: NSFont, _ size: CGFloat, kern: CGFloat) -> CGFloat {
            NSAttributedString(string: text, attributes: [.font: font]).size().width
                + (digitalNumbers ? kern * size * CGFloat(text.count) : 0)
        }
        let natural = w("00:00", bigFont, ref, kern: -0.2) + w("00", smallFont, ref * ratio, kern: -0.02)
        guard natural > 0 else { return (66, 24) }
        let scale = (width - gap) / natural
        return (ref * scale, ref * ratio * scale)
    }

    /// Empty space a font keeps above the digits and below the baseline; trimmed so the display hugs the digits.
    static func trim(_ size: CGFloat) -> (top: CGFloat, bottom: CGFloat) {
        guard let f = nsFont(size) else { return (0, 0) }
        let cap = f.capHeight > 0 ? f.capHeight : size * 0.7
        return (max(0, f.ascender - cap), max(0, -f.descender + f.leading))
    }

    /// The negative tracking in the design is tuned for Digital Numbers only.
    static func tracking(_ value: CGFloat) -> CGFloat { family == "Digital Numbers" ? value : 0 }
}

/// Brushed-metal look for the gray texts inside the counter: a vertical chrome gradient with a darker
/// "horizon" band, brighter at the top and the bottom.
extension View {
    func metallic() -> some View {
        foregroundStyle(LinearGradient(stops: [
            .init(color: Color(hex: 0xE6E6EA), location: 0.00),
            .init(color: Color(hex: 0xA9A9B0), location: 0.42),
            .init(color: Color(hex: 0x74747B), location: 0.52),
            .init(color: Color(hex: 0xB4B4BA), location: 0.62),
            .init(color: Color(hex: 0xDADADF), location: 1.00),
        ], startPoint: .top, endPoint: .bottom))
    }
}

/// "See All": borderless text button (Figma node 17:125): SF 15, blue, 10 x 4 padding.
struct SeeAllButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15)).tracking(-0.23)
            .foregroundStyle(DS.blue)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// "▶ Start Section": outlined pill over a dimmed phase card.
struct StartSectionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17)).tracking(-0.43)
            .foregroundStyle(LCD.gold)
            .padding(.horizontal, 20).padding(.vertical, 14)
            .background(LCD.well, in: Capsule())
            .overlay(Capsule().stroke(LCD.gold, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// One phase as a digital display. A phase that isn't the active one, while another phase is running or
/// paused, is blurred with a "Start Section" button on top.
struct LCDCard: View {
    @EnvironmentObject var store: Store
    let project: Project
    let track: Track
    /// Compact view: the app list is left out (it shows after "See All").
    var compact = false
    var onRestart: () -> Void = {}

    private var sectionIndex: Int { project.tracks.firstIndex { $0.id == track.id } ?? 0 }
    private var active: Bool { store.isActive(project.id, track.id) }
    private var anotherIsActive: Bool { store.activeProjectID == project.id && !active }

    var body: some View {
        let dimmed = anotherIsActive
        content
            .blur(radius: dimmed ? 6 : 0)
            .allowsHitTesting(!dimmed)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay {
                if dimmed {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.2))
                        Button { store.start(project.id, track.id) } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "play.fill").font(.system(size: 12))
                                Text("Start Section")
                            }
                        }
                        .buttonStyle(StartSectionStyle())
                    }
                }
            }
            .shadow(color: .black.opacity(dimmed ? 0.12 : 0), radius: 20, y: 8)
    }

    private var content: some View {
        VStack(spacing: 12) {
            AssetImage(name: "divider", tint: Color(red: 0.886, green: 0.886, blue: 0.886))
                .frame(width: 262, height: 0.5)
            toolbar
            display
            AssetImage(name: "divider", tint: Color(red: 0.886, green: 0.886, blue: 0.886))
                .frame(width: 262, height: 0.5)
            notes
            if !compact { appRows }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(LCD.cardBG(sectionIndex))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(LCD.border, lineWidth: 1))
    }

    // Title + controls. The icons are the ones the app already used (play / pause / stop / restart).
    private var toolbar: some View {
        HStack(spacing: 10) {
            Text(track.name)
                .font(.system(size: 18, weight: .semibold)).tracking(-0.23)
                .textCase(.uppercase)
                .metallic()
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 2)
            if !active {
                control("play.fill") { store.start(project.id, track.id) }
            } else {
                if store.isRunning {
                    control("pause.fill", highlighted: true) { store.pause() }
                } else {
                    control("play.fill", highlighted: true) { store.resume() }
                }
                control("stop.fill") { store.stop() }
            }
            if track.canRestart {
                control("arrow.counterclockwise") { onRestart() }
                    .help("Restart this phase (allowed once per task)")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func control(_ symbol: String, highlighted: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(highlighted ? LCD.gold : LCD.muted)
                .padding(.horizontal, 8).frame(height: 24)
                .background(LCD.well, in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
    }

    // Tracked-app icons, then the big MM:SS with the hours beside it, sized to fill the display.
    private var display: some View {
        let secs = max(0, Int(track.counted(includeUtilities: project.includesUtilities)))
        let mmss = String(format: "%02d:%02d", (secs % 3600) / 60, secs % 60)   // moves every second
        let hh = String(format: "%02d", secs / 3600)
        let sizes = LCD.fittedSizes(width: 250)   // panel 340 - 2*20 - 2*16 - 2*8, with a little slack
        return VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 8) {
                ForEach(project.apps(for: track).prefix(8)) { app in AppIconView(bundleID: app.bundleID, size: 18) }
            }
            .frame(height: 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                digits(mmss, size: sizes.big, tracking: -0.2 * sizes.big)
                digits(hh, size: sizes.small, tracking: -0.02 * sizes.small)
                Spacer(minLength: 0)
            }
        }
        .foregroundStyle(LCD.gold)
        .padding(.horizontal, 8).padding(.vertical, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LCD.well)
        .overlay(alignment: .top) {
            LinearGradient(colors: [.black.opacity(0.25), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 4)
        }
        .overlay { glass }
    }

    private func digits(_ text: String, size: CGFloat, tracking: CGFloat) -> some View {
        let trim = LCD.trim(size)
        return Text(text)
            .font(LCD.font(size)).tracking(LCD.tracking(tracking))
            .lineLimit(1).fixedSize()
            .padding(.top, -trim.top).padding(.bottom, -trim.bottom)
    }

    /// Subtle glass over the display: faint scanlines and a diagonal reflection, like the watch crystal.
    private var glass: some View {
        ZStack {
            Canvas { ctx, size in
                var y: CGFloat = 0
                while y < size.height {
                    ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.black.opacity(0.16)))
                    y += 3
                }
            }
            Canvas { ctx, size in
                var glare = Path()
                glare.move(to: .zero)
                glare.addLine(to: CGPoint(x: size.width * 0.58, y: 0))
                glare.addLine(to: CGPoint(x: size.width * 0.26, y: size.height))
                glare.addLine(to: CGPoint(x: 0, y: size.height))
                glare.closeSubpath()
                ctx.fill(glare, with: .linearGradient(
                    Gradient(colors: [.white.opacity(0.11), .white.opacity(0.02)]),
                    startPoint: .zero, endPoint: CGPoint(x: size.width * 0.5, y: size.height)))
            }
            .blendMode(.screen)
        }
        .allowsHitTesting(false)
    }

    // Restart / added-during-task notes from the previous card (kept so no information is lost).
    @ViewBuilder
    private var notes: some View {
        VStack(alignment: .leading, spacing: 2) {
            // Printed-label look, like "WATER RESIST" on the watch: section-title style, smaller, spaced out.
            Text(project.includesUtilities ? "Counting tools + utilities" : "Counting tools only")
                .font(.system(size: 11, weight: .semibold)).tracking(0.6)
                .textCase(.uppercase)
                .metallic()
            if !compact && active && store.isRunning && !store.focusName.isEmpty {
                Text("In focus: \(store.focusName) · \(store.focusCounted ? "counting" : "not counted")")
                    .font(.caption2).foregroundStyle(store.focusCounted ? LCD.gold : LCD.label)
            }
            if let prev = track.attempts?.first {
                Text("Attempt \(track.attemptNumber) of \(Track.maxAttempts) · attempt 1 was \(fmt(prev.total)) (\(prev.reason))")
                    .font(.caption2).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let added = track.addedAt {
                Text("Added during the task · \(noteDateFormatter.string(from: added))")
                    .font(.caption2).foregroundStyle(.orange)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var appRows: some View {
        VStack(spacing: 8) {
            ForEach(project.apps(for: track)) { app in
                let kind = track.kind(of: app.bundleID)
                HStack(spacing: 8) {
                    AppIconView(bundleID: app.bundleID, size: 18)
                    Text(app.name)
                        .font(.system(size: 13, weight: .bold)).tracking(-0.26)
                        .metallic().lineLimit(1)
                    Text(kind.short)
                        .font(.system(size: 10, weight: .bold)).tracking(-0.2)
                        .metallic()
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(LCD.well, in: Capsule())
                    Text(fmt(track.seconds[app.bundleID] ?? 0))
                        .font(LCD.font(12)).tracking(LCD.tracking(-2.4))
                        .foregroundStyle(LCD.gold)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
    }
}

// MARK: - Segmented control "Time | Notes | History" (Figma nodes 21:360 and 21:396)

struct TabSegment: View {
    @Binding var selection: DetailTab

    var body: some View {
        let tabs = Array(DetailTab.allCases)
        HStack(spacing: 0) {
            ForEach(tabs.indices, id: \.self) { i in
                let tab = tabs[i]
                let selected = tab == selection
                Button { selection = tab } label: {
                    Text(tab.rawValue)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(selected ? Color.white : DS.ink)
                        .padding(.horizontal, 10).frame(height: 24)
                        .background(selected ? DS.tint : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                if i < tabs.count - 1 {
                    // Separator only between two unselected neighbours.
                    let hidden = selected || tabs[i + 1] == selection
                    Rectangle().fill(DS.divider).frame(width: 1, height: 14).opacity(hidden ? 0 : 1)
                }
            }
        }
        .background(DS.control, in: RoundedRectangle(cornerRadius: 6))
        .frame(maxWidth: .infinity)   // hugs its content, centered
    }
}

// MARK: - Window height: grow with the content instead of scrolling inside the phase cards

struct DesiredHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

struct ContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// True while the Time tab shows the compact view: the window then hugs its content instead of keeping a minimum height.
struct HugKey: PreferenceKey {
    static var defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}
