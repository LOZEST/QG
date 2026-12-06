// QGShared.swift
// Code partagé entre l'app « QG Widgets » et l'extension de widgets.
// ⚠️ Dans Xcode, coche ce fichier pour LES DEUX cibles (Target Membership).

import Foundation
import Security
import WidgetKit

// MARK: - Configuration Supabase (clé publique, sans danger)

enum QGConfig {
    static let supabaseURL = URL(string: "https://wspfnbihagzlwpzefpfi.supabase.co")!
    static let anonKey = "sb_publishable_w1HqdI560J5vXiCb3M7gOw_hG8AEqDG"
    static let siteURL = URL(string: "https://github.com")! // remplace par l'adresse de ton site si tu veux un lien direct
}

// MARK: - Stockage partagé app ⇄ widgets (App Group)

enum QGStore {
    /// Lit l'identifiant d'App Group directement dans les entitlements
    /// (de la forme TEAMID.qgprepa) : pas besoin de connaître ton Team ID.
    static let groupID: String? = {
        guard let task = SecTaskCreateFromSelf(nil),
              let value = SecTaskCopyValueForEntitlement(task, "com.apple.security.application-groups" as CFString, nil),
              let groups = value as? [String] else { return nil }
        return groups.first
    }()

    static var defaults: UserDefaults {
        if let id = groupID, let d = UserDefaults(suiteName: id) { return d }
        return .standard
    }

    static var accessToken: String? {
        get { defaults.string(forKey: "accessToken") }
        set { defaults.set(newValue, forKey: "accessToken") }
    }
    static var refreshToken: String? {
        get { defaults.string(forKey: "refreshToken") }
        set { defaults.set(newValue, forKey: "refreshToken") }
    }
    static var tokenExpiry: Double {
        get { defaults.double(forKey: "tokenExpiry") }
        set { defaults.set(newValue, forKey: "tokenExpiry") }
    }
    static var userID: String? {
        get { defaults.string(forKey: "userID") }
        set { defaults.set(newValue, forKey: "userID") }
    }
    static var email: String? {
        get { defaults.string(forKey: "email") }
        set { defaults.set(newValue, forKey: "email") }
    }
    /// Dernières données reçues : les widgets les affichent même hors ligne.
    static var cachedData: Data? {
        get { defaults.data(forKey: "cachedData") }
        set { defaults.set(newValue, forKey: "cachedData") }
    }
    static var lastSync: Date? {
        get { defaults.object(forKey: "lastSync") as? Date }
        set { defaults.set(newValue, forKey: "lastSync") }
    }

    static var isLoggedIn: Bool { refreshToken != nil }

    static func logout() {
        for k in ["accessToken", "refreshToken", "tokenExpiry", "userID", "email", "cachedData", "lastSync"] {
            defaults.removeObject(forKey: k)
        }
    }
}

// MARK: - Modèles (miroir de la colonne `data` de qg_state)

struct QGTodo: Codable, Identifiable, Hashable {
    var id: String
    var k: String?
    var t: String?
    var due: String?
    var mat: String?
    var done: Bool?
    var prio: String?
}

struct QGEvent: Codable, Identifiable, Hashable {
    var id: String
    var k: String?
    var label: String?
    var date: String?
    var h: String?
    var type: String?
    var mat: String?
}

struct QGGrade: Codable, Identifiable, Hashable {
    var id: String
    var v: Double?
    var max: Double?
    var coef: Double?
    var mat: String?
    var date: String?
    var type: String?
    var label: String?
}

struct QGTarget: Codable, Identifiable, Hashable {
    var id: String
    var mat: String?
    var v: Double?
}

struct QGStep: Codable, Hashable { var t: String?; var d: Bool? }

struct QGGoal: Codable, Identifiable, Hashable {
    var id: String
    var t: String?
    var hz: String?
    var steps: [QGStep]?
}

