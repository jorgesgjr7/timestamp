import SwiftUI
import AppKit
import UniformTypeIdentifiers
import CryptoKit
import Security

// MARK: - Models

struct TrackedApp: Codable, Hashable, Identifiable {
    var bundleID: String
    var name: String
    var id: String { bundleID }
}

/// Category of an app inside a phase: Tool (work) or Utility (support).
enum AppKind: String, Codable {
    case tool, utility

    var label: String { self == .tool ? "Tool" : "Utility" }
    var short: String { self == .tool ? "Tool" : "Util." }

    static let utilityBundles: Set<String> = [
        "com.google.Chrome", "com.apple.Safari", "org.mozilla.firefox", "company.thebrowser.Browser",
        "com.microsoft.edgemac", "com.brave.Browser", "com.apple.mail", "com.apple.Notes",
        "com.apple.calculator", "com.tinyspeck.slackmacgap", "com.apple.MobileSMS", "com.spotify.client",
        "com.apple.Music", "com.microsoft.teams2", "us.zoom.xos", "net.whatsapp.WhatsApp",
        "com.apple.finder", "notion.id",
    ]

    static func suggested(_ bundleID: String) -> AppKind {
        utilityBundles.contains(bundleID) ? .utility : .tool
    }
}

/// An archived earlier attempt of a phase (kept visible in reports, flagged as restarted).
struct Attempt: Codable, Identifiable {
    var id = UUID()
    var number: Int
    var endedAt = Date()
    var reason: String
    var seconds: [String: Double]
    var total: Double { seconds.values.reduce(0, +) }
}

/// A "phase" = an independent counter inside the project (e.g. "From scratch" vs "With AI").
struct Track: Codable, Identifiable {
    var id = UUID()
    var name: String
    var seconds: [String: Double] = [:]
    /// Category chosen per app in this phase (if absent, the automatic suggestion is used).
    var kindOverrides: [String: AppKind]? = nil
    /// Earlier attempts of this phase in the current task (at most one: 2 attempts in total).
    var attempts: [Attempt]? = nil
    /// Apps that count in this phase. nil (older data) = every app of the project.
    var appIDs: [String]? = nil
    /// Set when the phase was added after the task had already started (it has no time before this moment).
    var addedAt: Date? = nil

    func counts(_ bundleID: String, among apps: [TrackedApp]) -> Bool {
        if let ids = appIDs { return ids.contains(bundleID) }
        return apps.contains { $0.bundleID == bundleID }
    }

    static let maxAttempts = 2
    var attemptNumber: Int { (attempts?.count ?? 0) + 1 }
    var canRestart: Bool { attemptNumber < Track.maxAttempts && total > 0 }

    var total: Double { seconds.values.reduce(0, +) }

    func kind(of bundleID: String) -> AppKind { kindOverrides?[bundleID] ?? .suggested(bundleID) }

    func time(of kind: AppKind) -> Double {
        seconds.filter { self.kind(of: $0.key) == kind }.values.reduce(0, +)
    }

    func counted(includeUtilities: Bool) -> Double {
        includeUtilities ? total : time(of: .tool)
    }
}

struct Note: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var text: String
    var images: [String] = []
    var trackName: String?
    var elapsed: Double?
    var attempt: Int? = nil
}

/// One entry in the project's audit trail.
struct AuditEntry: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var event: String
    var track: String?
    var detail: String?
    var run: Int
}

/// A finished task: a snapshot of the counters, notes and apps at the moment it was finished.
struct CompletedRun: Codable, Identifiable {
    var id = UUID()
    var number: Int
    var startedAt: Date
    var finishedAt: Date
    var apps: [TrackedApp]
    var tracks: [Track]
    var notes: [Note]
}

struct Project: Codable, Identifiable {
    var id = UUID()
    var name: String
    var apps: [TrackedApp]
    var tracks: [Track]
    var notes: [Note] = []
    var createdAt = Date()
    /// Report: include utilities in the time and in the comparison? (default: tools only)
    var includeUtilities: Bool? = nil
    /// Set on the first play of a run. While set, phases, apps and tags cannot change.
    var lockedAt: Date? = nil
    var history: [CompletedRun]? = nil
    var audit: [AuditEntry]? = nil

    var includesUtilities: Bool { includeUtilities ?? false }
    var runs: [CompletedRun] { history ?? [] }
    var auditLog: [AuditEntry] { audit ?? [] }
    var isLocked: Bool { lockedAt != nil || tracks.contains { $0.total > 0 } }
    var currentRun: Int { runs.count + 1 }

    /// The apps that belong to one phase.
    func apps(for t: Track) -> [TrackedApp] {
        apps.filter { t.counts($0.bundleID, among: apps) }
    }

    /// Savings of each phase versus the first one.
    static func comparisons(_ tracks: [Track], includeUtilities inc: Bool)
        -> [(name: String, base: String, saved: Double, pct: Double, restarted: Bool, added: Bool)] {
        guard let base = tracks.first else { return [] }
        let b = base.counted(includeUtilities: inc)
        guard b > 0 else { return [] }
        return tracks.dropFirst().compactMap { t in
            let c = t.counted(includeUtilities: inc)
            guard c > 0 else { return nil }
            let saved = b - c
            return (t.name, base.name, saved, saved / b * 100, base.attempts != nil || t.attempts != nil,
                    base.addedAt != nil || t.addedAt != nil)
        }
    }
}

struct TrackDraft: Identifiable {
    var id = UUID()
    var existingID: UUID? = nil
    var name: String = ""
    var removable = true
    var apps: [TrackedApp] = []
    var kinds: [String: AppKind] = [:]
    /// Apps that were already in the phase when the project was locked (cannot be removed or re-tagged).
    var frozen: Set<String> = []

    func kind(of bundleID: String) -> AppKind { kinds[bundleID] ?? .tool }

    /// Explicit kind for every app of the phase (chosen through the Tools / Utilities tab).
    var resolvedKinds: [String: AppKind] {
        var out: [String: AppKind] = [:]
        for a in apps { out[a.bundleID] = kind(of: a.bundleID) }
        return out
    }
}

struct IntegrityEvent: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var kind: String       // "modified" | "legacy_import"
    var detail: String
    var isWarning: Bool { kind != "legacy_import" }
}

struct DeletionRecord: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var projectName: String
    var totalSeconds: Double
    var runs: Int
}

/// What actually goes in the signed payload.
struct Database: Codable {
    var version = 3
    var projects: [Project]
    var integrityEvents: [IntegrityEvent]
    var deletions: [DeletionRecord]
}

/// File on disk: the payload bytes plus an HMAC-SHA256 signature of those exact bytes.
struct Envelope: Codable {
    var payload: Data
    var signature: String
}

// MARK: - Helpers

func fmt(_ s: Double) -> String {
    let t = max(0, Int(s))
    return String(format: "%02d:%02d:%02d", t / 3600, (t % 3600) / 60, t % 60)
}

func fmtShort(_ s: Double) -> String {
    let t = max(0, Int(s))
    let h = t / 3600, m = (t % 3600) / 60, sec = t % 60
    if h > 0 { return "\(h)h \(m)min" }
    if m > 0 { return "\(m)min \(sec)s" }
    return "\(sec)s"
}

let noteDateFormatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US")
    f.dateFormat = "MMM d, yyyy h:mm:ss a"
    return f
}()

let shortDateFormatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US")
    f.dateFormat = "MMM d, yyyy"
    return f
}()

func csvEscape(_ s: String) -> String {
    "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
}

// MARK: - Idle prompt window

@MainActor
final class IdleWindow {
    private var panel: NSPanel?

    func show(store: Store) {
        hide()
        let host = NSHostingController(rootView: IdlePromptView().environmentObject(store))
        let p = NSPanel(contentViewController: host)
        p.styleMask = [.titled]
        p.title = "TimeStamp"
        p.level = .floating
        p.isReleasedWhenClosed = false
        p.setContentSize(host.view.fittingSize)
        p.center()
        p.orderFrontRegardless()
        panel = p
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
    }
}

// MARK: - Store

@MainActor
final class Store: ObservableObject {
    @Published var projects: [Project] = []
    @Published var integrityEvents: [IntegrityEvent] = []
    @Published var deletions: [DeletionRecord] = []
    @Published var activeProjectID: UUID?
    @Published var activeTrackID: UUID?
    @Published var isRunning = false

    // Idle
    @Published var idleEnabled: Bool { didSet { UserDefaults.standard.set(idleEnabled, forKey: "idleEnabled") } }
    @Published var idleMinutes: Int { didSet { UserDefaults.standard.set(idleMinutes, forKey: "idleMinutes") } }
    @Published var idleDiscount: Double = 0
    @Published var idlePromptShown = false

