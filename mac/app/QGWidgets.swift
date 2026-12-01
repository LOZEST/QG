// QGWidgets.swift — l'extension de widgets (cible Widget Extension)
// Remplace le contenu du fichier généré par Xcode dans le dossier de l'extension
// (et supprime les autres fichiers générés de l'extension : …Bundle, …LiveActivity, AppIntent…).

import WidgetKit
import SwiftUI
import AppIntents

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

private let fire = Color(red: 1.0, green: 0.36, blue: 0.08)           // orange vif
private let fireDeep = Color(red: 0.95, green: 0.20, blue: 0.04)      // rouge-orange
private let fireCore = Color(red: 1.0, green: 0.82, blue: 0.25)       // cœur jaune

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

/// La flamme se remplit de bas en haut à mesure que tu fais tes cartes du jour.
private struct Flame: View {
    let size: CGFloat        // hauteur
    let progress: Double     // 0…1
    var body: some View {
        let p = min(max(progress, 0), 1)
        let h = size, wd = size * 100 / 120
        ZStack {
            // contour « vide »
            FlameOuter().fill(fire.opacity(0.16))
            FlameOuter().stroke(fire.opacity(0.35), lineWidth: max(1, size / 60))
            // partie remplie
            ZStack {
                FlameOuter().fill(LinearGradient(colors: [fireDeep, fire, Color(red: 1, green: 0.55, blue: 0.1)],
                                                 startPoint: .top, endPoint: .bottom))
                FlameCore().fill(fireCore)
            }
            .mask(alignment: .bottom) {
                Rectangle().frame(height: h * p)
            }
        }
        .frame(width: wd, height: h)
        .shadow(color: fire.opacity(p >= 1 ? 0.6 : 0.2), radius: p >= 1 ? 10 : 3)
    }
}

private struct AnkiWeek: View {
    let a: QGData.AnkiStats
    let dot: CGFloat
    var body: some View {
        let cal = Calendar.current
        let idx = (cal.component(.weekday, from: .now) + 5) % 7   // lundi = 0
        HStack(spacing: dot > 15 ? 6 : 3) {
            ForEach(0..<7, id: \.self) { j in
                let day = cal.date(byAdding: .day, value: j - idx, to: .now)!
                let on = (a.days[QGDate.day.string(from: day)] ?? 0) > 0
                VStack(spacing: 3) {
                    Text(String(Array("LMMJVSD")[j]))
                        .font(.system(size: max(8, dot * 0.5), weight: j == idx ? .bold : .medium))
                        .foregroundStyle(j == idx ? Color.primary : Color.secondary)
                    ZStack {
                        Circle().fill(on ? fire : Color.clear)
                        Circle().strokeBorder(on ? Color.clear : Color.secondary.opacity(0.35), lineWidth: 1)
                        if on { Image(systemName: "checkmark").font(.system(size: dot * 0.5, weight: .heavy)).foregroundStyle(.white) }
                    }
                    .frame(width: dot, height: dot)
                    .overlay(Circle().strokeBorder(j == idx ? Color.primary.opacity(0.6) : .clear, lineWidth: 1.5).padding(-3))
                }
            }
        }
    }
}

private struct AnkiHeat: View {
    let a: QGData.AnkiStats
    let weeks: Int
    let cell: CGFloat
    let gap: CGFloat
    private func color(_ n: Int) -> Color {
        switch n {
        case ..<1: return Color.secondary.opacity(0.18)
        case ..<20: return fire.opacity(0.3)
        case ..<50: return fire.opacity(0.55)
        case ..<100: return fire.opacity(0.8)
        default: return fire
        }
    }
    var body: some View {
        let cal = Calendar.current
        let idx = (cal.component(.weekday, from: .now) + 5) % 7
        let start = cal.date(byAdding: .day, value: -idx - 7 * (weeks - 1), to: .now)!
        let today = QGDate.todayString
        HStack(spacing: gap) {
            ForEach(0..<weeks, id: \.self) { w in
                VStack(spacing: gap) {
                    ForEach(0..<7, id: \.self) { d in
                        let k = QGDate.day.string(from: cal.date(byAdding: .day, value: w * 7 + d, to: start)!)
                        RoundedRectangle(cornerRadius: max(2, cell / 4))
                            .fill(k > today ? Color.clear : color(a.days[k] ?? 0))
                            .frame(width: cell, height: cell)
                    }
                }
            }
        }
    }
}

