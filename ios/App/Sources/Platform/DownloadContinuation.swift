import BackgroundTasks
import Foundation
import UIKit
import OrbitalCore

#if !targetEnvironment(macCatalyst)
/// Que las descargas sigan a toda velocidad con la app cerrada: una tarea continua de iOS 26 (`BGContinuedProcessingTask`).
/// Se pide con la app a la vista cuando empieza a bajar algo; mientras dura, la app sigue viva en segundo plano y el carril
/// rápido del transporte (`BackgroundDownloadTransport`) no se suelta. iOS enseña su avance en su propia actividad y ahí la
/// puedes cancelar; si la cancelas o iOS la corta (poca batería, memoria), lo que falta pasa a la sesión de segundo plano
/// (más lenta) sin perder lo bajado.
@MainActor
final class DownloadContinuation {
    /// Debe estar en `BGTaskSchedulerPermittedIdentifiers` de `project.yml` (y empezar con el id de la app).
    static let identifier = "mx.iracheta.orbital.downloads.keep"

    private var task: BGContinuedProcessingTask?
    private var submitted = false
    private var registered = false
    /// Las descargas de esta tanda (las terminadas cuentan completas: el avance no se regresa al acabar una).
    private var batch: Set<String> = []
    /// Lo último de la cola de películas y series, y los juegos que bajan ahora (1 dic 2026: los juegos también siguen a
    /// toda velocidad al salir de la app; antes solo las películas).
    private var lastItems: [DownloadItem] = []
    private var games: [String: GameProgress] = [:]
    struct GameProgress { let title: String; let written: Int64; let expected: Int64 }
    /// Lo que hace la app cuando la tarea arranca (el carril rápido, aunque ya te hayas ido) y cuando se acaba antes de tiempo
    /// (lo que falta pasa al carril de segundo plano).
    var onStarted: () async -> Void = {}
    var onExpired: () async -> Void = {}
    /// Se acabó (terminó, la cancelaste o iOS la cortó): la actividad de Orbital puede volver.
    var onEnded: () async -> Void = {}
    /// Se pidió la tarea y iOS ya enseña su aviso («Empezando…»): la actividad de Orbital se quita desde ahora, no hasta que
    /// arranque (Fer, 15 dic 2026: «tenemos dos notificaciones… una aparece en espera»). Si iOS no la da, vuelve.
    var onRequested: () async -> Void = {}
    var language: () -> String = { "es" }

    /// ¿Está corriendo? (la app al irse a segundo plano no suelta el carril rápido). Pedida pero sin arrancar no cuenta: si iOS
    /// no la arranca, las descargas no se quedan en un carril que se congela con la app suspendida.
    var isRunning: Bool { task != nil }
    var mediaActivity: Bool {
        (task != nil || submitted) && lastItems.contains { $0.state == .downloading || $0.state == .queued }
    }

    /// Cada cambio de la cola: con algo bajando y la app a la vista, se pide la tarea; sin nada pendiente, se termina.
    func update(_ items: [DownloadItem]) {
        lastItems = items
        refresh()
    }

    /// Un juego que baja (`downloading`) o que ya no (terminó, pausa, falla): cuenta en la misma tarea que las películas.
    func updateGame(_ id: String, title: String, written: Int64, expected: Int64, downloading: Bool) {
        if downloading { games[id] = GameProgress(title: title, written: written, expected: expected) } else { games[id] = nil }
        refresh()
    }

    private func refresh() {
        let pending = lastItems.filter { $0.state == .downloading || $0.state == .queued }
        guard !pending.isEmpty || !games.isEmpty else { return finish(success: true) }
        batch.formUnion(pending.map(\.id))
        if let task { return report(lastItems, to: task) }
        guard !submitted, UIApplication.shared.applicationState == .active else { return }
        submit(title: pending.first?.title ?? games.values.first?.title ?? "")
    }