    // Note drafts (per project) survive the panel closing
    @Published var draftText: [UUID: String] = [:]
    @Published var draftImages: [UUID: [String]] = [:]

    let isPreview: Bool
    private let fileURL: URL
    let dataDir: URL
    let attachmentsDir: URL

    private var timer: Timer?
    private var lastTick = Date()
    private var ticks = 0

    private var idleAccum: [String: Double] = [:]
    private var idleFrozen = false
    private var idleDismissed = false
    private let idleWindow = IdleWindow()

    init(preview: Bool = false, empty: Bool = false, flagged: Bool = false) {
        isPreview = preview
        let ud = UserDefaults.standard
        idleEnabled = ud.object(forKey: "idleEnabled") as? Bool ?? true
        idleMinutes = ud.object(forKey: "idleMinutes") as? Int ?? 2

        let base: URL
        if preview {
            base = FileManager.default.temporaryDirectory.appendingPathComponent("TimeStampPreview", isDirectory: true)
        } else if let override = ProcessInfo.processInfo.environment["TIMESTAMP_DATA_DIR"] {
            base = URL(fileURLWithPath: override, isDirectory: true)   // used by tests
        } else {
            base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("TimeStamp", isDirectory: true)
        }
        dataDir = base
        attachmentsDir = base.appendingPathComponent("Attachments", isDirectory: true)
        try? FileManager.default.createDirectory(at: attachmentsDir, withIntermediateDirectories: true)
        fileURL = base.appendingPathComponent("projects_v2.json")

        if preview {
            if !empty { loadSample(flagged: flagged) }
        } else {
            loadFromDisk()
            // Restore the session (active project/phase) as PAUSED: one click resumes.
            if let ps = ud.string(forKey: "activeProject"), let ts = ud.string(forKey: "activeTrack"),
               let pid = UUID(uuidString: ps), let tid = UUID(uuidString: ts),
               let p = project(pid), p.tracks.contains(where: { $0.id == tid }) {
                activeProjectID = pid
                activeTrackID = tid
                log(pid, "session_restored", track: trackName(pid, tid), detail: "app launched; counter restored as paused")
                save()
            }
            // On app termination (logout, shutdown), write whatever is pending.
            NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
                                                   object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if self.isRunning, let pid = self.activeProjectID, let tid = self.activeTrackID {
                        self.tick(checkIdle: false)
                        self.log(pid, "app_terminated", track: self.trackName(pid, tid), detail: "app closed while the counter was running")
                    }
                    self.save()
                }
            }
        }
    }

    // MARK: Persistence + signature

    /// Key kept in the app's preferences. Detects manual edits of the data file; it is not
    /// protection against someone who deliberately reads the app's preferences and code.
    private static func signingKey() -> SymmetricKey {
        let ud = UserDefaults.standard
        let pepper = Data("timestamp.integrity.v1".utf8)
        if let s = ud.string(forKey: "integrityKey"), let d = Data(base64Encoded: s) {
            return SymmetricKey(data: d + pepper)
        }
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let d = Data(bytes)
        ud.set(d.base64EncodedString(), forKey: "integrityKey")
        return SymmetricKey(data: d + pepper)
    }

    private static func sign(_ payload: Data) -> String {
        let mac = HMAC<SHA256>.authenticationCode(for: payload, using: signingKey())
        return Data(mac).map { String(format: "%02x", $0) }.joined()
    }

    func save() {
        guard !isPreview else { return }
        let db = Database(projects: projects, integrityEvents: integrityEvents, deletions: deletions)
        guard let payload = try? JSONEncoder().encode(db),
              let data = try? JSONEncoder().encode(Envelope(payload: payload, signature: Self.sign(payload))) else { return }
        try? data.write(to: fileURL, options: .atomic)
        FileManager.default.createFile(atPath: signedMarker.path, contents: Data())
    }

    /// Marker saying "a signed data file was written here before". After that, an unsigned
    /// legacy-format file is no longer accepted silently.
    private var signedMarker: URL { dataDir.appendingPathComponent(".signed") }

    private func loadFromDisk() {
        guard let raw = try? Data(contentsOf: fileURL) else { return }
        let dec = JSONDecoder()
        var found: [IntegrityEvent] = []

        if let env = try? dec.decode(Envelope.self, from: raw), let db = try? dec.decode(Database.self, from: env.payload) {
            projects = db.projects
            integrityEvents = db.integrityEvents
            deletions = db.deletions
            if env.signature != Self.sign(env.payload) {
                found.append(IntegrityEvent(kind: "modified",
                    detail: "Signature mismatch: the data file was changed outside TimeStamp."))
            }
        } else if let legacy = try? dec.decode([Project].self, from: raw) {
            projects = legacy
            if FileManager.default.fileExists(atPath: signedMarker.path) {
                found.append(IntegrityEvent(kind: "modified",
                    detail: "An unsigned data file replaced the signed one."))
            } else {
                found.append(IntegrityEvent(kind: "legacy_import",
                    detail: "Data from an earlier version was imported and signed."))
            }
        } else {
            let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
            let backup = dataDir.appendingPathComponent("projects_unreadable_\(stamp).json")
            try? FileManager.default.copyItem(at: fileURL, to: backup)
            found.append(IntegrityEvent(kind: "modified",
                detail: "The data file was unreadable or altered. A copy was kept as \(backup.lastPathComponent)."))
        }
        if !found.isEmpty {
            integrityEvents.append(contentsOf: found)
            save()
        }
    }

    var integrityWarnings: [IntegrityEvent] { integrityEvents.filter(\.isWarning) }

    // MARK: Access

    func index(of id: UUID) -> Int? { projects.firstIndex { $0.id == id } }
    func project(_ id: UUID) -> Project? { index(of: id).map { projects[$0] } }

    func trackName(_ pid: UUID, _ tid: UUID) -> String? {
        project(pid)?.tracks.first(where: { $0.id == tid })?.name
    }

    var activeTrackName: String {
        guard let pid = activeProjectID, let tid = activeTrackID, let p = project(pid),
              let t = p.tracks.first(where: { $0.id == tid }) else { return "" }
        return "\(p.name) · \(t.name)"
    }

    func isActive(_ pid: UUID, _ tid: UUID) -> Bool {
        activeProjectID == pid && activeTrackID == tid
    }

    // MARK: Audit

    func log(_ pid: UUID, _ event: String, track: String? = nil, detail: String? = nil) {
        guard let i = index(of: pid) else { return }
        var a = projects[i].audit ?? []
        a.append(AuditEntry(event: event, track: track, detail: detail, run: projects[i].currentRun))
        projects[i].audit = a
    }

    // MARK: Projects

    @discardableResult
    func add(name: String, drafts: [TrackDraft]) -> UUID {
        var union: [TrackedApp] = []
        for d in drafts { for a in d.apps where !union.contains(a) { union.append(a) } }
        let tracks = drafts.map { Track(name: $0.name, kindOverrides: $0.resolvedKinds, appIDs: $0.apps.map(\.bundleID)) }
        let p = Project(name: name, apps: union, tracks: tracks)
        projects.append(p)
        log(p.id, "project_created", detail: "phases: " + drafts.map(\.name).joined(separator: ", "))
        save()
        return p.id
    }

    func update(_ id: UUID, name: String, drafts: [TrackDraft]) {
        guard let i = index(of: id) else { return }
        // A locked project only accepts a rename. Phases, apps and tags are frozen.
        if projects[i].isLocked {
            if projects[i].name != name {
                log(id, "project_renamed", detail: "\(projects[i].name) -> \(name)")
                projects[i].name = name
            }
            // Older phases without an explicit app list use "all project apps": make that explicit first,
            // so an app added to one phase never leaks into another.
            for t in projects[i].tracks.indices where projects[i].tracks[t].appIDs == nil {
                projects[i].tracks[t].appIDs = projects[i].apps(for: projects[i].tracks[t]).map(\.bundleID)
            }
            // Add-only: phases, existing apps and their tags stay as they are. A new app counts from now on.
            for d in drafts {
                guard let eid = d.existingID, let ti = projects[i].tracks.firstIndex(where: { $0.id == eid }) else { continue }
                var ids = projects[i].tracks[ti].appIDs ?? []
                var kinds = projects[i].tracks[ti].kindOverrides ?? [:]
                for a in d.apps where !ids.contains(a.bundleID) {
                    let k = d.kind(of: a.bundleID)
                    ids.append(a.bundleID)
                    kinds[a.bundleID] = k
                    if !projects[i].apps.contains(a) { projects[i].apps.append(a) }
                    log(id, "app_added", track: projects[i].tracks[ti].name,
                        detail: "\(a.name) added as \(k.label); it counts only from this moment")
                }
                projects[i].tracks[ti].appIDs = ids
                projects[i].tracks[ti].kindOverrides = kinds
            }
            // New phases are accepted too (up to 4). They start at zero and are marked as added during the task.
            for d in drafts where d.existingID == nil {
                guard projects[i].tracks.count < 4, !d.apps.isEmpty else { continue }
                let trimmed = d.name.trimmingCharacters(in: .whitespaces)
                let phaseName = trimmed.isEmpty ? "Phase \(projects[i].tracks.count + 1)" : trimmed
                var t = Track(name: phaseName, kindOverrides: d.resolvedKinds, appIDs: d.apps.map(\.bundleID))
                t.addedAt = Date()
                for a in d.apps where !projects[i].apps.contains(a) { projects[i].apps.append(a) }
                projects[i].tracks.append(t)
                log(id, "phase_added", track: phaseName,
                    detail: "added during the task with \(d.apps.count) \(d.apps.count == 1 ? "app" : "apps"); starts at zero")
            }
            save()
            return
        }
        var newTracks: [Track] = []
        for d in drafts {
            if let eid = d.existingID, var t = projects[i].tracks.first(where: { $0.id == eid }) {
                t.name = d.name
                t.kindOverrides = d.resolvedKinds
                t.appIDs = d.apps.map(\.bundleID)
                newTracks.append(t)
            } else {
                newTracks.append(Track(name: d.name, kindOverrides: d.resolvedKinds, appIDs: d.apps.map(\.bundleID)))
            }
        }
        if let tid = activeTrackID, activeProjectID == id, !newTracks.contains(where: { $0.id == tid }) { stop() }
        var union: [TrackedApp] = []
        for d in drafts { for a in d.apps where !union.contains(a) { union.append(a) } }
        projects[i].name = name
        projects[i].apps = union
        projects[i].tracks = newTracks
        save()
    }

    func delete(_ id: UUID) {
        guard let p = project(id) else { return }
        if activeProjectID == id { stop() }
        let allTracks = p.tracks + p.runs.flatMap(\.tracks)
        var all: Double = 0
        for t in allTracks {
            all += t.total
            for a in t.attempts ?? [] { all += a.total }
        }
        deletions.append(DeletionRecord(projectName: p.name, totalSeconds: all, runs: p.runs.count))
        for n in p.notes + p.runs.flatMap(\.notes) {
            for img in n.images { try? FileManager.default.removeItem(at: imageURL(img)) }
        }
        projects.removeAll { $0.id == id }
        save()
    }

    /// Finishing a task saves the run to History and starts the project over.
    func finishTask(_ pid: UUID) {
        guard let i = index(of: pid), projects[i].tracks.contains(where: { $0.total > 0 }) else { return }
        if activeProjectID == pid { stop() }
        let p = projects[i]
        let run = CompletedRun(number: p.currentRun, startedAt: p.lockedAt ?? p.createdAt, finishedAt: Date(),
                               apps: p.apps, tracks: p.tracks, notes: p.notes)
        log(pid, "task_finished", detail: "run \(run.number) saved to history")
        var h = projects[i].history ?? []
        h.append(run)
        projects[i].history = h
        for t in projects[i].tracks.indices {
            projects[i].tracks[t].seconds = [:]
            projects[i].tracks[t].attempts = nil   // a new task starts with a fresh attempt allowance
            projects[i].tracks[t].addedAt = nil
        }
        projects[i].notes = []
        projects[i].lockedAt = nil
        save()
    }

    static let restartReasons = ["Forgot to pause", "Started the wrong phase",
                                 "Interrupted by something urgent", "Technical problem"]

    /// Archives the current attempt of one phase and starts it over. Allowed once per phase per task
    /// (2 attempts in total), with a reason from a fixed list.
    func restartPhase(_ pid: UUID, _ tid: UUID, reason: String) {
        guard let i = index(of: pid), let t = projects[i].tracks.firstIndex(where: { $0.id == tid }),
              projects[i].tracks[t].canRestart, Self.restartReasons.contains(reason) else { return }
        if activeProjectID == pid && activeTrackID == tid { stop() }
        let track = projects[i].tracks[t]
        var list = track.attempts ?? []
        list.append(Attempt(number: track.attemptNumber, reason: reason, seconds: track.seconds))
        projects[i].tracks[t].attempts = list
        projects[i].tracks[t].seconds = [:]
        log(pid, "phase_restarted", track: track.name,
            detail: "attempt \(track.attemptNumber) archived at \(fmt(track.total)); reason: \(reason)")
        save()
    }

    func quit() {
        if isRunning { pause(reason: "quit") }
        NSApp.terminate(nil)
    }

    func setIncludeUtilities(_ pid: UUID, _ value: Bool) {
        guard let i = index(of: pid) else { return }
        projects[i].includeUtilities = value
        save()
    }

    // MARK: Timer

    func start(_ pid: UUID, _ tid: UUID) {
        if !(activeProjectID == pid && activeTrackID == tid) { stop() }
        begin(pid, tid, event: "play")
    }

    func resume() {
        guard let p = activeProjectID, let t = activeTrackID else { return }
        begin(p, t, event: "resume")
    }

    private func begin(_ pid: UUID, _ tid: UUID, event: String) {
        activeProjectID = pid
        activeTrackID = tid
        saveSession()
        if let i = index(of: pid), projects[i].lockedAt == nil {
            projects[i].lockedAt = Date()
            log(pid, "project_locked", detail: "phases, apps and tags are frozen until the task is finished")
        }
        log(pid, event, track: trackName(pid, tid))
        isRunning = true
        lastTick = Date()
        idleAccum = [:]
        idleDismissed = false
        timer?.invalidate()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        save()
    }

    func pause(reason: String = "manual") {
        guard isRunning else { return }
        tick(checkIdle: false)
        isRunning = false
        timer?.invalidate()
        timer = nil
        if let pid = activeProjectID, let tid = activeTrackID {
            log(pid, "pause", track: trackName(pid, tid), detail: reason)
        }
        closeIdlePrompt()
        save()
    }

    func stop() {
        if isRunning { tick(checkIdle: false) }
        if let pid = activeProjectID {
            log(pid, "stop", track: activeTrackID.flatMap { trackName(pid, $0) })
        }
        isRunning = false
        activeProjectID = nil
        activeTrackID = nil
        saveSession()
        timer?.invalidate()
        timer = nil
        closeIdlePrompt()
        save()
    }

    private func saveSession() {
        guard !isPreview else { return }
        let ud = UserDefaults.standard
        ud.set(activeProjectID?.uuidString, forKey: "activeProject")
        ud.set(activeTrackID?.uuidString, forKey: "activeTrack")
    }

    private static func systemIdle() -> Double {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }

    private func tick(checkIdle: Bool = true) {
        let now = Date()
        let delta = min(now.timeIntervalSince(lastTick), 5)
        lastTick = now
        guard isRunning, let pid = activeProjectID, let tid = activeTrackID,
              let pi = index(of: pid), let ti = projects[pi].tracks.firstIndex(where: { $0.id == tid }) else { return }

        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        var counted = false
        if let front, projects[pi].tracks[ti].counts(front, among: projects[pi].apps) {
            projects[pi].tracks[ti].seconds[front, default: 0] += delta
            counted = true
        }

        if idleEnabled && checkIdle {
            let idle = Self.systemIdle()
            let threshold = Double(idleMinutes * 60)
            if idle < 5 {
                if idlePromptShown { idleFrozen = true } else { idleAccum = [:] }
            } else if !(idlePromptShown && idleFrozen), counted, let front {
                idleAccum[front, default: 0] += delta
            }
            if idle < threshold { idleDismissed = false }
            if !idlePromptShown && !idleDismissed && idle >= threshold {
                idleFrozen = false
                idlePromptShown = true
                idleDiscount = idleAccum.values.reduce(0, +)
                log(pid, "idle_prompt_shown", track: projects[pi].tracks[ti].name,
                    detail: "no keyboard or mouse input for \(idleMinutes) min")
                idleWindow.show(store: self)
            } else if idlePromptShown {
                idleDiscount = idleAccum.values.reduce(0, +)
            }
        }

        ticks += 1
        if ticks % 10 == 0 { save() }
    }

    // MARK: Idle

    private func closeIdlePrompt() {
        idlePromptShown = false
        idleFrozen = false
        idleAccum = [:]
        idleDiscount = 0
        idleWindow.hide()
    }

    func idleContinue() {
        if let pid = activeProjectID, let tid = activeTrackID {
            log(pid, "idle_keep_counting", track: trackName(pid, tid), detail: "user chose to keep counting")
            save()
        }
        idleDismissed = true
        closeIdlePrompt()
    }

    /// Pauses and removes from the counter the time the user was idle.
    func idlePause() {
        let discount = idleAccum
        let removed = discount.values.reduce(0, +)
        let pid = activeProjectID, tid = activeTrackID
        pause(reason: "idle prompt")
        guard let pid, let tid, let pi = index(of: pid),
              let ti = projects[pi].tracks.firstIndex(where: { $0.id == tid }) else { return }
        for (bundle, sec) in discount {
            let cur = projects[pi].tracks[ti].seconds[bundle] ?? 0
            projects[pi].tracks[ti].seconds[bundle] = max(0, cur - sec)
        }
        log(pid, "idle_discount", track: projects[pi].tracks[ti].name, detail: "removed \(fmt(removed)) of idle time")
        save()
    }

    // MARK: Notes and images

    func imageURL(_ name: String) -> URL { attachmentsDir.appendingPathComponent(name) }

    func saveImage(_ image: NSImage) -> String? {
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return nil }
        let name = UUID().uuidString + ".png"
        do { try png.write(to: imageURL(name)); return name } catch { return nil }
    }

    func addDraftImage(_ pid: UUID, _ name: String) {
        draftImages[pid, default: []].append(name)
    }

    func removeDraftImage(_ pid: UUID, _ name: String) {
        draftImages[pid]?.removeAll { $0 == name }
        try? FileManager.default.removeItem(at: imageURL(name))
    }

    func addNote(_ pid: UUID) {
        guard let i = index(of: pid) else { return }
        let text = (draftText[pid] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let imgs = draftImages[pid] ?? []
        guard !text.isEmpty || !imgs.isEmpty else { return }
        var n = Note(text: text, images: imgs)
        if activeProjectID == pid, let tid = activeTrackID,
           let t = projects[i].tracks.first(where: { $0.id == tid }) {
            n.trackName = t.name
            n.elapsed = t.total
            n.attempt = t.attemptNumber
        }
        projects[i].notes.append(n)
        draftText[pid] = ""
        draftImages[pid] = []
        save()
    }

    func deleteNote(_ pid: UUID, _ nid: UUID) {
        guard let i = index(of: pid), let n = projects[i].notes.first(where: { $0.id == nid }) else { return }
        for img in n.images { try? FileManager.default.removeItem(at: imageURL(img)) }
        projects[i].notes.removeAll { $0.id == nid }
        save()
    }

    /// Interactive screen-area capture. May ask for Screen Recording permission the first time.
    func captureScreen(_ pid: UUID) {
        let name = UUID().uuidString + ".png"
        let path = imageURL(name).path
        DispatchQueue.global().async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            p.arguments = ["-i", "-x", path]
            try? p.run()
            p.waitUntilExit()
            DispatchQueue.main.async {
                if FileManager.default.fileExists(atPath: path) {
                    self.addDraftImage(pid, name)
                }
            }
        }
    }

    func pasteImage(_ pid: UUID) {
        guard let img = NSPasteboard.general.readObjects(forClasses: [NSImage.self])?.first as? NSImage,
              let name = saveImage(img) else { NSSound.beep(); return }
        addDraftImage(pid, name)
    }

    func attachFile(_ pid: UUID) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            if let img = NSImage(contentsOf: url), let name = saveImage(img) { addDraftImage(pid, name) }
        }
    }

    // MARK: Export

    func exportCSV(_ pid: UUID) {
        guard let p = project(pid) else { return }
        let iso = ISO8601DateFormatter()
        let pn = csvEscape(p.name)
        // Columns: type,project,run,phase,app,category,seconds,time,date,text
        var rows = ["type,project,run,phase,app,category,seconds,time,date,text"]
        func row(_ c: [String]) { rows.append(c.joined(separator: ",")) }

        let warnings = integrityWarnings
        row(["integrity_status", pn, "", "", "", "", "", "", "",
             csvEscape(warnings.isEmpty ? "verified" : "MODIFIED OUTSIDE THE APP")])
        for e in integrityEvents {
            row(["integrity_event", pn, "", "", "", "", "", "", iso.string(from: e.date), csvEscape("\(e.kind): \(e.detail)")])
        }

        func emit(_ label: String, tracks: [Track], apps: [TrackedApp], notes: [Note]) {
            for t in tracks {
                let tn = csvEscape(t.name)
                for a in apps where t.counts(a.bundleID, among: apps) {
                    let s = t.seconds[a.bundleID] ?? 0
                    row(["time", pn, label, tn, csvEscape(a.name), t.kind(of: a.bundleID).label, String(Int(s)), fmt(s), "", ""])
                }
                row(["total_tools", pn, label, tn, "", AppKind.tool.label, String(Int(t.time(of: .tool))), fmt(t.time(of: .tool)), "", ""])
                row(["total_utilities", pn, label, tn, "", AppKind.utility.label, String(Int(t.time(of: .utility))), fmt(t.time(of: .utility)), "", ""])
                row(["total", pn, label, tn, "", "", String(Int(t.total)), fmt(t.total), "", ""])
                if let added = t.addedAt {
                    row(["phase_added", pn, label, tn, "", "", "", "", iso.string(from: added),
                         csvEscape("added during the task; no time before this moment")])
                }
                for at in t.attempts ?? [] {
                    for a in apps where t.counts(a.bundleID, among: apps) {
                        let s = at.seconds[a.bundleID] ?? 0
                        row(["attempt_time", pn, label, tn, csvEscape(a.name), t.kind(of: a.bundleID).label, String(Int(s)), fmt(s),
                             "", csvEscape("attempt \(at.number) * (reference only, not counted)")])
                    }
                    row(["attempt_total", pn, label, tn, "", "", String(Int(at.total)), fmt(at.total),
                         iso.string(from: at.endedAt), csvEscape("attempt \(at.number) * archived; reason: \(at.reason) (reference only, not counted)")])
                }
            }
            for (name, inc) in [("savings_tools_only", false), ("savings_with_utilities", true)] {
                for c in Project.comparisons(tracks, includeUtilities: inc) {
                    row([name, pn, label, csvEscape("\(c.name) vs \(c.base)" + (c.restarted ? " (includes restarted phase)" : "")
                                   + (c.added ? " (includes a phase added during the task)" : "")),
                         "", "", String(Int(c.saved)), fmt(abs(c.saved)), "",
                         csvEscape(String(format: "%.1f%%", c.pct))])
                }
            }
            for n in notes {
                row(["note", pn, label, csvEscape((n.trackName ?? "") + ((n.attempt ?? 1) > 1 ? " (attempt \(n.attempt!))" : "")),
                     "", "", String(Int(n.elapsed ?? 0)), fmt(n.elapsed ?? 0),
                     iso.string(from: n.date), csvEscape(n.text)])
            }
        }

        for r in p.runs {
            emit(String(r.number), tracks: r.tracks, apps: r.apps, notes: r.notes)
            row(["run_period", pn, String(r.number), "", "", "", "", "", iso.string(from: r.finishedAt),
                 csvEscape("started \(iso.string(from: r.startedAt))")])
        }
        emit("current", tracks: p.tracks, apps: p.apps, notes: p.notes)

        for e in p.auditLog {
            row(["audit_\(e.event)", pn, String(e.run), csvEscape(e.track ?? ""), "", "", "", "",
                 iso.string(from: e.date), csvEscape(e.detail ?? "")])
        }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "\(p.name).csv"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? rows.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        log(pid, "report_exported_csv", detail: url.lastPathComponent)
        save()
    }

    // MARK: Sample data (screenshots)

    private func sampleImage(_ c1: NSColor, _ c2: NSColor) -> String? {
        let img = NSImage(size: NSSize(width: 320, height: 200))
        img.lockFocus()
        NSGradient(starting: c1, ending: c2)?.draw(in: NSRect(x: 0, y: 0, width: 320, height: 200), angle: 35)
        img.unlockFocus()
        return saveImage(img)
    }

    private func loadSample(flagged: Bool) {
        let figma = TrackedApp(bundleID: "com.figma.Desktop", name: "Figma")
        let ps = TrackedApp(bundleID: "com.adobe.Photoshop", name: "Photoshop")
        let chrome = TrackedApp(bundleID: "com.google.Chrome", name: "Google Chrome")
        let aiTags: [String: AppKind] = [chrome.bundleID: .tool]

        func tracks(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> [Track] {
            [Track(name: "From scratch", seconds: [figma.bundleID: a.0, ps.bundleID: a.1, chrome.bundleID: a.2]),
             Track(name: "With AI + cleanup", seconds: [figma.bundleID: b.0, ps.bundleID: b.1, chrome.bundleID: b.2],
                   kindOverrides: aiTags)]
        }

        let ia = tracks((4380, 1260, 420), (1500, 840, 600))[1]
        var n1 = Note(text: "AI tool generated the 300x250 banner with clipped text. Had to redo the typography.",
                      trackName: ia.name, elapsed: 1320)
        n1.date = Date().addingTimeInterval(-3600)
        if let a = sampleImage(.systemIndigo, .systemPink) { n1.images = [a] }
        var n2 = Note(text: "Client asked for a green variation.", trackName: ia.name, elapsed: 2100)
        n2.date = Date().addingTimeInterval(-600)
        if let a = sampleImage(.systemTeal, .systemGreen), let b = sampleImage(.systemOrange, .systemYellow) { n2.images = [a, b] }

        let day: TimeInterval = 86_400
        let run1 = CompletedRun(number: 1, startedAt: Date().addingTimeInterval(-9 * day),
                                finishedAt: Date().addingTimeInterval(-8 * day),
                                apps: [figma, ps, chrome], tracks: tracks((4800, 1500, 300), (1700, 900, 540)),
                                notes: [Note(text: "Client sent new copy mid-task.", trackName: "From scratch", elapsed: 2400)])
        let run2 = CompletedRun(number: 2, startedAt: Date().addingTimeInterval(-4 * day),
                                finishedAt: Date().addingTimeInterval(-3 * day),
                                apps: [figma, ps, chrome], tracks: tracks((4100, 1100, 500), (1400, 700, 480)), notes: [])

        var p1 = Project(name: "Promo Kit – Banners", apps: [figma, ps, chrome], tracks: tracks((4380, 1260, 420), (1500, 840, 600)),
                         notes: [n1, n2])
        p1.lockedAt = Date().addingTimeInterval(-7200)
        p1.history = [run1, run2]
        p1.tracks[1].attempts = [Attempt(number: 1, endedAt: Date().addingTimeInterval(-10_800), reason: "Forgot to pause",
                                         seconds: [figma.bundleID: 2400, ps.bundleID: 600])]
        func entry(_ minutesAgo: Double, _ event: String, _ track: String?, _ detail: String?) -> AuditEntry {
            AuditEntry(date: Date().addingTimeInterval(-minutesAgo * 60), event: event, track: track, detail: detail, run: 3)
        }
        p1.audit = [
            entry(190, "project_locked", nil, "phases, apps and tags are frozen until the task is finished"),
            entry(190, "play", "From scratch", nil),
            entry(150, "idle_prompt_shown", "From scratch", "no keyboard or mouse input for 2 min"),
            entry(148, "idle_discount", "From scratch", "removed 00:02:20 of idle time"),
            entry(148, "pause", "From scratch", "idle prompt"),
            entry(120, "resume", "From scratch", nil),
            entry(60, "stop", "From scratch", nil),
            entry(58, "play", "With AI + cleanup", nil),
            entry(30, "pause", "With AI + cleanup", "manual"),
            entry(28, "phase_restarted", "With AI + cleanup", "attempt 1 archived at 00:50:00; reason: Forgot to pause"),
            entry(27, "play", "With AI + cleanup", nil),
        ]
        let p2 = Project(name: "Landing Q4", apps: [figma], tracks: [Track(name: "Total time")])
        projects = [p1, p2]
        activeProjectID = p1.id
        activeTrackID = p1.tracks[1].id
        isRunning = true
        draftText[p1.id] = ""
        idleDiscount = 140
        deletions = [DeletionRecord(date: Date().addingTimeInterval(-2 * day), projectName: "Old banner test", totalSeconds: 5400, runs: 0)]
        if flagged {
            integrityEvents = [IntegrityEvent(date: Date().addingTimeInterval(-3600), kind: "modified",
                                              detail: "Signature mismatch: the data file was changed outside TimeStamp.")]
        }
    }
}

