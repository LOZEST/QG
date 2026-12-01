// QGWidgets.swift — l'extension de widgets (cible Widget Extension)
// Remplace le contenu du fichier généré par Xcode dans le dossier de l'extension
// (et supprime les autres fichiers générés de l'extension : …Bundle, …LiveActivity, AppIntent…).

import WidgetKit
import SwiftUI
import AppIntents
import AppKit

// MARK: - Bundle : la liste des widgets proposés

@main
struct QGWidgetBundle: WidgetBundle {
    var body: some Widget {
        QGTodayWidget()
        QGEventsWidget()
        QGGradesWidget()
        QGCountdownWidget()
        QGGoalsWidget()
        QGAnkiWidget()
        QGFocusWidget()
    }
}

// MARK: - Données + rafraîchissement

struct QGEntry: TimelineEntry {
    let date: Date
    let data: QGData
    let error: String?
    var loggedIn: Bool { QGStore.isLoggedIn }
}

struct QGProvider: TimelineProvider {
    func placeholder(in context: Context) -> QGEntry {
        QGEntry(date: .now, data: .sample, error: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (QGEntry) -> Void) {
        if context.isPreview && !QGStore.isLoggedIn {
            completion(QGEntry(date: .now, data: .sample, error: nil)); return
        }
        completion(QGEntry(date: .now, data: QGData.cached() ?? .sample, error: nil))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QGEntry>) -> Void) {
        Task {
            var entry: QGEntry
            do {
                let d = try await QGAPI.refresh()
                entry = QGEntry(date: .now, data: d, error: nil)
            } catch {
                entry = QGEntry(date: .now, data: QGData.cached() ?? .empty, error: error.localizedDescription)
            }
            // Rafraîchit toutes les 15 min (5 min si un chrono tourne), à la fin du chrono, et juste après minuit.
            var next = Date().addingTimeInterval((entry.data.focusEnd != nil ? 5 : 15) * 60)
            let midnight = Calendar.current.startOfDay(for: Date().addingTimeInterval(86_400)).addingTimeInterval(30)
            next = min(next, midnight)
            if let end = entry.data.focusEnd { next = min(next, end.addingTimeInterval(2)) }
            completion(Timeline(entries: [entry], policy: .after(next)))
        }
    }
}

// MARK: - Action interactive : cocher une tâche depuis le widget

struct ToggleTodoIntent: AppIntent {
    static let title: LocalizedStringResource = "Cocher une tâche"
    static let isDiscoverable = false

    @Parameter(title: "ID") var todoID: String

    init() {}
    init(todoID: String) { self.todoID = todoID }

    func perform() async throws -> some IntentResult {
        try await QGAPI.toggleTodo(id: todoID)
        return .result()
    }
}

// MARK: - Petits éléments de style (sobre)

private let accent = Color(red: 0.24, green: 0.36, blue: 0.55)

private struct Header: View {
    let title: String
    var trailing: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            if let trailing {
                Text(trailing).font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
            }
        }
    }
}

