import BackgroundTasks
import Foundation
import os
import OrbitalCore
import UIKit
import UserNotifications

/// SD-A (4 dic 2026): emparejar el iPhone con un PIN dentro de Orbital, sin StikDebug. El motor (OrbitalJIT) anuncia la app en la
/// red local; Fer la toca en Ajustes › Privacidad y seguridad › Modo desarrollador y escribe el PIN de 6 cifras que Orbital le
/// enseña. Mientras él está en Ajustes la app queda atrás, así que la sostiene una tarea continua (`BGContinuedProcessingTask`)
/// que avisa avance cada segundo (si no, iOS la cancela y corta el emparejamiento) y lleva el PIN en su título; el PIN también
/// llega en una notificación. El archivo que sale se guarda en el llavero (`RapidMode.savePairingFile`). Solo en Ultra, en el
/// iPhone. `-demo-pin ok|tiempo|red` finge el motor en el simulador. Los pasos y los textos viven en `PinPairing` (OrbitalCore).
@MainActor @Observable final class PinPairingRunner {
    static let shared = PinPairingRunner()

    private(set) var step: PinPairing.Step = .idle
    /// En la demo no hay llavero: «Listo» solo cambia la sección (`RapidModeProbe` lo lee).
    nonisolated static var demoPaired: Bool {
        get { demoPairedBox.withLock { $0 } }
        set { demoPairedBox.withLock { $0 = newValue } }
    }
    private nonisolated static let demoPairedBox = OSAllocatedUnfairLock(initialState: false)

    /// Debe estar en `BGTaskSchedulerPermittedIdentifiers` de `project.yml` (y empezar con el id de la app).
    nonisolated static let identifier = "mx.iracheta.orbital.pairing.pin"
    private static let seconds: Int64 = Int64(PinPairing.waitLimit)

    private var task: ContinuedTask?
    private var registered = false
    private var ticker: Task<Void, Never>?
    private var cancelledByUser = false
    private var demo: String? { Demo.value(after: "-demo-pin") }

    /// El motor, si sabe emparejar. Uno anterior (sin `emparejar`) carga pero no sirve para esto.
    private static var engine: OrbitalModoRapido? {
        guard case .success(let object)? = InsideEngines.principal(of: "OrbitalJIT"), let engine = object as? OrbitalModoRapido,
              engine.emparejar != nil else { return nil }
        return engine
    }

    var isRunning: Bool { step.isRunning }

    /// Vuelve a «nada en curso» (al cerrar la hoja tras un éxito o un fallo).
    func reset() { if !step.isRunning { step = .idle } }

    func start() {
        guard !step.isRunning else { return }
        cancelledByUser = false
        step = .starting
        if let demo { return runDemo(demo) }
        guard let engine = Self.engine else { return finish(.failed(.noEngine)) }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        keepAlive()
        engine.emparejar?(nombre: "Orbital", pin: { pin in
            Task { @MainActor in self.gotPin(pin) }
        }, terminado: { data, error in
            Task { @MainActor in self.engineFinished(data, error) }
        })
        // El anuncio tarda un instante: desde aquí Fer ya puede ir a Ajustes.
        Task { _ = await Task.nap(for: .seconds(1)); if self.step == .starting { self.step = .waitingForSettings; self.refreshTask() } }
    }

    func cancel() {
        guard step.isRunning else { return }
        cancelledByUser = true
        if demo != nil { return finish(.failed(.cancelled)) }
        if let engine = Self.engine { engine.cancelarEmparejamiento?() } else { finish(.failed(.cancelled)) }
    }

    // MARK: - Lo que dice el motor

    private func gotPin(_ pin: String) {
        let next = PinPairing.step(afterPin: pin, from: step)
        guard next != step else { return }
        step = next
        refreshTask()
        notify(PinPairing.taskText(for: next))
    }

    private func engineFinished(_ data: Data?, _ error: String?) {
        switch PinPairing.step(afterFinish: data, error: error, cancelledByUser: cancelledByUser) {
        case .saving:
            step = .saving
            refreshTask()
            finish(data.map { RapidMode.savePairingFile($0) } == true ? .done : .failed(.notSaved))
        case let result: finish(result)
        }
    }