// MARK: - Navigation

enum Screen: Equatable {
    case list
    case form(UUID?)
    case detail(UUID)
    case settings
}

enum DetailTab: String, CaseIterable, Identifiable {
    case time = "Time"
    case notes = "Notes"
    case history = "History"
    var id: String { rawValue }
}

// MARK: - Views

struct IntegrityBanner: View {
    let event: IntegrityEvent
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text("Data file was modified outside TimeStamp (\(shortDateFormatter.string(from: event.date))). Exports are flagged.")
                .font(.caption).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(Color.orange.opacity(0.15))
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @State private var screen: Screen
    private let initialTab: DetailTab
    private let finishConfirm: Bool
    private let deleteConfirm: Bool
    private let restartTrackID: UUID?
    private let openPhaseIndex: Int?

    init(initial: Screen = .list, tab: DetailTab = .time, finishConfirm: Bool = false,
         deleteConfirm: Bool = false, restartTrackID: UUID? = nil, openPhaseIndex: Int? = nil) {
        _screen = State(initialValue: initial)
        initialTab = tab
        self.finishConfirm = finishConfirm
        self.deleteConfirm = deleteConfirm
        self.restartTrackID = restartTrackID
        self.openPhaseIndex = openPhaseIndex
    }

    /// The list and form screens follow the new design (no footer: the gear lives in the header).
    private var showsFooter: Bool {
        switch screen {
        case .detail, .settings: return true
        case .list, .form: return false
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if let w = store.integrityWarnings.last { IntegrityBanner(event: w) }
            Group {
                switch screen {
                case .list: ListView(screen: $screen)
                case .form(let id): FormView(projectID: id, screen: $screen, showDelete: deleteConfirm, openPhaseIndex: openPhaseIndex).id(id)
                case .detail(let id): DetailView(id: id, screen: $screen, tab: initialTab, finishConfirm: finishConfirm,
                                       restartTrackID: restartTrackID).id(id)
                case .settings: SettingsView(screen: $screen)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            if showsFooter {
                Divider()
                HStack {
                    Button { screen = .settings } label: { Image(systemName: "gearshape") }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                    Spacer()
                    Button("Quit") { store.quit() }
                        .buttonStyle(.plain).font(.caption).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
            }
        }
        .frame(width: 340, height: 520)
        .background(DS.bg)
        .onAppear {
            if !store.isPreview, screen == .list, let id = store.activeProjectID { screen = .detail(id) }
        }
    }
}

struct DeleteConfirmView: View {
    let project: Project
    let onCancel: () -> Void
    let onDelete: () -> Void
    @State private var typed = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button(action: onCancel) { Image(systemName: "chevron.left") }.buttonStyle(.plain)
                Text("Delete project").font(.headline)
            }
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "trash.fill").foregroundStyle(.red)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Delete \"\(project.name)\"?").fontWeight(.semibold)
                    Text("This permanently removes the counters, notes, screenshots and the \(project.runs.count) finished \(project.runs.count == 1 ? "task" : "tasks") in History. It can't be undone. The deletion itself is logged.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Text("Type the project name to confirm").font(.caption).foregroundStyle(.secondary)
            TextField(project.name, text: $typed).textFieldStyle(.roundedBorder)
            HStack {
                Button("Cancel", action: onCancel)
                Spacer()
                Button("Delete forever", role: .destructive, action: onDelete)
                    .disabled(typed != project.name)
            }
            Spacer()
        }
        .padding(12)
    }
}