struct QGSettings: Codable, Hashable {
    var concours: String?
    var cname: String?
    var subjects: [String]?
}

struct QGAnki: Codable, Hashable {
    /// Nombre de cartes révisées par jour ("yyyy-MM-dd" → nombre)
    var d: [String: Double]?
    /// Cartes encore à réviser (relevé par QG Sync) et le jour du relevé
    var due: Double?
    var dueDay: String?
}

/// Chrono Focus en cours (écrit par le site quand tu démarres / mets en pause)
struct QGTimer: Codable, Hashable {
    var run: Bool?
    var end: Double?      // horodatage de fin (ms)
    var left: Double?     // secondes restantes si en pause
    var phase: String?    // "work" ou "brk"
    var mat: String?
    var work: Double?
    var brk: Double?
    var u: Double?
}

/// Moyennes calculées par le site (coefficients d'École Directe, écrit / oral)
struct QGAvgSubj: Codable, Hashable { var mat: String?; var name: String?; var avg: Double?; var coef: Double?; var n: Double? }
struct QGAvg: Codable, Hashable { var gen: Double?; var per: String?; var subj: [QGAvgSubj]?; var at: Double? }

struct QGData: Codable {
    var avg: QGAvg?
    var anki: QGAnki?
    var timer: QGTimer?
    var focus: [String: [String: Double]]?
    var todos: [QGTodo]?
    var events: [QGEvent]?
    var grades: [QGGrade]?
    var targets: [QGTarget]?
    var goals: [QGGoal]?
    var set: QGSettings?

    enum CodingKeys: String, CodingKey {
        case avg, anki, timer, focus, todos, events, grades, targets, goals, set
    }

    static let empty = QGData()

    static func cached() -> QGData? {
        guard let d = QGStore.cachedData else { return nil }
        return try? JSONDecoder().decode(QGData.self, from: d)
    }
}

// Décodage tolérant : une partie mal formée n'empêche pas d'afficher le reste.
extension QGData {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        anki = try? c.decodeIfPresent(QGAnki.self, forKey: .anki)
        timer = try? c.decodeIfPresent(QGTimer.self, forKey: .timer)
        focus = try? c.decodeIfPresent([String: [String: Double]].self, forKey: .focus)
        avg = try? c.decodeIfPresent(QGAvg.self, forKey: .avg)
        todos = try? c.decodeIfPresent([QGTodo].self, forKey: .todos)
        events = try? c.decodeIfPresent([QGEvent].self, forKey: .events)
        grades = try? c.decodeIfPresent([QGGrade].self, forKey: .grades)
        targets = try? c.decodeIfPresent([QGTarget].self, forKey: .targets)
        goals = try? c.decodeIfPresent([QGGoal].self, forKey: .goals)
        set = try? c.decodeIfPresent(QGSettings.self, forKey: .set)
    }
}

// MARK: - Calculs utiles aux widgets

enum QGDate {
    static let day: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    static let short: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "EEE d MMM"
        return f
    }()
    static func parse(_ s: String?) -> Date? { s.flatMap { day.date(from: $0) } }
    static var todayString: String { day.string(from: Date()) }

    /// Nombre de jours entre aujourd'hui et la date (0 = aujourd'hui).
    static func daysUntil(_ s: String?) -> Int? {
        guard let d = parse(s) else { return nil }
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: cal.startOfDay(for: d)).day
    }
    static func relative(_ s: String?) -> String {
        guard let n = daysUntil(s) else { return "" }
        switch n {
        case 0: return "Aujourd'hui"
        case 1: return "Demain"
        case ..<0: return "En retard"
        default: return "J-\(n)"
        }
    }
}

