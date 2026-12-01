// QGWidgetsApp.swift — l'app Mac « QG Prépa » (cible macOS App)
// Fenêtre principale = ton site complet (toutes les fonctions, mises à jour automatiques via GitHub).
// Réglages (⌘,) = connexion des widgets.
// Remplace le contenu du fichier …App.swift généré par Xcode par celui-ci (et supprime ContentView.swift).

import SwiftUI
import WebKit
import WidgetKit

// 👉 Mets ici l'adresse de ton site (celle que tu ouvres dans Safari).
let QG_SITE_URL = URL(string: "https://TON-PSEUDO.github.io/QG/")!

@main
struct QGPrepaApp: App {
    var body: some Scene {
        WindowGroup("QG Prépa") {
            SiteView()
                .frame(minWidth: 420, minHeight: 500)
        }
        .defaultSize(width: 1200, height: 800)
        .commands {
            CommandGroup(after: .toolbar) {
                Button("Recharger") { NotificationCenter.default.post(name: .qgReload, object: nil) }
                    .keyboardShortcut("r")
            }
        }

        Settings {
            WidgetLoginView()
                .frame(width: 380)
                .fixedSize()
        }
    }
}

extension Notification.Name { static let qgReload = Notification.Name("qgReload") }

// MARK: - Le site dans une fenêtre native

struct SiteView: NSViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()          // garde ta connexion et tes données locales
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.allowsBackForwardNavigationGestures = true
        web.allowsMagnification = true
        context.coordinator.web = web
        web.load(URLRequest(url: QG_SITE_URL))
        return web
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        weak var web: WKWebView?
        private var observer: NSObjectProtocol?

        override init() {
            super.init()
            observer = NotificationCenter.default.addObserver(forName: .qgReload, object: nil, queue: .main) { [weak self] _ in
                self?.web?.reload()
            }
            // Quand l'app revient au premier plan, on rafraîchit aussi les widgets.
            NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
                WidgetCenter.shared.reloadAllTimelines()
            }
        }

        /// Liens vers d'autres sites (École Directe, etc.) → navigateur ; ton site et Supabase restent dans l'app.
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = action.request.url else { return decisionHandler(.allow) }
            let isInternal = url.host == QG_SITE_URL.host || (url.host ?? "").hasSuffix("supabase.co")
                || url.scheme == "about" || url.scheme == "blob" || url.scheme == "data"
            if action.navigationType == .linkActivated && !isInternal {
                NSWorkspace.shared.open(url)
                return decisionHandler(.cancel)
            }
            decisionHandler(.allow)
        }

        /// target="_blank" / window.open
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = action.request.url {
                if url.host == QG_SITE_URL.host { webView.load(action.request) } else { NSWorkspace.shared.open(url) }
            }
            return nil
        }

        /// <input type="file"> (import de fichiers, photos…)
        func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
            let panel = NSOpenPanel()
            panel.allowsMultipleSelection = parameters.allowsMultipleSelection
            panel.canChooseDirectories = parameters.allowsDirectories
            panel.begin { completionHandler($0 == .OK ? panel.urls : nil) }
        }

        /// alert() / confirm() / prompt() du site
        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            let a = NSAlert(); a.messageText = message; a.runModal(); completionHandler()
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            let a = NSAlert(); a.messageText = message
            a.addButton(withTitle: "OK"); a.addButton(withTitle: "Annuler")
            completionHandler(a.runModal() == .alertFirstButtonReturn)
        }

        func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                     defaultText: String?, initiatedByFrame frame: WKFrameInfo,
                     completionHandler: @escaping (String?) -> Void) {
            let a = NSAlert(); a.messageText = prompt
            let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
            field.stringValue = defaultText ?? ""
            a.accessoryView = field
            a.addButton(withTitle: "OK"); a.addButton(withTitle: "Annuler")
            completionHandler(a.runModal() == .alertFirstButtonReturn ? field.stringValue : nil)
        }

        /// Hors ligne : petit message plutôt qu'une page blanche.
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            webView.loadHTMLString("""
            <html><body style="font:15px -apple-system;color:#666;display:flex;align-items:center;justify-content:center;height:90vh">
            <div style="text-align:center">Pas de connexion internet.<br><br>
            <a href="\(QG_SITE_URL.absoluteString)" style="color:#3d5c8c">Réessayer</a></div></body></html>
            """, baseURL: nil)
        }
    }
}

// MARK: - Réglages : connexion des widgets (⌘,)

struct WidgetLoginView: View {
    @State private var email = QGStore.email ?? ""
    @State private var password = ""
    @State private var loggedIn = QGStore.isLoggedIn
    @State private var busy = false
    @State private var message: String?
    @State private var data: QGData? = QGData.cached()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Widgets").font(.title2.weight(.semibold))
            if loggedIn { connected } else { loginForm }
            if let message {
                Text(message).font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(24)
    }

    private var loginForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Connecte les widgets avec le même compte que sur le site.")
                .font(.callout).foregroundStyle(.secondary)
            TextField("Email", text: $email).textContentType(.username)
            SecureField("Mot de passe", text: $password).textContentType(.password).onSubmit(login)
            Button(action: login) {
                if busy { ProgressView().controlSize(.small) } else { Text("Se connecter") }
            }
            .keyboardShortcut(.defaultAction)
            .disabled(busy || email.isEmpty || password.isEmpty)
        }
        .textFieldStyle(.roundedBorder)
    }

    private var connected: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Connecté : \(QGStore.email ?? "")", systemImage: "checkmark.circle")
            if let d = data {
                Text("\(d.openTodos.count) tâche(s) à faire · \(d.upcomingEvents.count) évènement(s) à venir")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if let last = QGStore.lastSync {
                Text("Dernière synchro : \(last.formatted(date: .omitted, time: .shortened))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button("Synchroniser") { sync() }.disabled(busy)
                Button("Se déconnecter", role: .destructive) {
                    QGStore.logout(); loggedIn = false; data = nil
                    WidgetCenter.shared.reloadAllTimelines()
                }
            }
            Text("Ajoute les widgets : clic droit sur le bureau → « Modifier les widgets… » → cherche « QG ».")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func login() {
        busy = true; message = nil
        Task {
            do {
                try await QGAPI.login(email: email, password: password)
                password = ""
                data = try await QGAPI.refresh()
                loggedIn = true
                WidgetCenter.shared.reloadAllTimelines()
            } catch { message = error.localizedDescription }
            busy = false
        }
    }

    private func sync() {
        busy = true; message = nil
        Task {
            do {
                data = try await QGAPI.refresh()
                WidgetCenter.shared.reloadAllTimelines()
                message = "À jour."
            } catch { message = error.localizedDescription }
            busy = false
        }
    }
}