struct DetailView: View {
    @EnvironmentObject var store: Store
    let id: UUID
    @Binding var screen: Screen
    @State var tab: DetailTab
    let finishConfirm: Bool
    let restartTrackID: UUID?

    init(id: UUID, screen: Binding<Screen>, tab: DetailTab, finishConfirm: Bool = false, restartTrackID: UUID? = nil) {
        self.id = id
        _screen = screen
        _tab = State(initialValue: tab)
        self.finishConfirm = finishConfirm
        self.restartTrackID = restartTrackID
    }

    var body: some View {
        if let p = store.project(id) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Button { screen = .list } label: { Image(systemName: "chevron.left") }
                        .buttonStyle(.plain)
                    Text(p.name).font(.headline).lineLimit(1)
                    if p.isLocked {
                        Image(systemName: "lock.fill").font(.caption).foregroundStyle(.secondary)
                            .help("Phases, apps and tags are locked until you finish the task")
                    }
                    Spacer()
                    Menu {
                        Button("Export PDF report…") { store.exportPDF(id) }
                        Button("Export CSV data…") { store.exportCSV(id) }
                    } label: { Image(systemName: "square.and.arrow.up") }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                        .help("Export")
                    Button { screen = .form(id) } label: { Image(systemName: "pencil") }
                        .buttonStyle(.plain).help("Edit project")
                }
                Picker("", selection: $tab) {
                    ForEach(DetailTab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()

                switch tab {
                case .time: TimeTab(project: p, confirmFinish: finishConfirm, restartTrackID: restartTrackID)
                case .notes: NotesTab(project: p)
                case .history: HistoryTab(project: p)
                }
            }
            .padding(12)
        } else {
            Text("Project not found").padding().onAppear { screen = .list }
        }
    }
}