extension QGData {
    /// Tâches non faites : en retard et du jour d'abord, puis le reste.
    var openTodos: [QGTodo] {
        let today = QGDate.todayString
        return (todos ?? [])
            .filter { $0.done != true && !($0.t ?? "").isEmpty }
            .sorted { a, b in
                let da = a.due?.isEmpty == false ? a.due! : "9999"
                let db = b.due?.isEmpty == false ? b.due! : "9999"
                let ha = a.prio == "haute", hb = b.prio == "haute"
                if (da <= today) != (db <= today) { return da <= today }
                if ha != hb { return ha }
                return da < db
            }
    }

    var upcomingEvents: [QGEvent] {
        let today = QGDate.todayString
        var seen = Set<String>()
        return (events ?? [])
            .filter { ($0.date ?? "") >= today }
            .sorted { ($0.date ?? "", $0.h ?? "") < ($1.date ?? "", $1.h ?? "") }
            .filter { e in // évite les doublons (même date + même intitulé)
                let key = "\(e.date ?? "")|\(e.h ?? "")|\(e.label ?? "")|\(e.type ?? "")"
                return seen.insert(key).inserted
            }
    }

    /// Moyenne sur 20, pondérée par les coefficients.
    static func average(_ gs: [QGGrade]) -> Double? {
        var sum = 0.0, w = 0.0
        for g in gs {
            guard let v = g.v, let m = g.max, m > 0 else { continue }
            let c = g.coef ?? 1
            sum += v / m * 20 * c
            w += c
        }
        return w > 0 ? sum / w : nil
    }

    var overallAverage: Double? {
        if let a = avg, a.subj?.isEmpty == false { return a.gen }   // même calcul que le site
        return QGData.average(grades ?? [])
    }

    // MARK: Anki (même calcul que le site)
    struct AnkiStats {
        let has: Bool
        let streak: Int
        let record: Int
        let today: Int
        let last30: Int
        let days: [String: Int]
        /// Cartes restantes aujourd'hui (nil si inconnu)
        let due: Int?
        /// 0 → rien fait, 1 → toutes les cartes du jour faites
        var progress: Double {
            if let due { return today + due == 0 ? 1 : Double(today) / Double(today + due) }
            return today > 0 ? 1 : 0
        }
    }

    var ankiStats: AnkiStats {
        let raw = anki?.d ?? [:]
        var days: [String: Int] = [:]
        for (k, v) in raw where v > 0 { days[k] = Int(v) }
        let cal = Calendar.current
        let now = Date()
        func key(_ offset: Int) -> String {
            QGDate.day.string(from: cal.date(byAdding: .day, value: offset, to: now)!)
        }
        let todayN = days[key(0)] ?? 0
        var streak = 0
        var i = todayN > 0 ? 0 : 1
        while i < 2000, days[key(-i)] != nil { streak += 1; i += 1 }
        var record = 0, run = 0
        var prev: Date?
        for k in days.keys.sorted() {
            guard let d = QGDate.parse(k) else { continue }
            if let p = prev, cal.dateComponents([.day], from: p, to: d).day == 1 { run += 1 } else { run = 1 }
            record = max(record, run); prev = d
        }
        let n30 = (0..<30).reduce(0) { $0 + (days[key(-$1)] ?? 0) }
        let due = (anki?.dueDay == QGDate.todayString) ? anki?.due.map { Int($0) } : nil
        return AnkiStats(has: anki != nil, streak: streak, record: max(record, streak), today: todayN, last30: n30, days: days, due: due)
    }

    // MARK: Focus
    /// Minutes de focus un jour donné (toutes matières)
    func focusMinutes(_ day: String) -> Int {
        Int((focus?[day] ?? [:]).values.reduce(0, +))
    }
    var focusToday: Int { focusMinutes(QGDate.todayString) }
    var focusWeek: Int {
        let cal = Calendar.current
        return (0..<7).reduce(0) { acc, i in
            acc + focusMinutes(QGDate.day.string(from: cal.date(byAdding: .day, value: -i, to: .now)!))
        }
    }
    /// Date de fin si un chrono tourne encore
    var focusEnd: Date? {
        guard let t = timer, t.run == true, let e = t.end else { return nil }
        let d = Date(timeIntervalSince1970: e / 1000)
        return d > .now ? d : nil
    }