struct QGAnkiWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QGAnki", provider: QGProvider()) { entry in
            AnkiView(entry: entry).containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Anki")
        .description("Ta série Anki : la flamme grossit à mesure que tu fais tes cartes du jour.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct AnkiView: View {
    let entry: QGEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        if !entry.loggedIn { NotLoggedIn() } else {
            let a = entry.data.ankiStats
            if !a.has {
                VStack(alignment: .leading, spacing: 8) {
                    Header(title: "Anki")
                    Empty(text: "Ouvre la page Anki du site pour lancer le comptage.")
                }
            } else {
                switch family {
                case .systemSmall: small(a)
                case .systemMedium: medium(a)
                default: large(a)
                }
            }
        }
    }

    private var title: some View {
        Text("ANKI STREAK").font(.system(size: 10, weight: .bold)).tracking(2).foregroundStyle(.secondary)
    }

    private func count(_ a: QGData.AnkiStats, _ size: CGFloat) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 5) {
            Text("\(a.streak)").font(.system(size: size, weight: .heavy, design: .rounded).monospacedDigit())
            Text(a.streak > 1 ? "jours" : "jour").font(.system(size: size * 0.42, weight: .bold, design: .rounded))
        }
        .foregroundStyle(fire)
    }

    private func todayLine(_ a: QGData.AnkiStats) -> String {
        if let due = a.due {
            if due == 0 && a.today > 0 { return "Tout est fait 🎉" }
            return "\(a.today) / \(a.today + due) cartes"
        }
        if a.today > 0 { return "\(a.today) révision\(a.today > 1 ? "s" : "") aujourd'hui" }
        return a.streak > 0 ? "Révise pour garder ta série" : "Pas encore révisé"
    }

    private func record(_ a: QGData.AnkiStats, _ size: CGFloat) -> some View {
        Text("🏆 Record : \(a.record) j").font(.system(size: size, weight: .medium)).foregroundStyle(.secondary)
    }

    private func small(_ a: QGData.AnkiStats) -> some View {
        VStack(spacing: 3) {
            title
            Flame(size: 46, progress: a.progress)
            count(a, 30)
            Text(todayLine(a)).font(.system(size: 10, weight: .semibold)).foregroundStyle(fire).lineLimit(1)
            Spacer(minLength: 2)
            AnkiWeek(a: a, dot: 12)
        }
        .frame(maxWidth: .infinity)
    }

    private func medium(_ a: QGData.AnkiStats) -> some View {
        HStack(spacing: 14) {
            VStack(spacing: 3) {
                title
                Flame(size: 60, progress: a.progress)
                count(a, 30)
                Text("Jours consécutifs").font(.system(size: 10)).foregroundStyle(.secondary)
            }
            .frame(width: 130)
            VStack(alignment: .leading, spacing: 8) {
                Text(todayLine(a)).font(.system(size: 12, weight: .semibold)).foregroundStyle(fire)
                AnkiWeek(a: a, dot: 15)
                Spacer(minLength: 0)
                record(a, 11)
            }
        }
    }

    private func large(_ a: QGData.AnkiStats) -> some View {
        VStack(spacing: 6) {
            title
            Flame(size: 96, progress: a.progress)
            count(a, 52)
            Text("Jours consécutifs").font(.system(size: 13)).foregroundStyle(.secondary)
            Text(todayLine(a)).font(.system(size: 14, weight: .semibold)).foregroundStyle(fire)
            if a.due != nil {
                ProgressView(value: a.progress).tint(fire).padding(.horizontal, 30)
            }
            Divider().padding(.vertical, 2)
            AnkiWeek(a: a, dot: 22)
            Spacer(minLength: 4)
            AnkiHeat(a: a, weeks: 16, cell: 11, gap: 3)
            Spacer(minLength: 4)
            record(a, 12)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 7. Chrono Focus

struct QGFocusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QGFocus", provider: QGProvider()) { entry in
            FocusView(entry: entry).containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Focus")
        .description("Le chrono Focus en direct, et ton temps de travail du jour.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct FocusView: View {
    let entry: QGEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        if !entry.loggedIn { NotLoggedIn() } else {
            let d = entry.data
            let t = d.timer
            let isWork = (t?.phase ?? "work") == "work"
            let color = isWork ? accent : Color.green
            let total = ((isWork ? t?.work : t?.brk) ?? 60) * 60
            VStack(alignment: .leading, spacing: 6) {
                Header(title: isWork ? "Focus" : "Pause", trailing: t?.mat)
                Spacer(minLength: 0)
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        if let end = d.focusEnd {
                            Text(timerInterval: Date.now...end, countsDown: true)
                                .font(.system(size: family == .systemSmall ? 38 : 44, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(color)
                            ProgressView(timerInterval: end.addingTimeInterval(-total)...end, countsDown: false) {
                                EmptyView()
                            } currentValueLabel: {
                                EmptyView()
                            }
                            .tint(color)
                        } else {
                            let left = Int(t?.left ?? total)
                            Text(String(format: "%02d:%02d", left / 60, left % 60))
                                .font(.system(size: family == .systemSmall ? 38 : 44, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(Color.secondary)
                            ProgressView(value: max(0, 1 - Double(left) / max(total, 1))).tint(Color.secondary)
                        }
                        if family == .systemSmall {
                            Text("Aujourd'hui : \(d.focusToday) min").font(.system(size: 10)).foregroundStyle(.secondary)
                        }
                    }
                    if family != .systemSmall {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(d.focusEnd != nil ? (isWork ? "En cours" : "Pause en cours")
                                 : (t?.left != nil && t?.left != total ? "En pause" : "Prêt à démarrer"))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(d.focusEnd != nil ? color : Color.secondary)
                            stat("Aujourd'hui", d.focusToday)
                            stat("7 jours", d.focusWeek)
                        }
                        .frame(width: 120, alignment: .leading)
                    }
                }
                .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            }
        }
    }

    private func stat(_ label: String, _ minutes: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(minutes >= 60 ? "\(minutes / 60) h \(String(format: "%02d", minutes % 60))" : "\(minutes) min")
                .font(.system(size: 15, weight: .semibold).monospacedDigit())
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