struct TimeTab: View {
    @EnvironmentObject var store: Store
    let project: Project
    @State private var confirmFinish: Bool
    @State private var restartTrack: UUID?
    @State private var reason = ""

    init(project: Project, confirmFinish: Bool = false, restartTrackID: UUID? = nil) {
        self.project = project
        _confirmFinish = State(initialValue: confirmFinish)
        _restartTrack = State(initialValue: restartTrackID)
    }

    var body: some View {
        VStack(spacing: 8) {
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(project.tracks) { t in
                        TrackCard(project: project, track: t) {
                            restartTrack = t.id
                            reason = ""
                            confirmFinish = false
                        }
                    }
                    if project.tracks.count >= 2 { ComparisonCard(project: project) }
                }
            }
            finishSection   // pinned below the scroll area so it is always visible
        }
    }

    @ViewBuilder
    private var finishSection: some View {
        let hasTime = project.tracks.contains { $0.total > 0 }
        if let rid = restartTrack, let t = project.tracks.first(where: { $0.id == rid }) {
            restartPanel(t)
        } else if confirmFinish {
            VStack(alignment: .leading, spacing: 8) {
                Text("Finish this task?").fontWeight(.semibold)
                Text("The results are saved to History and the counters and notes start over. Phases and tags unlock for the next task.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Cancel") { confirmFinish = false }
                    Spacer()
                    Button("Finish task") { store.finishTask(project.id); confirmFinish = false }
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
        } else {
            Button { confirmFinish = true } label: {
                Label("Finish task…", systemImage: "checkmark.circle").frame(maxWidth: .infinity)
            }
            .disabled(!hasTime)
        }
    }
}

