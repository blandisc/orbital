import OrbitalCore
import OrbitalPartidas
import SwiftUI

/// «Terminar y volver» con tope (15 dic 2026). Orbital deja la orden en el buzón y abre la app de consola; si en
/// `EsperaDeTerminar.plazo` no la toma (una app de antes, o iOS no la abrió), o la toma y no cierra el juego, Orbital no se
/// queda esperando ni dice «va a la TV»: dice qué pasó y ofrece abrirla para salir desde su pausa. Esa compilación ya no
/// recibe «Terminar y volver» (`FinishSilence`), y el juego que pediste con otro abierto se abre en cuanto la app diga que
/// el otro se cerró (`pendingAsk`).
extension GameSession {
    /// Empieza a esperar el acuse, y se revisa al vencerse el plazo (y al volver a Orbital, `returned`).
    func waitForFinish(_ game: GameItem, motor: String, env: AppEnvironment) {
        finishWait = (EsperaDeTerminar(motor: motor, juego: game.id), game)
        scheduleFinishCheck(after: EsperaDeTerminar.plazo, env: env)
    }

    private func scheduleFinishCheck(after seconds: TimeInterval, env: AppEnvironment) {
        finishCheck?.cancel()
        finishCheck = Task { [weak self] in
            guard await Task.nap(for: .milliseconds(Int(seconds * 1000) + 300)), let self, self.finishWait != nil else { return }
            if !self.checkFinish(env: env) { self.welcomeBack(env: env); self.continueAsked() }
        }
    }

    /// Cómo va «Terminar y volver». true: todavía no se volvió de jugar (espera, o no contestó y `noAnswer` lo dice), así que
    /// nada de «subiendo a la TV». `silent`: ya se sabe que no contestó (iOS no la abrió, o llegó su pausa en lugar de cerrar).
    @discardableResult func checkFinish(env: AppEnvironment, silent: Bool = false) -> Bool {
        guard let current = finishWait else { return false }
        let wait = current.wait, game = current.game
        let (pending, salida, info) = Self.finishInputs(wait.motor)
        let estado = silent ? .sinRespuesta(deAntes: false) : wait.estado(ordenPendiente: pending, salida: salida, info: info)
        switch estado {
        case .esperando(let quedan):
            scheduleFinishCheck(after: quedan, env: env)
            return true
        case .cumplida:
            finishWait = nil; finishCheck?.cancel()
            FinishSilence.forget(wait.motor)
            return false
        case .sinRespuesta(let old):
            finishWait = nil; finishCheck?.cancel()
            Buzon.quitarOrden(motor: wait.motor)   // que una versión nueva no lo cierre por sorpresa después
            FinishSilence.remember(wait.motor, info: info)
            awayPause = nil
            noAnswer = FinishNoAnswer(game: game, asked: pendingAsk?.game, old: old)
            return true
        }
    }

    /// Lo que dejó la app de consola. `-demo-terminar calla|vieja` lo finge: la orden sigue sin tomar; «vieja» además abrió
    /// y dijo una versión que no sabe terminar.
    private static func finishInputs(_ motor: String) -> (pending: Bool, salida: SalidaDeJuego?, info: MotorInfo?) {
        #if DEBUG
        if let fake = Demo.value(after: "-demo-terminar") {
            var info = MotorInfo(version: "1.0", compilacion: "1", vence: nil)
            info.puede = MotorInfo.todo
            return (true, nil, fake == "vieja" ? info : nil)
        }
        #endif
        return (Buzon.hayOrden(motor: motor), SalidaDeJuego.leer(motor: motor), MotorInfo.leer(motor: motor))
    }

    /// El juego que pediste con otro abierto: en cuanto la app dice que el otro se cerró, se abre (el telón espera
    /// «Guardando tu partida…» si todavía lo manda). Se olvida pasado `DS.Games.askedKeepFor`.
    func continueAsked() {
        guard let ask = pendingAsk, finishWait == nil, noAnswer == nil, open == nil else { return }
        guard Date().timeIntervalSince(ask.since) < DS.Games.askedKeepFor else { pendingAsk = nil; return }
        guard let motor = ask.game.phoneGame?.engine.id, let salida = SalidaDeJuego.leer(motor: motor),
              salida.cuando >= ask.since, salida.como != .jugando else { return }
        pendingAsk = nil
        play(ask.game)
    }