    struct SubjectAvg: Identifiable, Hashable {
        var id: String { subject }
        let subject: String
        let average: Double
        let target: Double?
        let count: Int
    }

    var subjectAverages: [SubjectAvg] {
        if let list = avg?.subj, !list.isEmpty {   // même calcul que le site
            return list.compactMap { x in
                guard let a = x.avg, let m = x.mat else { return nil }
                return SubjectAvg(subject: m, average: a, target: targets?.first(where: { $0.mat == m })?.v, count: Int(x.n ?? 0))
            }
        }
        return subjectAveragesRaw
    }

    var subjectAveragesRaw: [SubjectAvg] {
        let gs = grades ?? []
        let order = set?.subjects ?? []
        let subjects = Array(Set(gs.compactMap { $0.mat }.filter { !$0.isEmpty }))
            .sorted { (order.firstIndex(of: $0) ?? 99, $0) < (order.firstIndex(of: $1) ?? 99, $1) }
        return subjects.compactMap { s in
            let list = gs.filter { $0.mat == s }
            guard let avg = QGData.average(list) else { return nil }
            let tgt = targets?.first(where: { $0.mat == s })?.v
            return SubjectAvg(subject: s, average: avg, target: tgt, count: list.count)
        }
    }
}

// MARK: - Accès Supabase (REST, sans dépendance)

enum QGError: LocalizedError {
    case notLoggedIn, http(Int, String), decoding
    var errorDescription: String? {
        switch self {
        case .notLoggedIn: return "Pas connecté. Ouvre QG Prépa › Réglages (⌘,)."
        case .http(let c, let m): return "Erreur \(c) : \(m)"
        case .decoding: return "Réponse illisible."
        }
    }
}

enum QGAPI {
    private struct Session: Decodable {
        let access_token: String
        let refresh_token: String
        let expires_in: Double
        let user: User
        struct User: Decodable { let id: String; let email: String? }
    }