extension TimeTab {
    @ViewBuilder
    func restartPanel(_ t: Track) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Restart \"\(t.name)\"?").fontWeight(.semibold)
            Text("Attempt 1 (\(fmt(t.total))) is saved and stays visible in reports, flagged as restarted. A phase can be restarted only once per task, so attempt 2 is final.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Picker("Reason", selection: $reason) {
                Text("Choose a reason…").tag("")
                ForEach(Store.restartReasons, id: \.self) { Text($0).tag($0) }
            }
            HStack {
                Button("Cancel") { restartTrack = nil }
                Spacer()
                Button("Restart phase") {
                    store.restartPhase(project.id, t.id, reason: reason)
                    restartTrack = nil
                }
                .buttonStyle(.borderedProminent)
                .disabled(reason.isEmpty)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct TrackCard: View {
    @EnvironmentObject var store: Store
    let project: Project
    let track: Track
    var onRestart: () -> Void = {}

    var body: some View {
        let active = store.isActive(project.id, track.id)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(track.name).fontWeight(.semibold).lineLimit(1)
                if active {
                    Circle().fill(store.isRunning ? .red : .orange).frame(width: 7, height: 7)
                    Text(store.isRunning ? "Recording" : "Paused").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if !active {
                    Button { store.start(project.id, track.id) } label: { Image(systemName: "play.fill") }
                        .buttonStyle(.borderedProminent).controlSize(.small)
                } else {
                    if store.isRunning {
                        Button { store.pause() } label: { Image(systemName: "pause.fill") }
                            .controlSize(.small)
                    } else {
                        Button { store.resume() } label: { Image(systemName: "play.fill") }
                            .buttonStyle(.borderedProminent).controlSize(.small)
                    }
                    Button { store.stop() } label: { Image(systemName: "stop.fill") }
                        .controlSize(.small)
                }
                if track.canRestart {
                    Button(action: onRestart) { Image(systemName: "arrow.counterclockwise") }
                        .controlSize(.small).help("Restart this phase (allowed once per task)")
                }
            }
            if let prev = track.attempts?.first {
                Text("Attempt \(track.attemptNumber) of \(Track.maxAttempts) · attempt 1 was \(fmt(prev.total)) (\(prev.reason))")
                    .font(.caption2).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            if let added = track.addedAt {
                Text("Added during the task · \(noteDateFormatter.string(from: added))")
                    .font(.caption2).foregroundStyle(.orange)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(fmt(track.counted(includeUtilities: project.includesUtilities)))
                    .font(.system(size: 26, weight: .semibold, design: .monospaced))
                Text(project.includesUtilities ? "tools + utilities" : "tools only")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                Text("Tools \(fmt(track.time(of: .tool)))")
                Text("Utilities \(fmt(track.time(of: .utility)))")
            }
            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            Divider()
            ForEach(project.apps(for: track)) { app in
                HStack(spacing: 6) {
                    Text(app.name)
                    let k = track.kind(of: app.bundleID)
                    Text(k.short).font(.caption2).padding(.horizontal, 5)
                        .background((k == .tool ? Color.blue : Color.gray).opacity(0.2), in: Capsule())
                    Spacer()
                    Text(fmt(track.seconds[app.bundleID] ?? 0)).monospacedDigit()
                }
                .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(active ? 0.7 : 0.4), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(active ? Color.accentColor.opacity(0.6) : .clear, lineWidth: 1))
    }
}

struct ComparisonCard: View {
    @EnvironmentObject var store: Store
    let project: Project

    var body: some View {
        let base = project.tracks[0]
        let inc = project.includesUtilities
        let baseTime = base.counted(includeUtilities: inc)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Comparison").fontWeight(.semibold)
                Spacer()
                Toggle("Include utilities", isOn: Binding(
                    get: { project.includesUtilities },
                    set: { store.setIncludeUtilities(project.id, $0) }))
                    .toggleStyle(.switch).controlSize(.mini).font(.caption)
            }
            if baseTime <= 0 {
                Text("Log time in \"\(base.name)\" to compare.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(project.tracks.dropFirst()) { t in
                let tTime = t.counted(includeUtilities: inc)
                if baseTime > 0 && tTime > 0 {
                    let saved = baseTime - tTime
                    let pct = abs(saved) / baseTime * 100
                    HStack(alignment: .firstTextBaseline) {
                        Image(systemName: saved >= 0 ? "arrow.down.right.circle.fill" : "arrow.up.right.circle.fill")
                            .foregroundStyle(saved >= 0 ? .green : .orange)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(t.name) vs \(base.name)" + (base.attempts != nil || t.attempts != nil ? " · includes restarted phase" : "")
                                 + (base.addedAt != nil || t.addedAt != nil ? " · includes a phase added during the task" : ""))
                                .font(.caption).foregroundStyle(.secondary)
                            Text(saved >= 0 ? "Saved \(fmtShort(saved)) (\(Int(pct.rounded()))%)"
                                            : "\(fmtShort(-saved)) longer (\(Int(pct.rounded()))%)")
                                .fontWeight(.medium)
                        }
                    }
                } else if baseTime > 0 {
                    Text("\(t.name): no time logged").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct HistoryTab: View {
    let project: Project

    var body: some View {
        let inc = project.includesUtilities
        if project.runs.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "clock.arrow.circlepath").font(.system(size: 28)).foregroundStyle(.tertiary)
                Text("No finished tasks yet").fontWeight(.medium)
                Text("When you finish a task, its results are saved here and the counters start over.")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity).padding(.top, 50)
            Spacer()
        } else {
            let firsts = project.runs.compactMap { Project.comparisons($0.tracks, includeUtilities: inc).first }
            ScrollView {
                VStack(spacing: 8) {
                    if firsts.count >= 2 {
                        let avgSaved = firsts.map(\.saved).reduce(0, +) / Double(firsts.count)
                        let avgPct = firsts.map(\.pct).reduce(0, +) / Double(firsts.count)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Average over \(firsts.count) tasks").font(.caption).foregroundStyle(.secondary)
                            Text(avgSaved >= 0 ? "Saved \(fmtShort(avgSaved)) (\(Int(avgPct.rounded()))%)"
                                               : "\(fmtShort(-avgSaved)) longer (\(Int((-avgPct).rounded()))%)")
                                .fontWeight(.semibold)
                            Text(inc ? "tools + utilities" : "tools only").font(.caption2).foregroundStyle(.secondary)
                            if project.runs.contains(where: { $0.tracks.contains { $0.attempts != nil } }) {
                                Text("includes restarted phases").font(.caption2).foregroundStyle(.orange)
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                    }
                    ForEach(project.runs.reversed()) { r in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Task #\(r.number)").fontWeight(.semibold)
                                Spacer()
                                Text(shortDateFormatter.string(from: r.finishedAt)).font(.caption).foregroundStyle(.secondary)
                            }
                            ForEach(r.tracks) { t in
                                HStack {
                                    Text(t.name).font(.callout)
                                    Spacer()
                                    Text(fmt(t.counted(includeUtilities: inc))).monospacedDigit().font(.callout)
                                }
                            }
                            ForEach(Array(Project.comparisons(r.tracks, includeUtilities: inc).enumerated()), id: \.offset) { _, c in
                                Text(c.saved >= 0 ? "\(c.name): saved \(fmtShort(c.saved)) (\(Int(c.pct.rounded()))%)"
                                                  : "\(c.name): \(fmtShort(-c.saved)) longer (\(Int((-c.pct).rounded()))%)")
                                    .font(.caption).foregroundStyle(c.saved >= 0 ? .green : .orange)
                            }
                            ForEach(r.tracks.filter { $0.attempts != nil }) { t in
                                Text("\(t.name) was restarted once (\(t.attempts?.first?.reason ?? ""))")
                                    .font(.caption2).foregroundStyle(.orange)
                            }
                            ForEach(r.tracks.filter { $0.addedAt != nil }) { t in
                                Text("\(t.name) was added during the task")
                                    .font(.caption2).foregroundStyle(.orange)
                            }
                            Text("\(r.notes.count) \(r.notes.count == 1 ? "note" : "notes")")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
    }
}

struct Thumb: View {
    @EnvironmentObject var store: Store
    let name: String
    let size: CGFloat
    var onRemove: (() -> Void)? = nil

    var body: some View {
        let url = store.imageURL(name)
        if let img = NSImage(contentsOf: url) {
            Image(nsImage: img)
                .resizable().scaledToFill()
                .frame(width: size, height: size).clipped()
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(alignment: .topTrailing) {
                    if let onRemove {
                        Button(action: onRemove) { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).foregroundStyle(.white, .black.opacity(0.6)).padding(2)
                    }
                }
                .onTapGesture { NSWorkspace.shared.open(url) }
        }
    }
}

struct NotesTab: View {
    @EnvironmentObject var store: Store
    let project: Project

    var body: some View {
        let pid = project.id
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                TextField("What happened? (timestamped note)", text: Binding(
                    get: { store.draftText[pid] ?? "" },
                    set: { store.draftText[pid] = $0 }), axis: .vertical)
                    .lineLimit(2...4)
                    .textFieldStyle(.roundedBorder)
                if let imgs = store.draftImages[pid], !imgs.isEmpty {
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(imgs, id: \.self) { n in
                                Thumb(name: n, size: 52) { store.removeDraftImage(pid, n) }
                            }
                        }
                    }
                }
                HStack(spacing: 10) {
                    Button { store.captureScreen(pid) } label: { Image(systemName: "camera.viewfinder") }
                        .help("Capture screen area")
                    Button { store.pasteImage(pid) } label: { Image(systemName: "doc.on.clipboard") }
                        .help("Paste image from clipboard")
                    Button { store.attachFile(pid) } label: { Image(systemName: "paperclip") }
                        .help("Attach image")
                    Spacer()
                    Button("Add note") { store.addNote(pid) }
                        .buttonStyle(.borderedProminent)
                        .disabled((store.draftText[pid] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                  && (store.draftImages[pid] ?? []).isEmpty)
                }
                .controlSize(.small)
            }

            if project.notes.isEmpty {
                Text("No notes yet.").font(.caption).foregroundStyle(.secondary).padding(.top, 8)
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(project.notes.reversed()) { n in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(noteDateFormatter.string(from: n.date)).font(.caption).foregroundStyle(.secondary)
                                    Spacer()
                                    Button { store.deleteNote(pid, n.id) } label: { Image(systemName: "trash") }
                                        .buttonStyle(.plain).foregroundStyle(.tertiary)
                                }
                                if let tn = n.trackName {
                                    Text("\(tn)\((n.attempt ?? 1) > 1 ? " (attempt \(n.attempt!))" : "") · \(fmt(n.elapsed ?? 0))")
                                        .font(.caption2).foregroundStyle(.secondary)
                                }
                                if !n.text.isEmpty { Text(n.text).font(.callout) }
                                if !n.images.isEmpty {
                                    HStack { ForEach(n.images, id: \.self) { Thumb(name: $0, size: 60) } }
                                }
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @Binding var screen: Screen

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { screen = .list } label: { Image(systemName: "chevron.left") }.buttonStyle(.plain)
                Text("Settings").font(.headline)
            }
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Warn me when I'm idle", isOn: $store.idleEnabled)
                Picker("Warn after", selection: $store.idleMinutes) {
                    ForEach([1, 2, 3, 5], id: \.self) { Text("\($0) min").tag($0) }
                }
                .disabled(!store.idleEnabled)
                Text("After the chosen time without mouse or keyboard activity, TimeStamp asks whether to pause and discount the idle time.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(10)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 6) {
                Text("Data integrity").fontWeight(.medium)
                if store.integrityWarnings.isEmpty {
                    Label("Verified: the data file signature is valid.", systemImage: "checkmark.seal.fill")
                        .font(.caption).foregroundStyle(.green)
                } else {
                    Label("Modified outside TimeStamp", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(.orange)
                    ForEach(store.integrityWarnings.suffix(2)) { e in
                        Text("\(shortDateFormatter.string(from: e.date)): \(e.detail)")
                            .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                if !store.deletions.isEmpty {
                    Text("Deleted projects").font(.caption).foregroundStyle(.secondary).padding(.top, 4)
                    ForEach(store.deletions.suffix(3)) { d in
                        Text("\(d.projectName) · \(shortDateFormatter.string(from: d.date)) · \(fmtShort(d.totalSeconds))")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 8) {
                Text("Data").fontWeight(.medium)
                Text("Projects, notes and images are stored on this Mac.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Show folder in Finder") { NSWorkspace.shared.activateFileViewerSelecting([store.dataDir]) }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
            Spacer()
        }
        .padding(12)
    }
}

struct IdlePromptView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "moon.zzz.fill").font(.title2).foregroundStyle(.indigo)
                Text("Still there?").font(.headline)
            }
            Text("No activity for a few minutes. The \"\(store.activeTrackName)\" counter is still running.")
                .font(.callout).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Keep counting") { store.idleContinue() }
                Spacer()
                Button("Pause and discount \(fmtShort(store.idleDiscount))") { store.idlePause() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(16)
        .frame(width: 380)
    }
}

// MARK: - Screenshot mode (renders a PNG of each screen for Figma)

@MainActor
enum ScreenshotRenderer {
    static func run(_ dir: String) {
        let out = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let full = Store(preview: true)
        let empty = Store(preview: true, empty: true)
        let flagged = Store(preview: true, flagged: true)
        let pid = full.projects[0].id

        let shots: [(String, Store, AnyView)] = [
            ("01-empty-list", empty, AnyView(RootView())),
            ("02-project-list", full, AnyView(RootView())),
            ("03-new-project", full, AnyView(RootView(initial: .form(nil)))),
            ("04-project-time", full, AnyView(RootView(initial: .detail(pid), tab: .time))),
            ("05-project-notes", full, AnyView(RootView(initial: .detail(pid), tab: .notes))),
            ("06-settings", full, AnyView(RootView(initial: .settings))),
            ("07-idle-prompt", full, AnyView(IdlePromptView())),
            ("08-project-history", full, AnyView(RootView(initial: .detail(pid), tab: .history))),
            ("09-edit-project-locked", full, AnyView(RootView(initial: .form(pid)))),
            ("10-delete-confirm", full, AnyView(RootView(initial: .form(pid), deleteConfirm: true))),
            ("11-finish-task-confirm", full, AnyView(RootView(initial: .detail(pid), tab: .time, finishConfirm: true))),
            ("12-integrity-warning", flagged, AnyView(RootView())),
            ("15-app-drawer-chooser", full, AnyView(DrawerPreview())),
            ("16-new-project-phase-completed", full, AnyView(RootView(initial: .form(nil)))),
            ("17-edit-project-add-phase", full, AnyView(RootView(initial: .form(pid)))),
            ("14-edit-project-add-app", full, AnyView(RootView(initial: .form(pid), openPhaseIndex: 0))),
            ("13-restart-phase-confirm", full, AnyView(RootView(initial: .detail(pid), tab: .time,
                                                               restartTrackID: full.projects[0].tracks[0].id))),
        ]
        for (name, store, view) in shots {
            PreviewFlags.chooserOpen = name.hasPrefix("15-")
            PreviewFlags.afterDone = name.hasPrefix("16-")
            PreviewFlags.addPhase = name.hasPrefix("17-")
            for dark in [false, true] {
                NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                let host = NSHostingView(rootView: AnyView(view.environmentObject(store)))
                let size = host.fittingSize
                host.frame = NSRect(origin: .zero, size: size)
                let win = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
                win.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                win.contentView = host
                host.layoutSubtreeIfNeeded()
                RunLoop.current.run(until: Date().addingTimeInterval(0.25))
                guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
                host.cacheDisplay(in: host.bounds, to: rep)
                if let png = rep.representation(using: .png, properties: [:]) {
                    try? png.write(to: out.appendingPathComponent("\(name)\(dark ? "-dark" : "").png"))
                }
                if !dark { print("\(name): \(Int(size.width)) x \(Int(size.height))") }
            }
        }
    }
}

// MARK: - Self test (run with --selftest and TIMESTAMP_DATA_DIR set)

@MainActor
enum SelfTest {
    static func run() {
        let s = Store()
        let apps = [TrackedApp(bundleID: "a.b", name: "A")]
        let id = s.add(name: "T", drafts: [TrackDraft(name: "One", apps: apps), TrackDraft(name: "Two", apps: apps)])
        let tid0 = s.projects[0].tracks[0].id
        print("locked before play:", s.projects[0].isLocked)
        s.start(id, tid0); s.pause(); s.resume(); s.pause(reason: "test")
        print("locked after play:", s.projects[0].isLocked)
        s.update(id, name: "T2", drafts: [TrackDraft(name: "Zed")])
        let p = s.projects[0]
        print("rename ok:", p.name == "T2", "| phases kept:", p.tracks.map(\.name), "| apps kept:", p.apps.count)
        s.projects[0].tracks[0].seconds["a.b"] = 100
        s.projects[0].tracks[1].seconds["a.b"] = 40
        // Restart rules: only a listed reason, only once per phase.
        s.restartPhase(id, tid0, reason: "I want a better time")
        print("restart with unlisted reason refused:", s.projects[0].tracks[0].attempts == nil)
        s.restartPhase(id, tid0, reason: "Forgot to pause")
        let r1 = s.projects[0].tracks[0]
        print("restart 1 -> attempts:", r1.attempts?.count ?? 0, "| archived:", r1.attempts?.first?.total ?? -1,
              "| counter now:", r1.total, "| attempt #", r1.attemptNumber, "| can restart again:", r1.canRestart)
        s.projects[0].tracks[0].seconds["a.b"] = 70
        s.restartPhase(id, tid0, reason: "Technical problem")
        let r2 = s.projects[0].tracks[0]
        print("restart 2 refused:", r2.attempts?.count == 1 && r2.total == 70)
        s.finishTask(id)
        let q = s.projects[0]
        print("history runs:", q.runs.count, "| counters now:", q.tracks.map(\.total),
              "| run 1 totals:", q.runs.first?.tracks.map(\.total) ?? [], "| locked after finish:", q.isLocked)
        print("audit:", q.auditLog.map { "\($0.event)#\($0.run)" }.joined(separator: " "))
        // Per-phase apps: a phase only counts the apps chosen for it.
        let figma = TrackedApp(bundleID: "fig.ma", name: "Figma")
        let chrome = TrackedApp(bundleID: "chro.me", name: "Chrome")
        let id2 = s.add(name: "P2", drafts: [
            TrackDraft(name: "Manual", apps: [figma, chrome], kinds: ["fig.ma": .tool, "chro.me": .utility]),
            TrackDraft(name: "AI", apps: [figma], kinds: ["fig.ma": .tool]),
        ])
        if let p2 = s.project(id2) {
            let manual = p2.tracks[0], ai = p2.tracks[1]
            print("project apps (union):", p2.apps.map(\.name),
                  "| manual apps:", p2.apps(for: manual).map(\.name), "| ai apps:", p2.apps(for: ai).map(\.name))
            print("chrome counts in manual:", manual.counts("chro.me", among: p2.apps),
                  "| in ai:", ai.counts("chro.me", among: p2.apps),
                  "| chrome kind in manual:", manual.kind(of: "chro.me").label)
        }
        // Locked project: only renaming and adding apps is accepted.
        let appA = TrackedApp(bundleID: "a.a", name: "A")
        let appB = TrackedApp(bundleID: "b.b", name: "B")
        let id3 = s.add(name: "Lock", drafts: [TrackDraft(name: "One", apps: [appA], kinds: ["a.a": .tool])])
        if let t3 = s.project(id3)?.tracks.first {
            s.start(id3, t3.id); s.pause(reason: "test")
            s.update(id3, name: "Lock2", drafts: [TrackDraft(existingID: t3.id, name: "HACKED", apps: [appB],
                                                             kinds: ["b.b": .utility, "a.a": .utility])])
            if let p3 = s.project(id3) {
                let t = p3.tracks[0]
                print("locked update -> name:", p3.name, "| phase name kept:", t.name == "One",
                      "| A still there:", t.counts("a.a", among: p3.apps), "| A tag unchanged:", t.kind(of: "a.a").label,
                      "| B added:", t.counts("b.b", among: p3.apps), "as", t.kind(of: "b.b").label)
                print("audit has app_added:", p3.auditLog.contains { $0.event == "app_added" })
            }
        }
        let installedApps = InstalledApps.scan()
        print("installed apps scanned:", installedApps.count)
        print("tool suggestions:", Suggestions.suggested(.tool, installed: installedApps).map(\.name))
        print("utility suggestions:", Suggestions.suggested(.utility, installed: installedApps).map(\.name))
        // Adding a phase to a locked project (add-only, max 4)
        if let t3 = s.project(id3)?.tracks.first {
            let appC = TrackedApp(bundleID: "c.c", name: "C")
            s.update(id3, name: "Lock2", drafts: [
                TrackDraft(existingID: t3.id, name: "RENAMED", apps: [appA], kinds: ["a.a": .tool]),
                TrackDraft(name: "Late phase", apps: [appC], kinds: ["c.c": .tool]),
            ])
            if let p = s.project(id3) {
                let late = p.tracks.last!
                print("phases after add:", p.tracks.map(\.name), "| first kept:", p.tracks[0].name == "One",
                      "| late marked:", late.addedAt != nil, "| late counts C:", late.counts("c.c", among: p.apps),
                      "| late counts A:", late.counts("a.a", among: p.apps),
                      "| first counts C:", p.tracks[0].counts("c.c", among: p.apps))
                print("audit has phase_added:", p.auditLog.contains { $0.event == "phase_added" })
            }
            for n in 0..<5 {   // the limit is 4 phases
                s.update(id3, name: "Lock2", drafts: [TrackDraft(name: "Extra \(n)", apps: [appC], kinds: ["c.c": .tool])])
            }
            print("phase count after trying to add 5 more:", s.project(id3)?.tracks.count ?? -1)
        }
        s.delete(id3)
        s.delete(id2)
        s.delete(id)
        print("projects:", s.projects.count, "| deletion log:", s.deletions.map { "\($0.projectName) \(Int($0.totalSeconds))s" })
    }
}

// MARK: - App

@main
struct TimeStampApp: App {
    // In screenshot / self-test mode the real data is never touched.
    @StateObject private var store = Store(
        preview: CommandLine.arguments.contains("--screenshots") || CommandLine.arguments.contains("--selftest")
            || CommandLine.arguments.contains("--report-sample"),
        empty: true)

    init() {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--report-sample"), args.count > i + 1 {
            let dir = args[i + 1]
            DispatchQueue.main.async {
                ReportSample.run(dir)
                exit(0)
            }
        }
        if args.contains("--selftest") {
            DispatchQueue.main.async {
                SelfTest.run()
                exit(0)
            }
        }
        if let i = args.firstIndex(of: "--screenshots"), args.count > i + 1 {
            let dir = args[i + 1]
            DispatchQueue.main.async {
                ScreenshotRenderer.run(dir)
                exit(0)
            }
        }
    }

    var body: some Scene {
        MenuBarExtra {
            RootView().environmentObject(store)
        } label: {
            // Icon only: the counter never sits on screen, it only shows when you click the icon.
            Image(systemName: store.isRunning ? "record.circle.fill" : "timer")
        }
        .menuBarExtraStyle(.window)
    }
}