private struct NotLoggedIn: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "person.crop.circle.badge.questionmark").font(.title2)
            Text("Ouvre QG Prépa › Réglages (⌘,) pour connecter les widgets")
                .font(.caption).multilineTextAlignment(.center)
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct Empty: View {
    let text: String
    var body: some View {
        Text(text).font(.callout).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private func maxRows(_ family: WidgetFamily, small: Int, medium: Int, large: Int) -> Int {
    switch family {
    case .systemSmall: return small
    case .systemMedium: return medium
    default: return large
    }
}

private func fmt(_ v: Double) -> String { String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",") }

// MARK: - 1. Aujourd'hui (tâches cochables)

struct QGTodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QGToday", provider: QGProvider()) { entry in
            TodayView(entry: entry).containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("À faire")
        .description("Tes tâches de la prépa, à cocher directement.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct TodayView: View {
    let entry: QGEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        if !entry.loggedIn { NotLoggedIn() } else {
            let todos = entry.data.openTodos
            let shown = Array(todos.prefix(maxRows(family, small: 4, medium: 4, large: 11)))
            VStack(alignment: .leading, spacing: 7) {
                Header(title: "À faire", trailing: todos.isEmpty ? nil : "\(todos.count)")
                if shown.isEmpty {
                    Empty(text: "Rien à faire 🎉")
                } else {
                    ForEach(shown) { todo in
                        Button(intent: ToggleTodoIntent(todoID: todo.id)) {
                            HStack(alignment: .top, spacing: 7) {
                                Image(systemName: todo.done == true ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(todo.prio == "haute" ? .red : accent)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(todo.t ?? "").font(.system(size: 12)).lineLimit(family == .systemSmall ? 2 : 1)
                                    if family != .systemSmall, let sub = subtitle(todo) {
                                        Text(sub).font(.system(size: 10)).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func subtitle(_ t: QGTodo) -> String? {
        let parts = [t.mat, t.due.flatMap { $0.isEmpty ? nil : QGDate.relative($0) }]
            .compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

// MARK: - 2. Prochains DS / khôlles

struct QGEventsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QGEvents", provider: QGProvider()) { entry in
            EventsView(entry: entry).containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("À venir")
        .description("Prochains DS, khôlles et concours blancs.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct EventsView: View {
    let entry: QGEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        if !entry.loggedIn { NotLoggedIn() } else {
            let events = Array(entry.data.upcomingEvents.prefix(maxRows(family, small: 1, medium: 4, large: 9)))
            VStack(alignment: .leading, spacing: 8) {
                Header(title: "À venir")
                if events.isEmpty {
                    Empty(text: "Rien de prévu")
                } else if family == .systemSmall, let e = events.first {
                    Spacer(minLength: 0)
                    Text(QGDate.relative(e.date)).font(.system(size: 28, weight: .semibold)).foregroundStyle(accent)
                    Text(e.type ?? "").font(.system(size: 12, weight: .semibold))
                    Text(e.label ?? e.mat ?? "").font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                } else {
                    ForEach(events) { e in
                        HStack(spacing: 8) {
                            Text(QGDate.relative(e.date))
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(accent)
                                .frame(width: 70, alignment: .leading)
                            VStack(alignment: .leading, spacing: 1) {
                                Text([e.type, e.mat].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.system(size: 12, weight: .medium)).lineLimit(1)
                                Text(detail(e)).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func detail(_ e: QGEvent) -> String {
        let date = QGDate.parse(e.date).map { QGDate.short.string(from: $0) } ?? ""
        return [date, e.h ?? "", e.label ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

// MARK: - 3. Moyennes et objectifs de notes

struct QGGradesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QGGrades", provider: QGProvider()) { entry in
            GradesView(entry: entry).containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Moyennes")
        .description("Ta moyenne générale et par matière, avec tes objectifs.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct GradesView: View {
    let entry: QGEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        if !entry.loggedIn { NotLoggedIn() } else {
            let subjects = entry.data.subjectAverages
            VStack(alignment: .leading, spacing: 8) {
                Header(title: "Moyennes")
                if family == .systemSmall {
                    Spacer(minLength: 0)
                    Text(entry.data.overallAverage.map(fmt) ?? "–")
                        .font(.system(size: 34, weight: .semibold).monospacedDigit())
                    Text("de moyenne générale").font(.caption).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                } else {
                    HStack(alignment: .firstTextBaseline) {
                        Text(entry.data.overallAverage.map(fmt) ?? "–")
                            .font(.system(size: 22, weight: .semibold).monospacedDigit())
                        Text("générale").font(.caption).foregroundStyle(.secondary)
                    }
                    let cols = family == .systemLarge ? 1 : 2
                    let rows = Array(subjects.prefix(family == .systemLarge ? 9 : 4))
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: cols), spacing: 6) {
                        ForEach(rows) { s in SubjectRow(s: s) }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

private struct SubjectRow: View {
    let s: QGData.SubjectAvg
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(s.subject).font(.system(size: 11)).lineLimit(1)
                Spacer(minLength: 2)
                Text(fmt(s.average)).font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(s.target.map { s.average >= $0 ? Color.green : Color.orange } ?? .primary)
                if let t = s.target {
                    Text("/ \(fmt(t))").font(.system(size: 10).monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule().fill(accent).frame(width: g.size.width * min(s.average / 20, 1))
                    if let t = s.target {
                        Rectangle().fill(.primary).frame(width: 1.5)
                            .offset(x: g.size.width * min(t / 20, 1))
                    }
                }
            }
            .frame(height: 4)
        }
    }
}

// MARK: - 4. Compte à rebours (concours blanc)

struct QGCountdownWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QGCountdown", provider: QGProvider()) { entry in
            CountdownView(entry: entry).containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Compte à rebours")
        .description("Les jours restants avant le concours (réglé sur le site).")
        .supportedFamilies([.systemSmall])
    }
}

struct CountdownView: View {
    let entry: QGEntry
    var body: some View {
        if !entry.loggedIn { NotLoggedIn() } else {
            let days = QGDate.daysUntil(entry.data.set?.concours)
            VStack(alignment: .leading, spacing: 2) {
                Header(title: "Compte à rebours")
                Spacer(minLength: 0)
                Text(days.map { "\(max($0, 0))" } ?? "–")
                    .font(.system(size: 44, weight: .semibold).monospacedDigit())
                    .foregroundStyle(accent)
                Text("jours avant \(entry.data.set?.cname ?? "le concours")")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - 5. Objectifs

struct QGGoalsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QGGoals", provider: QGProvider()) { entry in
            GoalsView(entry: entry).containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Objectifs")
        .description("Tes objectifs et leur avancement.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct GoalsView: View {
    let entry: QGEntry
    @Environment(\.widgetFamily) var family
    var body: some View {
        if !entry.loggedIn { NotLoggedIn() } else {
            let goals = Array((entry.data.goals ?? []).prefix(family == .systemLarge ? 6 : 3))
            VStack(alignment: .leading, spacing: 9) {
                Header(title: "Objectifs")
                if goals.isEmpty { Empty(text: "Aucun objectif") }
                ForEach(goals) { g in
                    let steps = g.steps ?? []
                    let done = steps.filter { $0.d == true }.count
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(g.t ?? "").font(.system(size: 12, weight: .medium)).lineLimit(1)
                            Spacer(minLength: 4)
                            if !steps.isEmpty {
                                Text("\(done)/\(steps.count)").font(.system(size: 10).monospacedDigit()).foregroundStyle(.secondary)
                            }
                        }
                        if !steps.isEmpty {
                            ProgressView(value: Double(done), total: Double(steps.count)).tint(accent)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - 6. Anki (série de révisions)

private let fire = Color(red: 1.0, green: 0.33, blue: 0.08)           // #FF5314
private let fireCore = Color(red: 1.0, green: 0.82, blue: 0.25)       // #FFD23F
private let ash = Color(white: 0.29)                                  // flamme éteinte
private let ashCore = Color(white: 0.42)

/// Flamme ronde (même dessin que sur le site)
private struct FlameOuter: Shape {
    func path(in r: CGRect) -> Path {
        let sx = r.width / 100, sy = r.height / 120
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * sx, y: r.minY + y * sy) }
        var path = Path()
        path.move(to: p(50, 4))
        path.addCurve(to: p(84, 50), control1: p(58, 22), control2: p(76, 31))
        path.addCurve(to: p(73, 107), control1: p(92, 69), control2: p(89, 94))
        path.addCurve(to: p(50, 116), control1: p(65, 113), control2: p(58, 116))
        path.addCurve(to: p(13, 80), control1: p(29, 116), control2: p(13, 101))
        path.addCurve(to: p(30, 45), control1: p(13, 64), control2: p(21, 53))
        path.addCurve(to: p(41, 66), control1: p(30, 56), control2: p(34, 63))
        path.addCurve(to: p(50, 4), control1: p(38, 47), control2: p(42, 25))
        path.closeSubpath()
        return path
    }
}
private struct FlameCore: Shape {
    func path(in r: CGRect) -> Path {
        let sx = r.width / 100, sy = r.height / 120
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * sx, y: r.minY + y * sy) }
        var path = Path()
        path.move(to: p(50, 60))
        path.addCurve(to: p(67, 92), control1: p(57, 70), control2: p(67, 79))
        path.addCurve(to: p(50, 109), control1: p(67, 102), control2: p(59, 109))
        path.addCurve(to: p(33, 92), control1: p(41, 109), control2: p(33, 102))
        path.addCurve(to: p(50, 60), control1: p(33, 79), control2: p(43, 70))
        path.closeSubpath()
        return path
    }
}

/// Grise au départ ; la couleur s'allume depuis le cœur jaune et s'étend vers l'extérieur.
private struct Flame: View {
    let height: CGFloat
    let progress: Double     // 0…1
    var body: some View {
        let p = min(max(progress, 0), 1)
        let w = height * 100 / 120
        let unit = height / 120                       // 1 unité du dessin
        let radius = p <= 0 ? 0 : (8 + p * 84) * unit // cercle centré sur le cœur
        ZStack {
            FlameOuter().fill(ash)
            FlameCore().fill(ashCore)
            ZStack {
                FlameOuter().fill(fire)
                FlameCore().fill(fireCore)
            }
            .mask {
                Circle()
                    .frame(width: radius * 2, height: radius * 2)
                    .position(x: w / 2, y: 90 * unit)
            }
        }
        .frame(width: w, height: height)
    }
}

private struct AnkiWeek: View {
    let a: QGData.AnkiStats
    let dot: CGFloat
    let gap: CGFloat
    var body: some View {
        let cal = Calendar.current
        let idx = (cal.component(.weekday, from: .now) + 5) % 7   // lundi = 0
        HStack(spacing: gap) {
            ForEach(0..<7, id: \.self) { j in
                let day = cal.date(byAdding: .day, value: j - idx, to: .now)!
                let on = (a.days[QGDate.day.string(from: day)] ?? 0) > 0
                VStack(spacing: 4) {
                    Text(String(Array("LMMJVSD")[j]))
                        .font(.system(size: 10, weight: j == idx ? .bold : .regular))
                        .foregroundStyle(j == idx ? Color.primary : Color.secondary)
                    ZStack {
                        Circle().fill(on ? fire : Color.clear)
                        Circle().strokeBorder(on ? Color.clear : Color.secondary.opacity(0.35), lineWidth: 1)
                        if on {
                            Image(systemName: "checkmark").font(.system(size: dot * 0.5, weight: .heavy)).foregroundStyle(.white)
                        }
                    }
                    .frame(width: dot, height: dot)
                    .padding(2)
                    .overlay(Circle().strokeBorder(j == idx ? Color.secondary : .clear, lineWidth: 1.5))
                }
            }
        }
    }
}

/// Ouvre Anki sur le Mac (touche sur le widget)
struct OpenAnkiIntent: AppIntent {
    static let title: LocalizedStringResource = "Ouvrir Anki"
    static let isDiscoverable = false
    init() {}
    func perform() async throws -> some IntentResult {
        await MainActor.run {
            let ws = NSWorkspace.shared
            if let url = ws.urlForApplication(withBundleIdentifier: "net.ankiweb.dtop") {
                ws.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            } else if let url = URL(string: "anki://") {
                ws.open(url)
            }
        }
        return .result()
    }
}

struct QGAnkiWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QGAnki", provider: QGProvider()) { entry in
            AnkiView(entry: entry).containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Anki")
        .description("Ta série Anki. La flamme s'allume à mesure que tu fais tes cartes. Touche pour ouvrir Anki.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct AnkiView: View {
    let entry: QGEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        if !entry.loggedIn { NotLoggedIn() } else {
            let a = entry.data.ankiStats
            Button(intent: OpenAnkiIntent()) {
                Group {
                    if !a.has {
                        VStack(spacing: 8) {
                            label
                            Flame(height: 48, progress: 0)
                            Text("Ouvre la page Anki du site pour lancer le comptage.")
                                .font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                    } else if family == .systemSmall {
                        small(a)
                    } else {
                        medium(a)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var label: some View {
        Text("SÉRIE ANKI").font(.system(size: 10, weight: .semibold)).tracking(1.2).foregroundStyle(.secondary)
    }

    private func count(_ a: QGData.AnkiStats, _ size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text("\(a.streak)").font(.system(size: size, weight: .bold, design: .rounded).monospacedDigit())
            Text(a.streak > 1 ? "jours" : "jour").font(.system(size: 13, weight: .semibold))
        }
        .foregroundStyle(fire)
    }

    private func todayLine(_ a: QGData.AnkiStats) -> (String, Bool) {
        if let due = a.due {
            if due == 0 && a.today > 0 { return ("Tout est fait", true) }
            if a.today == 0 { return ("\(due) cartes à faire", true) }
            return ("\(a.today) / \(a.today + due) cartes", false)
        }
        if a.today > 0 { return ("\(a.today) carte\(a.today > 1 ? "s" : "") aujourd'hui", false) }
        return (a.streak > 0 ? "Révise pour garder ta série" : "Pas encore révisé", true)
    }

    private func small(_ a: QGData.AnkiStats) -> some View {
        let line = todayLine(a)
        return VStack(spacing: 0) {
            label
            Spacer(minLength: 4)
            Flame(height: 50, progress: a.progress)
            Spacer(minLength: 4)
            count(a, 28)
            Text(line.0).font(.system(size: 11)).foregroundStyle(line.1 ? fire.opacity(0.85) : Color.secondary)
                .lineLimit(1).padding(.top, 2)
            Spacer(minLength: 6)
            AnkiWeek(a: a, dot: 13, gap: 5)
        }
    }

    private func medium(_ a: QGData.AnkiStats) -> some View {
        let line = todayLine(a)
        return HStack(spacing: 0) {
            VStack(spacing: 6) {
                Flame(height: 64, progress: a.progress)
                count(a, 30)
            }
            .frame(width: 120)
            Rectangle().fill(Color.secondary.opacity(0.25)).frame(width: 0.5).padding(.vertical, 6).padding(.horizontal, 18)
            VStack(alignment: .leading, spacing: 10) {
                label
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Aujourd'hui").font(.system(size: 12)).foregroundStyle(.secondary)
                        Spacer()
                        Text(a.due != nil ? "\(a.today) / \(a.today + (a.due ?? 0))" : line.0)
                            .font(.system(size: 12, weight: .medium).monospacedDigit())
                    }
                    ProgressView(value: a.progress).tint(fire)
                }
                AnkiWeek(a: a, dot: 14, gap: 7)
                Text("🏆 Record : \(a.record) j").font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - 7. Chrono Focus (piloté depuis le widget)

private let focusBlue = Color(red: 0.30, green: 0.55, blue: 1.0)
private let focusPause = Color(red: 1.0, green: 0.70, blue: 0.25)

struct FocusTapIntent: AppIntent {
    static let title: LocalizedStringResource = "Chrono Focus"
    static let isDiscoverable = false
    init() {}
    func perform() async throws -> some IntentResult {
        try await QGFocus.tap()
        return .result()
    }
}

struct QGFocusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QGFocus", provider: QGProvider()) { entry in
            FocusView(entry: entry).containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Focus")
        .description("1 appui : lancer / pause. 2 appuis : changer la durée (arrêté) ou remettre à zéro (en pause).")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct FocusView: View {
    let entry: QGEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        if !entry.loggedIn { NotLoggedIn() } else {
            let s = QGFocus.current(entry.data)
            let mode = QGFocus.mode(s)
            let full = (s.phase == "work" ? s.work : s.brk) * 60
            let color: Color = mode == .running ? (s.phase == "work" ? focusBlue : .green) : (mode == .paused ? focusPause : .secondary)
            let end = Date(timeIntervalSince1970: s.end / 1000)
            Button(intent: FocusTapIntent()) {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title(s, mode)).font(.system(size: 10, weight: .semibold)).tracking(1.2).foregroundStyle(.secondary).lineLimit(1)
                        Spacer(minLength: 6)
                        Group {
                            if mode == .running {
                                Text(timerInterval: Date.now...end, countsDown: true)
                            } else {
                                let left = Int(mode == .stopped ? full : s.left)
                                Text(String(format: "%02d:%02d", left / 60, left % 60))
                            }
                        }
                        .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(color)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                        Group {
                            if mode == .running {
                                ProgressView(timerInterval: end.addingTimeInterval(-full)...end, countsDown: false) {
                                    EmptyView()
                                } currentValueLabel: {
                                    EmptyView()
                                }
                            } else {
                                ProgressView(value: mode == .stopped ? 0 : max(0, 1 - s.left / max(full, 1)))
                            }
                        }
                        .tint(color)
                        .padding(.top, 10)
                        Spacer(minLength: 6)
                        HStack(spacing: 5) {
                            Image(systemName: mode == .running ? "pause.fill" : "play.fill").font(.system(size: 10))
                            Text(hint(mode)).font(.system(size: 11)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(.secondary)
                    }
                    if family != .systemSmall {
                        Rectangle().fill(Color.secondary.opacity(0.25)).frame(width: 0.5).padding(.vertical, 6).padding(.horizontal, 18)
                        VStack(alignment: .leading, spacing: 12) {
                            stat("Aujourd'hui", entry.data.focusToday)
                            stat("7 jours", entry.data.focusWeek)
                            Text("2 appuis : \(mode == .stopped ? "changer la durée" : "remettre à zéro")")
                                .font(.system(size: 10)).foregroundStyle(.secondary)
                        }
                        .frame(width: 120, alignment: .leading)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func title(_ s: QGFocus.State, _ m: QGFocus.Mode) -> String {
        switch m {
        case .running: return s.phase == "work" ? "FOCUS · \((s.mat ?? "").uppercased())" : "PAUSE"
        case .paused: return "EN PAUSE"
        case .stopped: return "FOCUS · \(Int(s.work)) MIN"
        }
    }

    private func hint(_ m: QGFocus.Mode) -> String {
        switch m {
        case .running: return "Appuie pour pause"
        case .paused: return "Reprendre · 2× zéro"
        case .stopped: return "Lancer · 2× durée"
        }
    }

    private func stat(_ label: String, _ minutes: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(minutes >= 60 ? "\(minutes / 60) h \(String(format: "%02d", minutes % 60))" : "\(minutes) min")
                .font(.system(size: 17, weight: .semibold).monospacedDigit())
            Text(label).font(.system(size: 10)).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Données d'exemple (galerie de widgets avant connexion)

extension QGData {
    static let sample: QGData = {
        let today = QGDate.todayString
        return QGData(
            todos: [QGTodo(id: "1", t: "Refaire l'exo 3 du DS", due: today, mat: "Maths", done: false),
                    QGTodo(id: "2", t: "Fiche chapitre optique", due: today, mat: "Physique", done: false)],
            events: [QGEvent(id: "a", label: "Maths · 4h", date: today, type: "DS", mat: "Maths")],
            grades: [QGGrade(id: "g", v: 13, max: 20, coef: 1, mat: "Maths")],
            targets: [], goals: [QGGoal(id: "o", t: "12 de moyenne en physique", steps: [QGStep(t: "TD", d: true), QGStep(t: "Fiches", d: false)])],
            set: QGSettings(concours: "2027-03-01", cname: "le concours blanc", subjects: ["Maths"]))
    }()
}
