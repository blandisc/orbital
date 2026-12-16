import SwiftUI
import UserNotifications
import OrbitalCore
import OrbitalModels

/// Modo acompañante (una hoja, como el control: se abre desde el accesorio mientras juegas en la consola): la tarjeta del
/// juego y, debajo, un carrusel con la consola,
/// la guía, tus notas, el temporizador y, en juegos de emulador, sus controles. Avisa en el iPhone cuando la batería de la
/// consola baja, cuando se cumple el temporizador y 10 minutos antes de que un juego en pausa se cierre solo.
struct GameCompanionView: View {
    var tvNow: ModelObserver<TVNowModel>
    let game: OrbitalRemote.Game
    @Environment(AppEnvironment.self) private var env
    @State private var notes = ""
    /// Las notas se guardan al dejar de teclear (no en cada tecla) y, al cerrar, lo que faltaba.
    @State private var notesWriter = DebouncedWrite<String>()
    @State private var timerEnds: Date?

    var body: some View {
        let m = tvNow.model
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            GameNowCard(game: game, busy: m.busy,
                        onResume: { Task { await m.game("resume") } },
                        onHome: { Task { await m.game("home") } },
                        onClose: { Task { await m.game("close") } })
                .padding(.horizontal, DS.Space.gutter)
            ScrollView(.horizontal, showsIndicators: false) {   // sin flechas: paneles de la consola
                LazyHStack(alignment: .top, spacing: DS.Space.s2) {
                    ConsoleStatePanel(state: m.console,
                                      setPower: { mode in Task { await m.setConsole(powerMode: mode) } },
                                      closeApp: { app in Task { await m.setConsole(closeApp: app) } })
                    GuidePanel(game: game)
                    NotesPanel(text: $notes)
                    TimerPanel(endsAt: timerEnds, start: startTimer, cancel: cancelTimer)
                    if ControlsPanel.supports(game.system) { ControlsPanel(system: game.system) }
                }
                .scrollTargetLayout()
            }
            .rowEdge(.bleeds)   // lo que crece al picarlo (o al dejarlo apretado) no se corta en la orilla del listón
            .contentMargins(.horizontal, DS.Space.gutter, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
        }
        .task(id: game.id) {
            notesWriter.flush()   // lo del juego anterior, antes de leer el nuevo
            notes = env.services.kv.data(notesKey).flatMap { String(data: $0, encoding: .utf8) } ?? ""
            timerEnds = env.services.kv.data(timerKey).flatMap { try? JSONDecoder().decode(Date.self, from: $0) }
            await m.refreshConsole()
        }
        .onChange(of: notes) { _, text in
            let kv = env.services.kv, key = notesKey
            notesWriter.schedule(text) { kv.set(key, data: $0.data(using: .utf8)) }
        }
        .onDisappear { notesWriter.flush() }
    }

    private var notesKey: String { "game-notes.\(game.id)" }
    private var timerKey: String { "game-timer.\(game.id)" }

    // MARK: avisos
    private func startTimer(_ minutes: Int) {
        let ends = Date().addingTimeInterval(Double(minutes) * 60)
        timerEnds = ends
        env.services.kv.set(timerKey, data: try? JSONEncoder().encode(ends))
        notify(id: timerKey, title: Strings.tr("Se cumplió tu tiempo", language: language),
               body: String(format: Strings.tr("Llevas %@ en %@.", language: language), Strings.duration(minutes), game.title), at: ends)
    }

    private func cancelTimer() {
        timerEnds = nil
        env.services.kv.set(timerKey, data: nil)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [timerKey])
    }

    private var language: String { env.services.appSettings.uiLanguage }

    private func notify(id: String, title: String, body: String, at: Date?) {
        CompanionAlerts.notify(id: id, title: title, body: body, at: at)
    }
}

/// Los avisos del modo acompañante, con la hoja abierta o no (los vigila la app entera, no la hoja): batería baja de la
/// consola y diez minutos antes de que un juego en pausa se cierre solo.
@MainActor
enum CompanionAlerts {
    /// El principio del id del aviso de batería (con la app abierta, iOS no lo enseña: ya lo dice la app).
    nonisolated static let batteryPrefix = "game-battery-warned."

    /// A la batería baja de la consola, una vez por juego: vibración y aviso.
    static func warnBattery(_ env: AppEnvironment, game: OrbitalRemote.Game, percent: Int?, plugged: Bool) {
        guard let percent, !plugged, percent <= DS.Companion.lowBattery else { return }
        let key = "\(batteryPrefix)\(game.id).\(Int(game.started?.timeIntervalSince1970 ?? 0))"
        guard env.services.kv.data(key) == nil else { return }
        env.services.kv.set(key, data: Data([1]))
        let language = env.services.appSettings.uiLanguage
        env.notify(format: "A la consola le queda %lld %%", percent, detail: "Conéctala antes de que se apague", tone: .warn)
        notify(id: key, title: Strings.tr("Batería baja en la consola", language: language),
               body: String(format: Strings.tr("Queda un %lld %%. Conecta la consola a la corriente.", language: language), percent), at: nil)
    }

    /// Cerraste el juego (o cambiaste a otro): su temporizador ya no suena (antes llegaba «Se cumplió tu tiempo» de un juego
    /// cerrado, 30 nov 2026).
    static func endTimers(_ env: AppEnvironment, keeping game: OrbitalRemote.Game?) {
        let center = UNUserNotificationCenter.current(), kv = env.services.kv
        let keep = game.map { "game-timer.\($0.id)" }
        Task {
            let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("game-timer.") && $0 != keep }
            center.removePendingNotificationRequests(withIdentifiers: old)
            for id in old { kv.set(id, data: nil) }
        }
    }

    /// Diez minutos antes de que un juego en pausa se cierre solo (sin pausa, nada pendiente).
    static func scheduleCloseWarning(_ env: AppEnvironment, game: OrbitalRemote.Game?) {
        let center = UNUserNotificationCenter.current()
        // Sin juego (lo cerraste) o sin pausa: el aviso pendiente se quita (antes llegaba «se va a cerrar» de un juego ya cerrado).
        let keep = game.map { "game-closing.\($0.id)" }
        Task {
            let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("game-closing.") && $0 != keep }
            center.removePendingNotificationRequests(withIdentifiers: old)
        }
        guard let game else { return }
        let id = "game-closing.\(game.id)"
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard let at = game.closeWarning(lead: DS.Companion.closeWarning) else { return }
        let language = env.services.appSettings.uiLanguage
        notify(id: id, title: Strings.tr("El juego se va a cerrar", language: language),
               body: String(format: Strings.tr("%@ se cerrará en 10 minutos si sigue en pausa.", language: language), game.title),
               at: at)
    }

    static func notify(id: String, title: String, body: String, at: Date?) {
        let center = UNUserNotificationCenter.current()
        Task {
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
            let content = UNMutableNotificationContent()
            content.title = title; content.body = body; content.sound = .default
            content.threadIdentifier = "juegos"
            let seconds = max(1, (at ?? Date()).timeIntervalSinceNow)
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)))
        }
    }
}
