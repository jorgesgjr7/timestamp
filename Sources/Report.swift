import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Palette and small components (fixed colors: the PDF always prints in light mode)

enum RP {
    static let ink = Color(red: 0.10, green: 0.10, blue: 0.11)
    static let sub = Color(red: 0.42, green: 0.42, blue: 0.45)
    static let rule = Color(red: 0.88, green: 0.88, blue: 0.90)
    static let panel = Color(red: 0.96, green: 0.96, blue: 0.97)
    static let blue = Color(red: 0.18, green: 0.44, blue: 0.93)
    static let green = Color(red: 0.12, green: 0.62, blue: 0.33)
    static let orange = Color(red: 0.85, green: 0.46, blue: 0.10)

    static let pageW: CGFloat = 612      // US Letter, points
    static let pageH: CGFloat = 792
    static let margin: CGFloat = 48
    static let contentW: CGFloat = 516   // pageW - 2 * margin
}

typealias Comparison = (name: String, base: String, saved: Double, pct: Double, restarted: Bool, added: Bool)

struct RLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 8, weight: .semibold)).tracking(0.8).foregroundStyle(RP.sub)
    }
}

struct RChip: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text)
            .font(.system(size: 7.5, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 5).padding(.vertical, 1.5)
            .background(color.opacity(0.14), in: Capsule())
    }
}

struct RCell: View {
    let text: String
    let width: CGFloat
    var align: Alignment = .trailing
    var bold = false
    var mono = false
    var size: CGFloat = 10
    var color: Color = RP.ink

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: bold ? .semibold : .regular, design: mono ? .monospaced : .default))
            .foregroundStyle(color)
            .lineLimit(1)
            .frame(width: width, alignment: align)
    }
}

struct RPageTitle: View {
    let title: String
    var subtitle: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 18, weight: .bold)).foregroundStyle(RP.ink)
            if let subtitle {
                Text(subtitle).font(.system(size: 9.5)).foregroundStyle(RP.sub).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.bottom, 4)
    }
}

// MARK: - Page frame

struct ReportPage<Content: View>: View {
    let project: String
    let page: Int
    let pages: Int
    let warn: Bool
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Rectangle().fill(RP.rule).frame(height: 0.5)
            HStack {
                Text("TimeStamp · \(project)").lineLimit(1)
                Spacer()
                Text(warn ? "Data file modified outside TimeStamp" : "Data verified")
                    .foregroundStyle(warn ? RP.orange : RP.sub)
                Spacer()
                Text("Page \(page) of \(pages)")
            }
            .font(.system(size: 8)).foregroundStyle(RP.sub).padding(.top, 8)
        }
        .padding(.horizontal, RP.margin).padding(.top, RP.margin).padding(.bottom, 32)
        .frame(width: RP.pageW, height: RP.pageH)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }
}

// MARK: - Input

struct ReportInput {
    let project: Project
    let warnings: [IntegrityEvent]
    let attachmentsDir: URL
    let generated: Date
}

// MARK: - Page 1: summary

