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
            // Rafraîchit toutes les 15 min, et juste après minuit (les « J-3 » changent).
            let quarter = Date().addingTimeInterval(15 * 60)
            let midnight = Calendar.current.startOfDay(for: Date().addingTimeInterval(86_400)).addingTimeInterval(30)
            completion(Timeline(entries: [entry], policy: .after(min(quarter, midnight))))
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

private let fire = Color(red: 1.0, green: 0.33, blue: 0.08)            // #FF5314
private let fireLight = Color(red: 1.0, green: 0.76, blue: 0.10)       // cœur jaune

struct QGAnkiWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QGAnki", provider: QGProvider()) { entry in
            AnkiView(entry: entry).containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Anki")
        .description("Ta série de jours de révision Anki.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

private struct Flame: View {
    let size: CGFloat
    var body: some View {
        Image(systemName: "flame.fill")
            .font(.system(size: size))
            .foregroundStyle(LinearGradient(colors: [fireLight, fire, Color(red: 0.9, green: 0.15, blue: 0.05)],
                                            startPoint: .bottom, endPoint: .top))
    }
}

private struct AnkiWeek: View {
    let a: QGData.AnkiStats
    let dot: CGFloat
    var body: some View {
        let cal = Calendar.current
        let idx = (cal.component(.weekday, from: .now) + 5) % 7   // lundi = 0
        HStack(spacing: dot > 15 ? 6 : 4) {
            ForEach(0..<7, id: \.self) { j in
                let day = cal.date(byAdding: .day, value: j - idx, to: .now)!
                let k = QGDate.day.string(from: day)
                let on = (a.days[k] ?? 0) > 0
                VStack(spacing: 3) {
                    Text(Array("LMMJVSD")[j].description)
                        .font(.system(size: 9, weight: j == idx ? .bold : .regular))
                        .foregroundStyle(j == idx ? .primary : .secondary)
                    ZStack {
                        Circle().fill(on ? fire : .clear)
                        Circle().strokeBorder(on ? .clear : (j == idx ? Color.secondary : Color.secondary.opacity(0.35)),
                                              lineWidth: j == idx ? 1.5 : 1)
                        if on { Image(systemName: "checkmark").font(.system(size: dot * 0.5, weight: .bold)).foregroundStyle(.white) }
                    }
                    .frame(width: dot, height: dot)
                    .opacity(j > idx ? 0.45 : 1)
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
                case .systemSmall:
                    VStack(alignment: .leading, spacing: 4) {
                        Header(title: "Anki · série")
                        head(a, size: 30)
                        Spacer(minLength: 0)
                        AnkiWeek(a: a, dot: 14)
                        Text("Record : \(a.record) j").font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                case .systemMedium:
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Header(title: "Anki · série")
                            head(a, size: 32)
                            Spacer(minLength: 0)
                            Text("Record : \(a.record) j").font(.system(size: 10)).foregroundStyle(.secondary)
                        }
                        .frame(width: 125, alignment: .leading)
                        VStack(alignment: .leading, spacing: 8) {
                            AnkiWeek(a: a, dot: 16)
                            AnkiHeat(a: a, weeks: 12, cell: 9, gap: 3)
                        }
                    }
                default:
                    VStack(alignment: .leading, spacing: 12) {
                        Header(title: "Anki · série", trailing: "\(a.last30) cartes sur 30 j")
                        head(a, size: 44)
                        AnkiWeek(a: a, dot: 22)
                        AnkiHeat(a: a, weeks: 16, cell: 14, gap: 4)
                        Spacer(minLength: 0)
                        Text("Record : \(a.record) j").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    @ViewBuilder private func head(_ a: QGData.AnkiStats, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .lastTextBaseline, spacing: 5) {
                Flame(size: size * 0.8)
                Text("\(a.streak)").font(.system(size: size, weight: .semibold).monospacedDigit()).foregroundStyle(fire)
                Text(a.streak > 1 ? "jours" : "jour").font(.system(size: size * 0.42, weight: .medium)).foregroundStyle(fire)
            }
            Text(a.today > 0 ? "\(a.today) carte\(a.today > 1 ? "s" : "") aujourd'hui"
                             : (a.streak > 0 ? "Révise pour garder ta série" : "Pas encore révisé"))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(a.today > 0 ? Color.secondary : fire)
                .lineLimit(1)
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