    /// «Abrir Orbital Xbox» en el aviso: de vuelta a la app, donde el juego sigue abierto, para salir desde su pausa.
    func openAfterNoAnswer(_ what: FinishNoAnswer) {
        noAnswer = nil
        if let asked = what.asked { pendingAsk = (asked, .now) }
        resumeAway(what.game)
    }

    /// «Seguir en Orbital»: te quedas aquí; el juego sigue abierto allá y el que habías pedido ya no se abre solo.
    func stayAfterNoAnswer() {
        noAnswer = nil
        pendingAsk = nil
        leaveAwayQuietly()
    }
}

/// La app de consola no contestó «Terminar y volver».
struct FinishNoAnswer: Identifiable {
    let game: GameItem
    /// El juego que pediste con este abierto: se abre al volver, cuando la app diga que este se cerró.
    let asked: GameItem?
    /// Abrió y dijo ser una versión que no sabe terminar desde Orbital.
    let old: Bool
    var id: String { game.id }

    @MainActor static func card(_ what: FinishNoAnswer, session: GameSession, env: AppEnvironment) -> ChoiceCard {
        let app = Text(verbatim: what.game.phoneGame?.engine.name ?? "")
        let then = what.asked.map { Text(" Al volver se abre «\(Text(verbatim: $0.title))».") } ?? Text(verbatim: "")   // no-es-título: el juego
        let detail = what.old
            ? Text("No sabe terminar el juego desde Orbital. Sal desde su pausa y tu avance va a la TV. Se actualiza desde tu Mac, con el iPhone cerca.\(then)")
            : Text("El juego sigue abierto allá. Sal desde su pausa y tu avance va a la TV.\(then)")
        let art = (what.game.art.hero ?? what.game.art.cover)?.absoluteString
        return ChoiceCard(title: what.old ? Text("\(app) es de antes") : Text("\(app) no contestó"),   // no-es-título: la app de consola
                          detail: detail, art: art,
                          primary: ChoiceAction(id: "game-finish-open", title: Text("Abrir \(app)"), symbol: "arrow.up.forward.app") {   // no-es-título: la app de consola
                              session.openAfterNoAnswer(what)
                          },
                          options: [ChoiceAction(id: "game-finish-stay", title: Text("Seguir en Orbital"), symbol: "house") {
                              session.stayAfterNoAnswer()
                          }],
                          id: "game-finish-no-answer")
    }
}

/// La compilación de una app de consola que no contestó «Terminar y volver», guardada en el iPhone por motor.
enum FinishSilence {
    private static func key(_ motor: String) -> String { "games.finishSilence.\(motor)" }

    static func blocks(_ motor: String) -> Bool {
        guard let data = UserDefaults.standard.data(forKey: key(motor)),
              let silencio = try? JSONDecoder().decode(EsperaDeTerminar.Silencio.self, from: data) else { return false }
        return silencio.vale(para: info(motor))
    }

    static func remember(_ motor: String, info: MotorInfo?) {
        if let data = try? JSONEncoder().encode(EsperaDeTerminar.Silencio(de: info ?? Self.info(motor))) {
            UserDefaults.standard.set(data, forKey: key(motor))
        }
    }

    static func forget(_ motor: String) { UserDefaults.standard.removeObject(forKey: key(motor)) }

    /// En la demostración no hay app que diga su versión: la falsa de `-demo-terminar` (la misma siempre).
    private static func info(_ motor: String) -> MotorInfo? {
        #if DEBUG
        if Demo.value(after: "-demo-terminar") != nil { return MotorInfo(version: "1.0", compilacion: "1", vence: nil) }
        #endif
        return MotorInfo.leer(motor: motor)
    }
}