struct SummaryContent: View {
    let input: ReportInput
    private var p: Project { input.project }
    private var inc: Bool { p.includesUtilities }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            result
            phases
            apps
            footnotes
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                RLabel(text: "Time report")
                Spacer()
                Text("Generated " + noteDateFormatter.string(from: input.generated))
                    .font(.system(size: 9)).foregroundStyle(RP.sub)
            }
            Text(p.name).font(.system(size: 26, weight: .bold)).foregroundStyle(RP.ink)
            HStack(spacing: 8) {
                Text("Task #\(p.currentRun) · current").font(.system(size: 11)).foregroundStyle(RP.sub)
                if input.warnings.isEmpty {
                    RChip(text: "Data verified", color: RP.green)
                } else {
                    RChip(text: "Data file modified outside TimeStamp", color: RP.orange)
                }
            }
        }
    }

    private var result: some View {
        let comps = Project.comparisons(p.tracks, includeUtilities: inc)
        return VStack(alignment: .leading, spacing: 8) {
            RLabel(text: "Result")
            if comps.isEmpty {
                Text("No comparison yet. Log time in every phase to compare.")
                    .font(.system(size: 11)).foregroundStyle(RP.sub)
            } else {
                ForEach(Array(comps.enumerated()), id: \.offset) { i, c in
                    resultRow(c, big: i == 0)
                }
            }
            Text(inc ? "Counting tools and utilities." : "Counting tools only. Utilities are listed separately.")
                .font(.system(size: 9)).foregroundStyle(RP.sub)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RP.panel, in: RoundedRectangle(cornerRadius: 8))
    }

    private func resultRow(_ c: Comparison, big: Bool) -> some View {
        let good = c.saved >= 0
        let pct = Int(abs(c.pct).rounded())
        let text = good ? "Saved \(fmtShort(c.saved)) (\(pct)%)" : "\(fmtShort(-c.saved)) longer (\(pct)%)"
        return VStack(alignment: .leading, spacing: 2) {
            Text(text + (c.restarted ? " *" : "") + (c.added ? " †" : ""))
                .font(.system(size: big ? 24 : 13, weight: .bold))
                .foregroundStyle(good ? RP.green : RP.orange)
            Text("\(c.name) vs \(c.base)").font(.system(size: 10)).foregroundStyle(RP.sub)
        }
    }

    private var phases: some View {
        VStack(alignment: .leading, spacing: 0) {
            RLabel(text: "Phases").padding(.bottom, 6)
            HStack(spacing: 0) {
                RCell(text: "Phase", width: 196, align: .leading, size: 8.5, color: RP.sub)
                RCell(text: "Tools", width: 100, size: 8.5, color: RP.sub)
                RCell(text: "Utilities", width: 100, size: 8.5, color: RP.sub)
                RCell(text: inc ? "Counted (all)" : "Counted (tools)", width: 120, size: 8.5, color: RP.sub)
            }
            .padding(.bottom, 4)
            Rectangle().fill(RP.rule).frame(height: 0.5)
            ForEach(p.tracks) { t in
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        RCell(text: t.name + (t.attempts != nil ? " *" : "") + (t.addedAt != nil ? " †" : ""), width: 196, align: .leading, bold: true)
                        RCell(text: fmt(t.time(of: .tool)), width: 100, mono: true)
                        RCell(text: fmt(t.time(of: .utility)), width: 100, mono: true)
                        RCell(text: fmt(t.counted(includeUtilities: inc)), width: 120, bold: true, mono: true)
                    }
                    .padding(.vertical, 7)
                    Rectangle().fill(RP.rule).frame(height: 0.5)
                }
            }
        }
    }

    private var apps: some View {
        let tracks = p.tracks
        let colW = (RP.contentW - 150) / CGFloat(max(tracks.count, 1))
        let shown = Array(p.apps.prefix(14))
        return VStack(alignment: .leading, spacing: 0) {
            RLabel(text: "Time by app").padding(.bottom, 6)
            HStack(spacing: 0) {
                RCell(text: "App", width: 150, align: .leading, size: 8.5, color: RP.sub)
                ForEach(tracks) { t in RCell(text: t.name, width: colW, align: .leading, size: 8.5, color: RP.sub) }
            }
            .padding(.bottom, 4)
            Rectangle().fill(RP.rule).frame(height: 0.5)
            ForEach(shown) { a in
                HStack(spacing: 0) {
                    RCell(text: a.name, width: 150, align: .leading)
                    ForEach(tracks) { t in
                        HStack(spacing: 5) {
                            if t.counts(a.bundleID, among: p.apps) {
                                Text(fmt(t.seconds[a.bundleID] ?? 0))
                                    .font(.system(size: 10, design: .monospaced)).foregroundStyle(RP.ink)
                                let k = t.kind(of: a.bundleID)
                                RChip(text: k.short, color: k == .tool ? RP.blue : RP.sub)
                            } else {
                                Text("–").font(.system(size: 10)).foregroundStyle(RP.sub)
                            }
                        }
                        .frame(width: colW, alignment: .leading)
                    }
                }
                .padding(.vertical, 5)
            }
            if p.apps.count > shown.count {
                Text("+ \(p.apps.count - shown.count) more apps in the CSV export")
                    .font(.system(size: 9)).foregroundStyle(RP.sub).padding(.top, 4)
            }
        }
    }

    private var footnotes: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(p.tracks.filter { $0.addedAt != nil }) { t in
                if let d = t.addedAt {
                    Text("† \(t.name) was added during the task on \(noteDateFormatter.string(from: d)). It has no time before that moment, so compare it with care.")
                        .font(.system(size: 9)).foregroundStyle(RP.orange).fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(p.tracks.filter { $0.attempts != nil }) { t in
                if let a = t.attempts?.first {
                    Text("* \(t.name) was restarted once. Attempt 1: \(fmt(a.total)) · \(a.reason) · \(noteDateFormatter.string(from: a.endedAt)). Reference only, not counted in the figures above.")
                        .font(.system(size: 9)).foregroundStyle(RP.orange).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

// MARK: - History pages

struct HistoryContent: View {
    let input: ReportInput
    let runs: [CompletedRun]
    let first: Bool
    private var p: Project { input.project }
    private var inc: Bool { p.includesUtilities }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            RPageTitle(title: first ? "Previous tasks" : "Previous tasks (continued)",
                       subtitle: first ? "Finished tasks saved in History. Each task is a snapshot taken when it was finished." : nil)
            if first { average }
            table
        }
    }

    @ViewBuilder
    private var average: some View {
        let firsts = p.runs.compactMap { Project.comparisons($0.tracks, includeUtilities: inc).first }
        if firsts.count >= 2 {
            let n = Double(firsts.count)
            let avgSaved = firsts.map(\.saved).reduce(0, +) / n
            let avgPct = firsts.map(\.pct).reduce(0, +) / n
            let good = avgSaved >= 0
            VStack(alignment: .leading, spacing: 3) {
                RLabel(text: "Average over \(firsts.count) tasks")
                Text(good ? "Saved \(fmtShort(avgSaved)) (\(Int(avgPct.rounded()))%)"
                          : "\(fmtShort(-avgSaved)) longer (\(Int((-avgPct).rounded()))%)")
                    .font(.system(size: 20, weight: .bold)).foregroundStyle(good ? RP.green : RP.orange)
                Text(inc ? "Tools and utilities" : "Tools only").font(.system(size: 9)).foregroundStyle(RP.sub)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RP.panel, in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private var table: some View {
        let n = max(runs.first?.tracks.count ?? 1, 1)
        let phaseW = (RP.contentW - 40 - 78 - 100 - 34) / CGFloat(n)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                RCell(text: "Task", width: 40, align: .leading, size: 8.5, color: RP.sub)
                RCell(text: "Finished", width: 78, align: .leading, size: 8.5, color: RP.sub)
                ForEach(Array((runs.first?.tracks ?? []).enumerated()), id: \.offset) { _, t in
                    RCell(text: t.name, width: phaseW, align: .trailing, size: 8.5, color: RP.sub)
                }
                RCell(text: "Saved", width: 100, size: 8.5, color: RP.sub)
                RCell(text: "Notes", width: 34, size: 8.5, color: RP.sub)
            }
            .padding(.bottom, 4)
            Rectangle().fill(RP.rule).frame(height: 0.5)
            ForEach(runs) { r in
                VStack(alignment: .leading, spacing: 0) {
                    row(r, phaseW: phaseW)
                    ForEach(r.tracks.filter { $0.attempts != nil }) { t in
                        if let a = t.attempts?.first {
                            Text("* \(t.name): attempt 1 was \(fmt(a.total)) (\(a.reason)). Reference only.")
                                .font(.system(size: 8)).foregroundStyle(RP.orange).padding(.bottom, 3)
                        }
                    }
                    ForEach(r.tracks.filter { $0.addedAt != nil }) { t in
                        Text("† \(t.name) was added during the task.")
                            .font(.system(size: 8)).foregroundStyle(RP.orange).padding(.bottom, 3)
                    }
                    Rectangle().fill(RP.rule).frame(height: 0.5)
                }
            }
        }
    }

    private func row(_ r: CompletedRun, phaseW: CGFloat) -> some View {
        let c = Project.comparisons(r.tracks, includeUtilities: inc).first
        let saved: String = {
            guard let c else { return "n/a" }
            let pct = Int(abs(c.pct).rounded())
            return (c.saved >= 0 ? "\(fmtShort(c.saved)) (\(pct)%)" : "-\(fmtShort(-c.saved)) (\(pct)%)")
                + (c.restarted ? " *" : "") + (c.added ? " †" : "")
        }()
        let color: Color = (c?.saved ?? 0) >= 0 ? RP.green : RP.orange
        return HStack(spacing: 0) {
            RCell(text: "#\(r.number)", width: 40, align: .leading, bold: true)
            RCell(text: shortDateFormatter.string(from: r.finishedAt), width: 78, align: .leading)
            ForEach(r.tracks) { t in
                RCell(text: fmt(t.counted(includeUtilities: inc)), width: phaseW, mono: true)
            }
            RCell(text: saved, width: 100, bold: true, color: c == nil ? RP.sub : color)
            RCell(text: String(r.notes.count), width: 34)
        }
        .padding(.vertical, 6)
    }
}

// MARK: - Notes pages

struct NoteItem: Identifiable {
    let id = UUID()
    var header: String? = nil
    var note: Note? = nil
}

struct NotesContent: View {
    let input: ReportInput
    let items: [NoteItem]
    let first: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RPageTitle(title: first ? "Notes" : "Notes (continued)",
                       subtitle: first ? "Notes written during the task, with the time they were taken and the phase that was running." : nil)
            ForEach(items) { item in
                if let h = item.header {
                    Text(h).font(.system(size: 11, weight: .semibold)).foregroundStyle(RP.ink).padding(.top, 6)
                } else if let n = item.note {
                    card(n)
                }
            }
        }
    }

    private func card(_ n: Note) -> some View {
        var meta = noteDateFormatter.string(from: n.date)
        if let t = n.trackName {
            meta += " · \(t)" + ((n.attempt ?? 1) > 1 ? " (attempt \(n.attempt!))" : "") + " · \(fmt(n.elapsed ?? 0))"
        }
        return VStack(alignment: .leading, spacing: 6) {
            Text(meta).font(.system(size: 8.5)).foregroundStyle(RP.sub)
            if !n.text.isEmpty {
                Text(n.text).font(.system(size: 10)).foregroundStyle(RP.ink)
                    .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            }
            if !n.images.isEmpty {
                HStack(spacing: 8) {
                    ForEach(Array(n.images.prefix(4)), id: \.self) { name in thumb(name) }
                    if n.images.count > 4 {
                        Text("+\(n.images.count - 4)").font(.system(size: 9)).foregroundStyle(RP.sub)
                    }
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RP.panel, in: RoundedRectangle(cornerRadius: 6))
    }

    @ViewBuilder
    private func thumb(_ name: String) -> some View {
        if let img = NSImage(contentsOf: input.attachmentsDir.appendingPathComponent(name)) {
            Image(nsImage: img).resizable().scaledToFill()
                .frame(width: 96, height: 60).clipped()
                .clipShape(RoundedRectangle(cornerRadius: 4))
        } else {
            RoundedRectangle(cornerRadius: 4).fill(RP.rule).frame(width: 96, height: 60)
        }
    }
}

// MARK: - Audit pages

struct AuditContent: View {
    let rows: [AuditEntry]
    let first: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RPageTitle(title: first ? "Audit trail" : "Audit trail (continued)",
                       subtitle: first ? "Every play, pause, resume, idle discount and restart, with its timestamp. The log is stored inside the signed data file." : nil)
            HStack(spacing: 0) {
                RCell(text: "Time", width: 112, align: .leading, size: 8.5, color: RP.sub)
                RCell(text: "Task", width: 28, align: .leading, size: 8.5, color: RP.sub)
                RCell(text: "Event", width: 104, align: .leading, size: 8.5, color: RP.sub)
                RCell(text: "Phase", width: 86, align: .leading, size: 8.5, color: RP.sub)
                RCell(text: "Detail", width: 186, align: .leading, size: 8.5, color: RP.sub)
            }
            Rectangle().fill(RP.rule).frame(height: 0.5)
            ForEach(rows) { e in
                HStack(alignment: .top, spacing: 0) {
                    RCell(text: noteDateFormatter.string(from: e.date), width: 112, align: .leading, size: 8)
                    RCell(text: "#\(e.run)", width: 28, align: .leading, size: 8)
                    RCell(text: ReportBuilder.humanize(e.event), width: 104, align: .leading, bold: true, size: 8)
                    RCell(text: e.track ?? "", width: 86, align: .leading, size: 8)
                    Text(e.detail ?? "").font(.system(size: 8)).foregroundStyle(RP.sub).lineLimit(2)
                        .frame(width: 186, alignment: .leading)
                }
            }
        }
    }
}

// MARK: - Builder

@MainActor
enum ReportBuilder {
    enum Kind {
        case summary
        case history([CompletedRun], Bool)
        case notes([NoteItem], Bool)
        case audit([AuditEntry], Bool)
    }

    static func humanize(_ event: String) -> String {
        let s = event.replacingOccurrences(of: "_", with: " ")
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    static func paginate<T>(_ items: [T], first: CGFloat, rest: CGFloat, height: (T) -> CGFloat) -> [[T]] {
        var pages: [[T]] = [[]]
        var used: CGFloat = 0
        var cap = first
        for it in items {
            let h = height(it)
            if used + h > cap && !(pages.last?.isEmpty ?? true) {
                pages.append([])
                used = 0
                cap = rest
            }
            pages[pages.count - 1].append(it)
            used += h
        }
        return pages
    }

    static func noteHeight(_ n: Note) -> CGFloat {
        let lines = n.text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { max(1, Int(ceil(Double($0.count) / 82.0))) }.reduce(0, +)
        return 13 + 6 + CGFloat(lines) * 14 + (n.images.isEmpty ? 0 : 66) + 20 + 8
    }

    static func pages(_ input: ReportInput) -> [AnyView] {
        let p = input.project
        let inc = p.includesUtilities
        var kinds: [Kind] = [.summary]

        // History: newest task first
        if !p.runs.isEmpty {
            let chunks = paginate(Array(p.runs.reversed()), first: 470, rest: 600) { r in
                CGFloat(30 + r.tracks.filter { $0.attempts != nil }.count * 12)
            }
            for (i, c) in chunks.enumerated() where !c.isEmpty { kinds.append(.history(c, i == 0)) }
        }
        _ = inc

        // Notes: current task, then finished tasks
        var items: [NoteItem] = []
        if !p.notes.isEmpty {
            items.append(NoteItem(header: "Current task (#\(p.currentRun))"))
            items += p.notes.map { NoteItem(note: $0) }
        }
        for r in p.runs.reversed() where !r.notes.isEmpty {
            items.append(NoteItem(header: "Task #\(r.number)"))
            items += r.notes.map { NoteItem(note: $0) }
        }
        if !items.isEmpty {
            let chunks = paginate(items, first: 560, rest: 610) { it in
                it.note.map { noteHeight($0) } ?? 28
            }
            for (i, c) in chunks.enumerated() where !c.isEmpty { kinds.append(.notes(c, i == 0)) }
        }

        // Audit trail
        if !p.auditLog.isEmpty {
            let chunks = paginate(p.auditLog, first: 560, rest: 610) { e in
                (e.detail ?? "").count > 46 ? 24 : 14
            }
            for (i, c) in chunks.enumerated() where !c.isEmpty { kinds.append(.audit(c, i == 0)) }
        }

        let total = kinds.count
        let warn = !input.warnings.isEmpty
        return kinds.enumerated().map { idx, kind in
            AnyView(ReportPage(project: p.name, page: idx + 1, pages: total, warn: warn) {
                switch kind {
                case .summary: SummaryContent(input: input)
                case .history(let runs, let first): HistoryContent(input: input, runs: runs, first: first)
                case .notes(let items, let first): NotesContent(input: input, items: items, first: first)
                case .audit(let rows, let first): AuditContent(rows: rows, first: first)
                }
            })
        }
    }

    @discardableResult
    static func writePDF(_ pages: [AnyView], to url: URL) -> Bool {
        var box = CGRect(x: 0, y: 0, width: RP.pageW, height: RP.pageH)
        guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return false }
        for page in pages {
            let renderer = ImageRenderer(content: page)
            renderer.proposedSize = ProposedViewSize(width: RP.pageW, height: RP.pageH)
            renderer.render { _, draw in
                ctx.beginPDFPage(nil)
                draw(ctx)
                ctx.endPDFPage()
            }
        }
        ctx.closePDF()
        return true
    }

    static func writePNG(_ page: AnyView, to url: URL) {
        let renderer = ImageRenderer(content: page)
        renderer.scale = 2
        guard let img = renderer.nsImage, let tiff = img.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url)
    }
}

// MARK: - Export from the app

extension Store {
    func exportPDF(_ pid: UUID) {
        guard let p = project(pid) else { return }
        let input = ReportInput(project: p, warnings: integrityWarnings, attachmentsDir: attachmentsDir, generated: Date())
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "\(p.name) - report.pdf"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if ReportBuilder.writePDF(ReportBuilder.pages(input), to: url) {
            log(pid, "report_exported_pdf", detail: url.lastPathComponent)
            save()
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            NSSound.beep()
        }
    }
}

// MARK: - Sample report (layout model for Figma): run with --report-sample <dir>

@MainActor
enum ReportSample {
    static func run(_ dir: String) {
        let out = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let store = Store(preview: true)
        let input = ReportInput(project: store.projects[0], warnings: [], attachmentsDir: store.attachmentsDir, generated: Date())
        let pages = ReportBuilder.pages(input)
        ReportBuilder.writePDF(pages, to: out.appendingPathComponent("Sample-Report.pdf"))
        for (i, v) in pages.enumerated() {
            ReportBuilder.writePNG(v, to: out.appendingPathComponent("report-page-\(i + 1).png"))
        }
        print("pages: \(pages.count)")
    }
}