    private func finish(_ result: PinPairing.Step) {
        step = result
        ticker?.cancel(); ticker = nil
        if let task {
            task.progress.completedUnitCount = task.progress.totalUnitCount
            task.setTaskCompleted(success: result == .done)
        }
        task = nil
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["pairing.pin"])
    }

    // MARK: - Mantener viva la app mientras Fer está en Ajustes

    private func keepAlive() {
        if !registered {
            registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.identifier, using: .main) { task in
                MainActor.assumeIsolated { self.taskStarted(task) }
            }
        }
        #if !targetEnvironment(macCatalyst)
        let text = taskStrings(PinPairing.taskText(for: .starting))
        let request = BGContinuedProcessingTaskRequest(identifier: Self.identifier, title: text.title, subtitle: text.subtitle)
        request.strategy = .fail
        // Sin tarea continua (iOS no la da) quedan unos 30 s con la app atrás: el emparejamiento sigue mientras Fer esté aquí.
        do { try BGTaskScheduler.shared.submit(request) } catch { NSLog("Orbital: sin tarea continua para emparejar (%@)", String(describing: error)) }
        #endif
    }

    private func taskStarted(_ task: BGTask) {
        guard let task = task as? ContinuedTask, step.isRunning else { return task.setTaskCompleted(success: false) }
        self.task = task
        task.progress.totalUnitCount = Self.seconds
        task.progress.completedUnitCount = 0
        // iOS la corta (la cancelas en su actividad): es cancelar.
        task.expirationHandler = { Task { @MainActor in self.taskExpired() } }
        refreshTask()
        // Que avance de verdad cada segundo: iOS cancela las tareas continuas que no avisan avance.
        ticker?.cancel()
        ticker = Task { @MainActor in
            while !Task.isCancelled, let task = self.task, task.progress.completedUnitCount < Self.seconds - 1 {
                guard await Task.nap(for: .seconds(1)) else { return }
                if Task.isCancelled { return }
                self.task?.progress.completedUnitCount += 1
            }
        }
    }

    private func taskExpired() {
        task = nil
        ticker?.cancel(); ticker = nil
        if step.isRunning { cancel() }
    }

    private func refreshTask() {
        let text = taskStrings(PinPairing.taskText(for: step))
        task?.updateTitle(text.title, subtitle: text.subtitle)
    }

    private func taskStrings(_ text: PinPairing.TaskText) -> (title: String, subtitle: String) {
        let language = AppEnvironment.shared.services.appSettings.uiLanguage
        let title = Strings.tr(text.titleKey, language: language)
        return (text.pin.map { String(format: title, $0) } ?? title, Strings.tr(text.subtitleKey, language: language))
    }

    /// El PIN también llega como notificación (la burbuja de arriba puede no verse en todos los iPhone).
    private func notify(_ text: PinPairing.TaskText) {
        guard text.pin != nil else { return }
        let strings = taskStrings(text)
        let content = UNMutableNotificationContent()
        content.threadIdentifier = Self.identifier
        content.title = strings.title
        content.body = strings.subtitle
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "pairing.pin", content: content, trigger: nil))
    }

    // MARK: - La demo (simulador)

    private func runDemo(_ mode: String) {
        Task { @MainActor in
            @MainActor func wait(_ seconds: Double) async -> Bool {
                _ = await Task.nap(for: .seconds(seconds))
                return step.isRunning
            }
            guard await wait(1.2) else { return }
            step = .waitingForSettings
            guard await wait(3) else { return }
            switch mode {
            case "tiempo": finish(.failed(.timedOut))
            case "red": finish(.failed(.network))
            default:
                gotPin("123456")
                guard await wait(3) else { return }
                step = .saving
                guard await wait(1) else { return }
                Self.demoPaired = true
                finish(.done)
            }
        }
    }
}

#if targetEnvironment(macCatalyst)
/// La Mac no tiene tareas continuas (`BGContinuedProcessingTask`): la app sigue viva atrás igual. Nunca se crea; solo deja que
/// el mismo código compile en las dos.
private protocol ContinuedWork: BGTask {
    var progress: Progress { get }
    func updateTitle(_ title: String, subtitle: String)
}
private typealias ContinuedTask = any ContinuedWork
#else
private typealias ContinuedTask = BGContinuedProcessingTask
#endif