    private static func authRequest(_ grant: String, body: [String: String]) async throws {
        var comps = URLComponents(url: QGConfig.supabaseURL.appendingPathComponent("auth/v1/token"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "grant_type", value: grant)]
        var req = URLRequest(url: comps.url!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(QGConfig.anonKey, forHTTPHeaderField: "apikey")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])
                .flatMap { $0["error_description"] as? String ?? $0["msg"] as? String } ?? "connexion refusée"
            throw QGError.http(code, msg)
        }
        let s = try JSONDecoder().decode(Session.self, from: data)
        QGStore.accessToken = s.access_token
        QGStore.refreshToken = s.refresh_token
        QGStore.tokenExpiry = Date().timeIntervalSince1970 + s.expires_in
        QGStore.userID = s.user.id
        if let e = s.user.email { QGStore.email = e }
    }

    /// Connexion avec les mêmes identifiants que le site.
    static func login(email: String, password: String) async throws {
        try await authRequest("password", body: ["email": email, "password": password])
    }

    private static func validToken() async throws -> String {
        guard let refresh = QGStore.refreshToken else { throw QGError.notLoggedIn }
        if let t = QGStore.accessToken, QGStore.tokenExpiry - 60 > Date().timeIntervalSince1970 { return t }
        try await authRequest("refresh_token", body: ["refresh_token": refresh])
        guard let t = QGStore.accessToken else { throw QGError.notLoggedIn }
        return t
    }

    private static func restRequest(_ method: String, query: String, body: Data? = nil) async throws -> Data {
        let token = try await validToken()
        var req = URLRequest(url: URL(string: QGConfig.supabaseURL.absoluteString + "/rest/v1/qg_state?" + query)!)
        req.httpMethod = method
        req.setValue(QGConfig.anonKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw QGError.http(code, String(data: data, encoding: .utf8) ?? "")
        }
        return data
    }

    /// Récupère la ligne brute (objet `data`) de l'utilisateur connecté.
    private static func fetchRaw() async throws -> [String: Any] {
        guard let uid = QGStore.userID else { throw QGError.notLoggedIn }
        let data = try await restRequest("GET", query: "select=data&user_id=eq.\(uid)")
        guard let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { throw QGError.decoding }
        return rows.first?["data"] as? [String: Any] ?? [:]
    }

    /// Télécharge les données, les met en cache et les renvoie.
    @discardableResult
    static func refresh() async throws -> QGData {
        let raw = try await fetchRaw()
        let json = try JSONSerialization.data(withJSONObject: raw)
        let decoded = (try? JSONDecoder().decode(QGData.self, from: json)) ?? .empty
        QGStore.cachedData = json
        QGStore.lastSync = Date()
        return decoded
    }

    /// Modifie les données (lecture fraîche → modif → envoi) et met le cache à jour.
    static func mutate(_ change: (inout [String: Any]) -> Void) async throws {
        guard let uid = QGStore.userID else { throw QGError.notLoggedIn }
        var raw = try await fetchRaw()
        change(&raw)
        raw["savedAt"] = (Date().timeIntervalSince1970 * 1000).rounded()
        let body = try JSONSerialization.data(withJSONObject: [
            "data": raw,
            "device": "mac-widget",
            "updated_at": ISO8601DateFormatter().string(from: Date())
        ])
        _ = try await restRequest("PATCH", query: "user_id=eq.\(uid)", body: body)
        QGStore.cachedData = try JSONSerialization.data(withJSONObject: raw)
        QGStore.lastSync = Date()
    }

    /// Coche / décoche une tâche et renvoie la modif au site
    /// (même format que le site : on met à jour `u` = horodatage de la modif).
    static func toggleTodo(id: String) async throws {
        guard let uid = QGStore.userID else { throw QGError.notLoggedIn }
        var raw = try await fetchRaw()
        guard var todos = raw["todos"] as? [[String: Any]],
              let i = todos.firstIndex(where: { ($0["id"] as? String) == id }) else { return }
        let now = (Date().timeIntervalSince1970 * 1000).rounded()
        let wasDone = todos[i]["done"] as? Bool ?? false
        todos[i]["done"] = !wasDone
        todos[i]["u"] = now
        raw["todos"] = todos
        raw["savedAt"] = now
        let body = try JSONSerialization.data(withJSONObject: [
            "data": raw,
            "device": "mac-widget",
            "updated_at": ISO8601DateFormatter().string(from: Date())
        ])
        _ = try await restRequest("PATCH", query: "user_id=eq.\(uid)", body: body)
        QGStore.cachedData = try JSONSerialization.data(withJSONObject: raw)
        QGStore.lastSync = Date()
    }
}


// MARK: - Chrono Focus piloté depuis le widget
//  1 appui : lance / met en pause / reprend
//  2 appuis rapides : arrêté → durée suivante (15, 30, 60, 90, 120) · en pause ou en cours → remise à zéro

enum QGFocus {
    static let durations: [Double] = [15, 30, 60, 90, 120]
    static let doubleTapWindow: TimeInterval = 1.6

    struct State: Codable, Equatable {
        var run: Bool
        var end: Double      // ms
        var left: Double     // s
        var phase: String
        var mat: String?
        var work: Double     // min
        var brk: Double      // min
    }

    enum Mode { case stopped, running, paused }

    static func mode(_ s: State) -> Mode {
        if s.run && s.end / 1000 > Date().timeIntervalSince1970 { return .running }
        let full = (s.phase == "work" ? s.work : s.brk) * 60
        if s.run || s.left <= 0 || s.left >= full - 1 { return .stopped }
        return .paused
    }