    private func submit(title: String) {
        if !registered {
            registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.identifier, using: .main) { [weak self] task in
                MainActor.assumeIsolated { self?.started(task) }
            }
        }
        let request = BGContinuedProcessingTaskRequest(identifier: Self.identifier, title: Self.title(title, language: language()),
                                                       subtitle: Strings.tr("Empezando…", language: language()))
        request.strategy = .fail   // si iOS no puede ahora, no se forma para después: sigue el carril de segundo plano
        // Si iOS no la da (en el simulador nunca; en el iPhone, sin recursos), no se vuelve a pedir en esta tanda.
        submitted = true
        do {
            try BGTaskScheduler.shared.submit(request)
            DownloadTimeline.event("tarea de iOS: pedida")
            Task { await onRequested() }
            // Pedida pero sin arrancar en unos segundos: iOS no la va a dar; la de Orbital vuelve para que haya un aviso.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(10))
                guard let self, self.task == nil, self.submitted else { return }   // ya terminó (rápida): su aviso ya volvió
                DownloadTimeline.event("tarea de iOS: no llegó en 10 s, vuelve el aviso de Orbital")
                await self.onEnded()
            }
        } catch { NSLog("Orbital: sin tarea continua para las descargas (%@)", String(describing: error)) }
    }

    private func started(_ task: BGTask) {
        guard let task = task as? BGContinuedProcessingTask else { return task.setTaskCompleted(success: false) }
        self.task = task
        DownloadTimeline.event("tarea de iOS: empezó")
        task.progress.totalUnitCount = Self.units
        Task { await onStarted() }
        // iOS la vence (le pareció atorada): se le contesta en ese momento, no después de mover las descargas de carril (lo
        // que tardaba ese cambio hacía que iOS la diera por fallida y avisara «error»), y la próxima tanda puede pedir otra
        // (15 dic 2026, Fer: «siempre aparece un error descargando… a veces se traba en los últimos segundos»).
        task.expirationHandler = { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.task != nil else { return }
                DownloadTimeline.event("tarea de iOS: la venció iOS (le pareció atorada)")
                self.task = nil
                self.submitted = false
                task.setTaskCompleted(success: false)
                Task { await self.onExpired(); await self.onEnded() }
            }
        }
    }

    /// Nada pendiente: se acaba la tarea y la siguiente descarga que pidas pide otra.
    private func finish(success: Bool) {
        // El último texto del aviso de iOS se queda a la vista al cerrarlo: antes decía el avance anterior («340 MB / 342 MB»)
        // aunque ya hubiera terminado (Fer, 15 dic 2026). Se pone al día primero: lo terminado cuenta completo (100 %).
        if success, let task { report(lastItems, to: task) }
        batch = []
        submitted = false
        guard let task else { return }
        DownloadTimeline.event("tarea de iOS: terminada (\(success ? "bien" : "con falla"))")
        task.progress.completedUnitCount = task.progress.totalUnitCount
        task.setTaskCompleted(success: success)
        self.task = nil
        Task { await onEnded() }
    }

    /// El avance de la tanda en la actividad de iOS («Dune» · «62% · 5.3 GB / 8.5 GB»). Que avance de verdad
    /// importa: iOS corta primero las tareas que parecen atoradas.
    private func report(_ items: [DownloadItem], to task: BGContinuedProcessingTask) {
        let mine = items.filter { batch.contains($0.id) }
        let expected = mine.reduce(Int64(0)) { $0 + max($1.expectedBytes ?? 0, $1.writtenBytes) }
            + games.values.reduce(Int64(0)) { $0 + max($1.expected, $1.written) }
        let written = mine.reduce(Int64(0)) { $0 + ($1.state == .done ? max($1.expectedBytes ?? 0, $1.writtenBytes) : $1.writtenBytes) }
            + games.values.reduce(Int64(0)) { $0 + $1.written }
        guard expected > 0 else { return }
        let fraction = min(1, Double(written) / Double(expected))
        task.progress.completedUnitCount = min(Self.units - 1, Int64(fraction * Double(Self.units)))
        let current = (items.first { $0.state == .downloading } ?? mine.first { $0.state != .done })?.title ?? games.values.first?.title
        let size = ByteSize.text(written, language: language()) + " / " + ByteSize.text(expected, language: language())
        // Varias a la vez (películas y juegos): «Mario Kart 8 +1», con el avance de todas juntas.
        let others = Set(items.filter { $0.state == .downloading || $0.state == .queued }.map(\.metaID)).count + games.count - 1
        let title = current.map { Self.title($0, language: language()) + (others > 0 ? " +\(others)" : "") } ?? task.title
        let detail = fraction >= 1 ? Strings.tr("Guardando…", language: language()) : "\(Int(fraction * 100))% · \(size)"
        task.updateTitle(title, subtitle: detail)
    }

    private static func title(_ name: String, language: String) -> String { name.isEmpty ? Strings.tr("Descargas", language: language) : name }
    private static let units: Int64 = 1000
}

#else
@MainActor
final class DownloadContinuation {
    static let identifier = "mx.iracheta.orbital.downloads.keep"
    var onStarted: () async -> Void = {}
    var onExpired: () async -> Void = {}
    var onEnded: () async -> Void = {}
    var onRequested: () async -> Void = {}
    var language: () -> String = { "es" }
    var isRunning: Bool { false }
    var mediaActivity: Bool { false }
    func update(_ items: [DownloadItem]) {}
    func updateGame(_ id: String, title: String, written: Int64, expected: Int64, downloading: Bool) {}
}
#endif

extension AppEnvironment {
    /// El aviso de iOS vuelve a la app sin enlace. Respetar la reproducción y cualquier destino explícito.
    func resumeMediaDownloads() {
        guard downloadContinuation.mediaActivity, playing == nil, !ui.showingGuide,
              ui.openTab == nil, ui.pendingTitle == nil, !ui.openRemote else { return }
        guard ui.mayReturnToDownloads, !ui.remotePresented, !ui.seeingDownloads else { return }
        ui.downloadReturn = Task { @MainActor [weak self] in
            guard await Task.nap(for: DS.Motion.tabSettle), let self, ui.mayReturnToDownloads,
                  !ui.remotePresented, !ui.seeingDownloads, !ui.showingGuide, playing == nil,
                  UIApplication.shared.applicationState == .active, downloadContinuation.mediaActivity else { return }
            openTab = AppEnvironment.downloadsTab
        }
    }
}