    // État local (instantané) pour que les doubles appuis soient fiables même si le réseau traîne.
    private static var local: State? {
        get { QGStore.defaults.data(forKey: "focusLocal").flatMap { try? JSONDecoder().decode(State.self, from: $0) } }
        set { QGStore.defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "focusLocal") }
    }
    private static var localAt: Double {
        get { QGStore.defaults.double(forKey: "focusLocalAt") }
        set { QGStore.defaults.set(newValue, forKey: "focusLocalAt") }
    }
    private static var lastTap: Double {
        get { QGStore.defaults.double(forKey: "focusLastTap") }
        set { QGStore.defaults.set(newValue, forKey: "focusLastTap") }
    }
    private static var beforeLastTap: State? {
        get { QGStore.defaults.data(forKey: "focusBefore").flatMap { try? JSONDecoder().decode(State.self, from: $0) } }
        set { QGStore.defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "focusBefore") }
    }

    /// État courant : le plus récent entre l'état local et celui synchronisé.
    static func current(_ d: QGData) -> State {
        let work = d.timer?.work ?? 60
        let brk = d.timer?.brk ?? 15
        let remote = State(run: d.timer?.run ?? false, end: d.timer?.end ?? 0,
                           left: d.timer?.left ?? work * 60, phase: d.timer?.phase ?? "work",
                           mat: d.timer?.mat ?? d.set?.subjects?.first, work: work, brk: brk)
        if let l = local, localAt >= (d.timer?.u ?? 0) { return l }
        return remote
    }

    @discardableResult
    static func tap() async throws -> State {
        let data = QGData.cached() ?? .empty
        let now = Date().timeIntervalSince1970
        var s = current(data)
        var finished: (mat: String, minutes: Double)? = nil

        // Chrono arrivé au bout alors que le site était fermé : on compte les minutes et on repart à zéro.
        if s.run && s.end / 1000 <= now {
            if s.phase == "work" { finished = (s.mat ?? "Maths", s.work) }
            s = State(run: false, end: 0, left: s.work * 60, phase: "work", mat: s.mat, work: s.work, brk: s.brk)
        }

        if now - lastTap < doubleTapWindow, let before = beforeLastTap {
            // Double appui : on annule le premier appui puis on applique l'action « double ».
            s = before
            switch mode(before) {
            case .stopped:
                let i = durations.firstIndex(of: s.work).map { ($0 + 1) % durations.count }
                    ?? durations.firstIndex(where: { $0 > s.work }) ?? 0
                s.work = durations[i]
                s.phase = "work"
            case .paused, .running:
                s.phase = "work"
            }
            s.run = false; s.end = 0
            s.left = (s.phase == "work" ? s.work : s.brk) * 60
            lastTap = 0; beforeLastTap = nil
        } else {
            beforeLastTap = s
            lastTap = now
            switch mode(s) {
            case .running:
                s.left = max(0, (s.end / 1000 - now).rounded())
                s.run = false
            case .stopped, .paused:
                if s.left <= 0 { s.left = (s.phase == "work" ? s.work : s.brk) * 60 }
                s.end = ((now + s.left) * 1000).rounded()
                s.run = true
            }
        }

        local = s
        localAt = (now * 1000).rounded()
        let final = s
        let u = localAt
        try await QGAPI.mutate { raw in
            raw["timer"] = ["run": final.run, "end": final.end, "left": final.left, "phase": final.phase,
                            "mat": final.mat ?? "", "work": final.work, "brk": final.brk, "u": u]
            var set = raw["set"] as? [String: Any] ?? [:]
            set["work"] = final.work
            raw["set"] = set
            if let f = finished {
                let day = QGDate.todayString
                var focus = raw["focus"] as? [String: Any] ?? [:]
                var dayMap = focus[day] as? [String: Any] ?? [:]
                dayMap[f.mat] = ((dayMap[f.mat] as? Double) ?? 0) + f.minutes
                focus[day] = dayMap
                raw["focus"] = focus
            }
        }
        return final
    }
}
