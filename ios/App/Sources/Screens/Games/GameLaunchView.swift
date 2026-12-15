import OrbitalCore
import OrbitalPartidas
import SwiftUI
import UIKit

/// Al tocar «Jugar». Con la app de su consola (IJ1-A, UX1-B): el telón, un momento de arte a pantalla completa con lo que
/// se sabe de tu partida, y luego abre la app del juego; Orbital te recibe al volver (`GameDetailView`). Si falta la app o
/// StikDebug, el telón dice qué falta en lugar de abrir. Sin app de consola (las pantallas de muestra, P12): la ruedita y el
/// juego de muestra (`GamePlayView`). `-demo-game-hold` se queda quieto para la captura.
struct GameLaunchView: View {
    let game: GameItem
    /// DL-A: si el motor está, jugar dentro de Orbital; false con «Abrir en Delta» (el respaldo).
    var inside = true
    let close: (GameExit?) -> Void
    @State private var ready = Demo.has("-demo-game-play")
    @State private var missing: GameMissing?
    /// Fase 5: elegiste «Jugar así» aunque la última vez abrió lento.
    @State private var slowOK = false
    @State private var rapidSheet = false
    /// Fase 6: jugaste aquí y en la TV sin juntarlas; antes de abrir se elige con cuál sigues (con sus fotos).
    @State private var saves: GameSaves?
    @State private var choosing = false
    @State private var chose = false
    /// DL-A: el juego abierto dentro de Orbital (con el motor de Delta), y su pausa.
    @State private var playing: InsideOpen?
    @State private var insidePaused = false
    /// JT-B: Orbital está preparando la app con su modo rápido (sin StikDebug).
    @State private var rapid = false
    /// JT-B: el modo rápido no llegó; el telón lo dice un momento y se abre como antes.
    @State private var rapidFailed = false
    /// TR-A: el color del arte (la fase, el brillo de la caja y el satélite), el fundido a negro, el destello y «tardando».
    @State private var tint = ArtTint()
    @State private var revealing = false
    /// Cada «Reintentar», «Jugar así» o partida elegida es un intento nuevo (`.task(id:)`).
    @State private var attempt = 0
    @State private var flash = 0.0
    @State private var slow = false
    /// Caducada: ya la abriste una vez para que diga su fecha nueva (`presentarse`). Al volver se revisa una sola vez.
    @State private var presented = false
    /// La app de consola todavía manda tu avance del juego anterior: «Guardando tu partida…» y se espera.
    @State private var saving = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppEnvironment.self) private var env
    /// El juego como va ahora (lo que tu Mac prepara cambia mientras el telón está abierto).
    private var live: GameItem? { GamesCatalog.shared.game(game.id) ?? game }

    var body: some View {
        if let playing {
            GameInsideView(game: game, playing: playing, accent: tint.colors?.accent ?? DS.brandMoon, exit: { close($0) }, paused: $insidePaused)
                .transition(.opacity)
        } else if let phone = game.phoneGame, !Demo.has("-demo-game-play") {
            curtain(phone)
        } else if ready {
            GamePlayView(game: game) { close($0) }
        } else {
            sample
        }
    }

    /// El telón (UX1-B), desde el 3 dic 2026 la pantalla de carga de la TV (TR-A, Fernando: «como la TV… que se vea igual de
    /// sofisticado»): el arte del juego difuminado de fondo y, encima, su fondo nítido con un velo de lectura (sin arte, el cielo
    /// de estrellas); la caja al centro en la órbita de la marca (`LaunchOrbit`); la fase en el color del arte («Abriendo…»), el
    /// nombre y la consola; una barra que barre (no un porcentaje) y, si tarda, lo dice. Al abrir, todo se funde a negro con un
    /// destello del color del juego y la app entra en ese negro.
    private func curtain(_ phone: PhoneGame) -> some View {
        let accent = tint.colors?.accent ?? DS.paper
        let hasArt = game.art.hero != nil || game.art.cover != nil
        return ZStack {
            Group {
                if hasArt {
                    GameArt(title: game.title, url: game.art.hero ?? game.art.cover, showsTitle: false)
                        .blur(radius: DS.Games.curtainBlur)
                    if let hero = game.art.hero { GameArt(title: game.title, url: hero, showsTitle: false) }
                    ArtVeil(kind: .full, strength: .deep)
                    DSGlow(tone: DS.backdropDeep, strength: DS.Opacity.dimmed)   // el velo de lectura, más oscuro al centro
                } else {
                    SkyField(dusk: false)
                }
            }
            .ignoresSafeArea()
            .opacity(revealing ? 0 : 1)
            DSGlow(tone: accent.mix(with: DS.paper, by: DS.Games.launchTailTint), strength: 1)   // el destello del salto
                .opacity(flash).ignoresSafeArea().allowsHitTesting(false)
            VStack(spacing: DS.Layout.betweenSubsections) {
                Spacer(minLength: DS.Space.s8)
                LaunchOrbit(coverWidth: DS.Games.curtainCover, coverAspect: game.console.boxAspect, accent: accent, revealing: revealing) {
                    GameArt(title: game.title, url: game.art.cover ?? game.art.hero, showsTitle: false, whole: true)
                }
                VStack(spacing: DS.Space.s2) {
                    if let phase = phase(phone) {
                        phase.recipe(.labelLarge, color: accent).contentTransition(.opacity)
                    }
                    TitleLogo(url: game.art.logo?.absoluteString, title: game.title, size: .hero, centered: true)
                        .fixedSize(horizontal: false, vertical: true)   // con letra muy grande, en dos renglones; nunca «Mario Kart 8…»
                    DataLine(parts: [String(localized: game.console.dataName)] + [game.playedWith].compactMap { $0 }, color: DS.onArtSecondary)
                }
                .opacity(revealing ? 0 : 1)
                status(phone).frame(maxWidth: DS.Games.curtainWidth).opacity(revealing ? 0 : 1)
                Spacer(minLength: DS.Space.s8)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, DS.Space.gutter)
        }
        .background(DS.backdropDeep)
        .onArt()   // sobre el arte, siempre la letra y el vidrio del modo oscuro (en claro, el nombre salía negro sobre negro)
        .overlay(alignment: .topLeading) {
            if !revealing {
                DSIconButton(symbol: "xmark", label: "Cerrar", size: .regular) { close(nil) }.shownKeyboardShortcut(.cancelAction).padding(DS.Space.gutter)
            }
        }
        .task { await tint.load(game.colorArt) }
        // Un solo intento a la vez y ligado al telón: al cerrarlo («No abrir», ✕) se cancela. Antes «Reintentar» o «Jugar así»
        // lanzaban tareas sueltas y el juego se abría aunque ya hubieras cerrado (revisión del 11 dic 2026).
        .task(id: attempt) { await open(phone) }
        // «Abrir Orbital Xbox» con el permiso vencido: al volver, una revisión (la app ya dijo su fecha nueva, si la tiene).
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, presented, case .expired? = missing { EngineVersions.refresh(); missing = nil; attempt += 1 }
        }
        // El modo rápido se revisa aquí mismo, sin salir del juego ni ir a otra app.
        .appSheet(isPresented: $rapidSheet) {
            NavigationStack { Form { RapidModeSection() }.dsInlineTitle("Modo rápido") }
        }
        // Sin cambio de fase en 8 s: «Está tardando más de lo normal» (como la TV), que no parezca colgada.
        .task(id: "\(rapid)\(rapidFailed)\(missing == nil)") {
            slow = false
            do { try await Task.sleep(for: DS.Games.launchSlowAfter) } catch { return }
            slow = true
        }
        .appSheet(isPresented: $choosing) {
            if let saves {
                GameConflictChoice(game: game, saves: saves) { cual in
                    choosing = false
                    guard let cual else { return }
                    saves.choose(cual); chose = true
                    attempt += 1
                }
            }
        }
    }

    /// La fase arriba del nombre, en el color del arte (la TV: «Abriendo», «Preparando…», «Listo»). Sin fase cuando falta algo
    /// o hay que elegir partida: ahí manda lo de abajo.
    private func phase(_ phone: PhoneGame) -> Text? {
        if revealing { return Text("Listo") }
        if missing != nil || (saves?.mustChoose == true && saves?.tv != nil && !chose) { return nil }
        if rapidFailed { return Text("No se pudo activar el modo rápido; abriendo como antes") }
        if saving { return Text("Guardando tu partida…") }
        if rapid { return Text("Preparando el modo rápido…") }
        if inside && InsideLaunch.ready(phone, console: game.console.id) { return Text("Abriendo el juego…") }
        return Text("Abriendo \(Text(verbatim: phone.engine.name))…")   // no-es-título: la app de consola
    }

    /// Si la app de consola todavía manda tu avance del juego anterior (`SalidaDeJuego.mandando`, de hace poco), se espera a
    /// que termine (o a `savingWaitFor`): un pedido nuevo la reabría y cortaba la subida.
    private func waitForSaving(_ phone: PhoneGame) async {
        func sending() -> Bool {
            guard let salida = SalidaDeJuego.leer(motor: phone.engine.id) else { return false }
            return salida.como == .mandando && Date().timeIntervalSince(salida.cuando) < 60
        }
        guard sending() else { return }
        withAnimation(DS.Motion.base(reduceMotion)) { saving = true }
        let until = ContinuousClock.now + DS.Games.savingWaitFor
        while sending(), ContinuousClock.now < until {
            guard await Task.nap(for: DS.Games.returnCheckEvery) else { break }
        }
        withAnimation(DS.Motion.base(reduceMotion)) { saving = false }
    }

    /// El juego está por entrar: todo se funde a negro con un destello del color del juego (la TV, `reveal()`).
    private func reveal() async {
        withAnimation(DS.Motion.tint(reduceMotion)) { revealing = true }
        if !reduceMotion {
            withAnimation(DS.Motion.base(reduceMotion)) { flash = DS.Games.launchFlashOpacity }
            do { try await Task.sleep(for: DS.Games.launchFlashPeak) } catch { return }
            withAnimation(DS.Motion.tint(reduceMotion)) { flash = 0 }
        }
        _ = await Task.nap(for: DS.Games.launchReveal)
    }

    /// Qué pasa ahora, debajo del nombre: lo que falta con su arreglo, elegir partida o «Abriendo…» con tu partida.
    @ViewBuilder private func status(_ phone: PhoneGame) -> some View {
        VStack(spacing: DS.Space.s4) {
            if let missing, case .slow = missing {
                GameMissingNote(missing: missing)
                // Fase 5: se avisa antes de abrir un juego lentísimo. Ajustes › Juegos › Modo rápido lo arregla; o se juega así.
                VStack(spacing: DS.Space.s2) {
                    Button { rapidSheet = true } label: { Label("Revisar el modo rápido", systemImage: "bolt").frame(maxWidth: .infinity) }
                        .dsPrimaryButton().dsControlSize(.large)
                    Button { self.missing = nil; slowOK = true; attempt += 1 } label: { Text("Jugar así").frame(maxWidth: .infinity) }
                        .dsSecondaryButton().dsControlSize(.large)
                }
            } else if let missing, case .rapid = missing {
                GameMissingNote(missing: missing)
                // En Ultra el arreglo es el modo rápido de Orbital (no StikDebug): se revisa aquí mismo, sin salir del juego.
                VStack(spacing: DS.Space.s2) {
                    Button { rapidSheet = true } label: { Label("Revisar el modo rápido", systemImage: "bolt").frame(maxWidth: .infinity) }
                        .dsPrimaryButton().dsControlSize(.large)
                        .accessibilityIdentifier("game-launch-rapid")
                    Button { self.missing = nil; attempt += 1 } label: { Label("Reintentar", systemImage: "arrow.clockwise").frame(maxWidth: .infinity) }
                        .dsSecondaryButton().dsControlSize(.large)
                }
            } else if let missing, case .expired(let engine) = missing {
                // Revisión del 15 dic 2026: «Reintentar» volvía a decir lo mismo. Puede que la fecha sea vieja (se reinstaló y
                // no se ha abierto): se abre una vez para que diga la suya; si de verdad venció, solo queda reinstalar.
                GameMissingNote(missing: missing)
                if !presented {
                    Button { presented = true; EngineSetupNote.openOnce(engine) } label: {
                        Label("Abrir \(Text(verbatim: engine.name))", systemImage: "arrow.up.forward.app").frame(maxWidth: .infinity)   // no-es-título: la app de consola
                    }
                    .dsPrimaryButton().dsControlSize(.large).accessibilityIdentifier("game-launch-present")
                }
                Button { close(nil) } label: { Text("Volver").frame(maxWidth: .infinity) }
                    .dsSecondaryButton().dsControlSize(.large)
            } else if let missing, case .engine(let engine) = missing, engine.isSwitchApp, let live {
                SwitchMissing(game: live, retry: { self.missing = nil; attempt += 1 }, close: { close(nil) })
            } else if let missing {
                GameMissingNote(missing: missing)
                // Fase 3: el camino de regreso. Instalaste la app o prendiste StikDebug: se vuelve a revisar aquí mismo.
                Button { self.missing = nil; attempt += 1 } label: {
                    Label("Reintentar", systemImage: "arrow.clockwise").frame(maxWidth: .infinity)
                }
                .dsPrimaryButton().dsControlSize(.large)   // el único arreglo es el principal
            } else if saves?.mustChoose == true, saves?.tv != nil, !chose {
                GameNewsLine(news: .waiting, shares: true)
                Button { choosing = true } label: { Text("Elegir con cuál sigues").frame(maxWidth: .infinity) }
                    .dsPrimaryButton().dsControlSize(.large)
            } else {
                LaunchSweep()
                if slow { Text("Está tardando más de lo normal").recipe(.secondary, color: DS.onArtSecondary).transition(.opacity) }
                GameNewsLine(news: GameSaveNews.from(phone.partida.flatMap { GameStates.shared.saves[$0] }, since: nil),
                             shares: phone.partida != nil)
                // Fernando, 3 dic 2026: «cuando picas iniciar un juego sin querer… un botoncito de cancelar». Mientras el telón
                // espera (antes de abrir la app), además de la ✕. También mientras se prepara el modo rápido (15 dic 2026): cerrar
                // quita el pedido del buzón y la app que el motor abra de todos modos regresa sola, sin arrancar el juego.
                if !rapidFailed {
                    Button { close(nil) } label: { Text("No abrir").frame(maxWidth: .infinity) }   // como el telón de la TV (TB-46); SB-1: nada de «Cancelar» a secas
                        .dsSecondaryButton().dsControlSize(.large)
                        .accessibilityIdentifier("game-launch-cancel")
                }
            }
        }
        .multilineTextAlignment(.center)
    }

    private func open(_ phone: PhoneGame) async {
        let started = ContinuousClock.now   // el telón cuenta desde «Jugar»: lo que tarde la partida ya es parte de él
        // DL-A: con el motor en la app y el juego bajado se juega aquí mismo (sin revisar que esté la app Delta).
        let here = inside && InsideLaunch.ready(phone, console: game.console.id)
        if !here, let found = GameMissing.check(phone, slowOK: slowOK, builtByMac: MacPrepared.here && (live?.prep?.step == .ready || MacPrepared.ids.contains(game.id))) { withAnimation(DS.Motion.base(reduceMotion)) { missing = found }; return }
        // Fase 6: si las dos avanzaron por separado, se elige aquí, con las fotos, antes de abrir (la app lo cumple al
        // abrir). Se le pregunta a la TV como mucho 3 s: si no contesta, se abre y la app junta como siempre.
        if let partida = phone.partida, !chose {
            let found = saves ?? GameSaves(partida: partida, motor: phone.engine.id, juego: phone.id)
            found.insideOrbital = here
            saves = found
            await found.load(espera: .seconds(3))
            // Solo con la TV contestando: sin ella la app tampoco podría cumplir la elección.
            if found.mustChoose, found.tv != nil { choosing = true; return }
        }
        guard !Demo.has("-demo-game-hold") else { return }
        if here { await openInside(phone, since: started); return }
        // Cerraste el telón o tocaste «No abrir»: no se abre nada (antes `try?` seguía y abría el juego igual).
        do { try await Self.curtainRest(since: started) } catch { return }
        let since = Date()
        // En el simulador no hay consolas: se finge el regreso (con `-demo-jit`, después de pasar por el modo rápido fingido).
        if Demo.has("-demo-engines"), Demo.value(after: "-demo-jit") == nil { await reveal(); close(.handedOff(since)); return }
        // Fase 2: el pedido va en el buzón y la dirección solo despierta a la app. Si el buzón no se pudo escribir, la
        // dirección de siempre (abre la app con el juego, sin «Volver a Orbital»), no una app que despierta sin saber qué abrir.
        var url = phone.openURL
        let request = PedidoDeJuego(juego: phone.id, abrir: phone.launchHint, nombre: game.title, partida: phone.partida,
                                    tinte: await GamePauseTint.forConsole(tint, art: game.colorArt))   // CL-C: la pausa de la consola, del color del juego
        if phone.engine.usesMailbox {
            await waitForSaving(phone)
            guard !Task.isCancelled else { return }
            await leaveArt(phone)
            do { try Buzon.dejar(request, motor: phone.engine.id) }
            catch { url = phone.launch }
        }
        // JT-B: con el pedido en el buzón, Orbital Ultra abre la app ya con el modo rápido (sin StikDebug). Un juego nunca deja
        // la pantalla negra esperando: si no quedó (el vigilante la cerró, sin VPN, tiempo), el telón lo dice y se abre como
        // antes, con el pedido otra vez en el buzón (la app pudo haberlo tomado).
        if url == phone.openURL, await RapidLaunch.applies(phone) {
            withAnimation(DS.Motion.base(reduceMotion)) { rapid = true }
            var outcome = await RapidLaunch.prepare(phone, request: request)
            guard !Task.isCancelled else { return }   // cerraste el telón: no se da por abierto
            // Un tropiezo de la VPN o del tiempo se reintenta una vez sola antes de abrir por el camino lento (10 dic 2026). La
            // app pudo haber tomado el pedido: vuelve al buzón antes (revisión del 14 dic 2026).
            if case .fallback(let why) = outcome, ["sin-vpn", "tiempo", "sin-imagen"].contains(why), !Task.isCancelled {
                RapidLaunch.trace("reintento tras \(why)")
                try? Buzon.dejar(request, motor: phone.engine.id)
                outcome = await RapidLaunch.prepare(phone, request: request)
                guard !Task.isCancelled else { return }
            }
            if outcome == .ready { rapid = false; close(.handedOff(since)); return }
            await whileAway()   // si la app se cerró, Orbital sigue atrás: se espera a que vuelvas para abrir
            withAnimation(DS.Motion.base(reduceMotion)) { rapidFailed = true; rapid = false }
            do { try await Task.sleep(for: DS.Games.rapidFallbackNotice) } catch { return }   // cerraste el telón
            do { try Buzon.dejar(request, motor: phone.engine.id) } catch { url = phone.launch }   // sin buzón, la dirección de siempre
        }
        guard !Task.isCancelled else { return }
        await reveal()
        if Demo.has("-demo-engines") { close(.handedOff(since)); return }
        guard !Task.isCancelled else { return }
        UIApplication.shared.open(url) { opened in
            Task { @MainActor in
                if opened { close(.handedOff(since)) } else { revealing = false; missing = .engine(phone.engine) }
            }
        }
    }

    /// UJ-2: el arte del telón junto al pedido, para que la app de consola abra con este mismo telón (sin arte, solo el nombre).
    private func leaveArt(_ phone: PhoneGame) async {
        var data: Data?
        if let url = game.art.cover ?? game.art.hero, let image = await ImagePipeline.shared.image(url, maxPixel: DS.Games.curtainArtPixels) {
            data = image.jpegData(compressionQuality: DS.Games.curtainArtQuality)
        }
        Buzon.dejarArte(data, motor: phone.engine.id)
    }

    /// Espera a que Orbital vuelva al frente (desde atrás no se puede abrir otra app).
    private func whileAway() async {
        while UIApplication.shared.applicationState != .active {
            do { try await Task.sleep(for: DS.Games.backInFrontPoll) } catch { return }
        }
    }

    /// DL-A: trae la partida de la TV (hasta 5 s, como hacía Delta) y abre el juego dentro.
    /// Lo que le falta al telón para durar `DS.Games.curtain` desde «Jugar» (antes se sumaba después de traer la partida:
    /// ~3 s aunque todo estuviera listo; 10 dic 2026).
    static func curtainRest(since start: ContinuousClock.Instant) async throws {
        let rest = DS.Games.curtain - (ContinuousClock.now - start)
        if rest > .zero { try await Task.sleep(for: rest) } else { try Task.checkCancellation() }
    }

    private func openInside(_ phone: PhoneGame, since started: ContinuousClock.Instant) async {
        let session = InsideLaunch.session(phone, console: game.console.id)
        async let engine: Void = InsideEngines.preload()   // el motor se lee del disco mientras llega la partida
        // JR (11 dic 2026): la partida de la TV tiene lo que dura el telón, no 5 s; si llega tarde, se juega con la de
        // aquí y lo que cambie se junta al salir (preguntando si cambiaron las dos).
        // Elegiste la de la TV: se espera a traerla (14 dic 2026, Kirby: abría con la del iPhone).
        // Y siempre que la TV contesta (la ficha se lo acaba de preguntar): hasta 8 s, con «No abrir»; si ya están juntas acaba
        // en cuanto compara. Con la TV callada, lo del telón, alargado si dentro de él la TV dice que trae una (Kirby, 14 dic).
        let choseTV = saves?.chosen == .tv
        await session?.partidas.antesDeJugar(espera: InsideGame.saveWait(curtainLeft: DS.Games.curtain - (ContinuousClock.now - started),
                                                                         choseTV: choseTV, tvAnswers: saves?.tv != nil),
                                             traer: InsideGame.chosenTVWait)
        // Cerraste el telón a media espera: la sincronización de esta partida no se queda corriendo sola.
        if Task.isCancelled { session?.partidas.detener(); return }
        await engine
        // Sin juego abierto, la sincronización de esta partida no se queda corriendo sola (revisión del 11 dic 2026).
        do { try await Self.curtainRest(since: started) } catch { session?.partidas.detener(); return }   // cerraste el telón
        guard let session, let open = InsideLaunch.open(session, onPause: { insidePaused = true }) else {
            session?.partidas.detener()
            missing = .engine(phone.engine); return   // el motor no lo abrió: el arreglo es la app de la consola
        }
        await reveal()
        // El telón ya está en negro: el juego entra ahí sin corte (su asentarse lo hace GameInsideView).
        withAnimation(DS.Motion.base(reduceMotion)) { playing = InsideOpen(open: open, session: session) }
    }

    /// Las pantallas de muestra (P12): la ruedita mientras «trae tu partida».
    private var sample: some View {
        ZStack {
            GameArt(title: game.title, showsTitle: false).opacity(DS.Opacity.faint).ignoresSafeArea()
            VStack(spacing: DS.Space.s4) {
                ProgressView().dsControlSize(.large).tint(DS.paper)   // ds-exception: la carga de un juego va a pantalla completa sobre su portada, como la del reproductor
                Text(game.title).recipe(.title, color: DS.paper)
                Text(game.save == .notShared ? "Abriendo el juego…" : "Trayendo tu partida de la TV…").recipe(.secondary, color: DS.onArtSecondary)
            }
            .multilineTextAlignment(.center)
            .padding(DS.Space.gutter)
        }
        .background(DS.backdropDeep)
        .overlay(alignment: .topLeading) {
            DSIconButton(symbol: "xmark", label: "Cerrar", size: .regular) { close(nil) }.shownKeyboardShortcut(.cancelAction).padding(DS.Space.gutter)
        }
        .task {
            guard !Demo.has("-demo-game-hold") else { return }
            _ = await Task.nap(for: DS.Games.demoLaunch)
            ready = true
        }
    }
}

/// Lo que falta para abrir un juego: su app o StikDebug (el modo rápido). El telón lo dice en lugar de abrir.
enum GameMissing: Equatable {
    /// `slow`: la última vez su app abrió sin el modo rápido (fase 5, lo anota la app en la carpeta compartida).
    /// `rapid`: en Ultra, al modo rápido de Orbital le falta un paso y no hay StikDebug (el arreglo es el modo rápido).
    /// `expired`: el permiso de Apple de su app se acabó (ya no abre; se reinstala desde la Mac).
    case engine(GameEngine), stikDebug, slow(GameEngine), rapid(RapidMode.Problem), expired(GameEngine)

    /// `builtByMac`: tu Mac ya armó e instaló este juego de Switch (su pedido quedó «lista»).
    @MainActor static func check(_ phone: PhoneGame, slowOK: Bool = false, builtByMac: Bool = false) -> GameMissing? {
        if let raw = Demo.value(after: "-demo-game-missing") {
            switch raw {
            case "slow": return slowOK ? nil : .slow(phone.engine)
            case "stik": return .stikDebug
            case "rapid": return .rapid(.notPaired)
            case "vencida": return .expired(phone.engine)
            default: return .engine(phone.engine)
            }
        }
        if Demo.has("-demo-engines") { return nil }
        // Un Switch sin nombre tiene la app que tu Mac le armó (`mx.iracheta.orbital.<juego>`); iOS solo deja preguntar por las
        // direcciones anotadas de antemano, así que se sabe por su pedido y, si quedó, se intenta abrir (si no abre, lo dice).
        if phone.engine.id == GameEngine.nxApp.id { return builtByMac ? nil : .engine(phone.engine) }
        guard UIApplication.shared.canOpenURL(phone.openURL) else { return .engine(phone.engine) }
        // Su permiso se acabó: iOS diría «ya no está disponible» y Orbital creería que te fuiste a jugar (15 dic 2026).
        if MotorInfo.leer(motor: phone.engine.id)?.diasQueQuedan() == 0 { return .expired(phone.engine) }
        // Solo las apps que necesitan el modo rápido (iCube, DukeX, Olympus, XeniOS): las de Switch son nativas y Delta no lo necesita.
        // Con el modo rápido de Orbital listo no hace falta StikDebug.
        let rapidState = RapidModeProbe.quickState()
        if phone.engine.needsJIT, rapidState != .ready,
           !GameEngine.stikDebugSchemes.contains(where: { URL(string: "\($0)://").map(UIApplication.shared.canOpenURL) ?? false }) {
            // En Ultra lo que falta es un paso del modo rápido (el mismo que dice la ficha), no StikDebug.
            if case .problem(let problem) = rapidState { return .rapid(problem) }
            return .stikDebug
        }
        if phone.engine.needsJIT, !slowOK, MotorInfo.leer(motor: phone.engine.id)?.sinRapidoHace() == true { return .slow(phone.engine) }
        return nil
    }

    /// StikDebug con el esquema que tenga (el nuevo o el de antes).
    @MainActor static func openStikDebug() {
        guard let url = GameEngine.stikDebugSchemes.compactMap({ URL(string: "\($0)://") }).first(where: UIApplication.shared.canOpenURL)
                ?? URL(string: "stikdebug://") else { return }
        UIApplication.shared.open(url)
    }
}

private struct GameMissingNote: View {
    let missing: GameMissing

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            Label { title.recipe(.labelLarge, color: DS.paper).fixedSize(horizontal: false, vertical: true) }   // entero, nunca «Falta…»
                icon: { Image(systemName: "exclamationmark.circle").foregroundStyle(DS.warning) }
            detail.recipe(.secondary, color: DS.onArtSecondary).fixedSize(horizontal: false, vertical: true)   // entero, nunca «…»
        }
    }

    private var title: Text {
        switch missing {
        case .engine(let engine) where engine.fromMac: Text("Todavía no está en este iPhone")
        case .engine(let engine): Text("Falta \(engine.name) en tu iPhone")   // no-es-título: el nombre de una app del iPhone
        case .stikDebug: Text("Falta StikDebug en tu iPhone")
        case .slow(let engine): Text("La última vez \(Text(verbatim: engine.name)) abrió lento")   // no-es-título: la app de consola
        case .rapid(let problem): Text("Modo rápido: \(Text(RapidModeSection.status(.problem(problem))))")
        case .expired(let engine): Text("\(Text(verbatim: engine.name)) ya no abre")   // no-es-título: la app de consola
        }
    }
    private var detail: Text {
        switch missing {
        case .engine(let engine) where engine.fromMac: Text("Tu Mac lo arma y te lo instala. Tu partida se queda en la TV.")
        case .engine: Text("Falta su app en este iPhone: se instala desde tu Mac, con el iPhone cerca. Tu partida se queda en la TV.")
        case .stikDebug: Text("Es la app que hace que los juegos corran rápido; sin ella, este no abre.")
        case .slow: Text("Le faltó el modo rápido. Revísalo aquí y vuelve a jugar.")
        case .rapid: Text("Es lo que hace que este juego corra rápido; sin él no abre. Revísalo aquí y vuelve a jugar.")
        case .expired: Text("Su permiso de Apple se acabó: se reinstala desde tu Mac, con el iPhone cerca. Tu partida se queda en la TV.")
        }
    }
}

/// Lo que se sabe de tu partida, en una línea (antes de jugar y al volver).
struct GameNewsLine: View {
    let news: GameSaveNews
    var shares = true
    /// Sobre el arte del telón (letra clara) o sobre el vidrio del aviso en la ficha (letra del tema).
    var onArt = true

    var body: some View {
        let color = onArt ? DS.onArtSecondary : DS.text
        Label { text.recipe(onArt ? .secondary : .labelLarge, color: color) } icon: { Image(ds: symbol).foregroundStyle(color) }
    }

    private var symbol: String {
        switch news {
        // JP-1A: la TV con palomita, la misma de «al día» en la ficha y la hoja (antes la palomita en círculo, que es «Vista»;
        // la nube se confundía con iCloud y con tu OneDrive).
        case .agreed, .reachedTV: DS.Symbol.syncedWithTV
        case .uploading: "arrow.up.circle"
        case .waiting: "clock"
        case .unknown: shares ? "tv" : "iphone"
        }
    }
    private var text: Text {
        switch news {
        case .agreed(let at): Text("Tu partida, al día con la TV desde \(Text(at, format: .relative(presentation: .named)))")
        case .reachedTV: Text("Tu avance ya está en la TV")
        case .uploading: Text("Tu avance va a la TV")
        case .waiting: Text("Tu avance va a la TV en cuanto la alcance")
        case .unknown: shares ? Text("Tu partida se trae de la TV al abrir") : Text("Tu partida se guarda en este iPhone")
        }
    }
}

/// Un juego de Switch que no abre (Fer, 11 dic 2026: «no reconoce el Mario Party… mejora el mensaje de que no lo encuentras o
/// no funciona»). Antes decía «En su ficha, “Bajar al iPhone”» aunque ese botón no saliera. Ahora dice en qué va y da el
/// arreglo aquí mismo: pedírselo a tu Mac, ver cómo va, qué falló, o, si ya se instaló y no abrió, dónde buscarlo.
private struct SwitchMissing: View {
    let game: GameItem
    let retry: () -> Void
    let close: () -> Void
    @Environment(AppEnvironment.self) private var env

    /// Con la TV al alcance se le pide a tu Mac; en la muestra (sin TV) recorre los pasos sola.
    private var reachable: Bool { GamesCatalog.shared.reachable || !GamesCatalog.shared.live }

    var body: some View {
        VStack(spacing: DS.Space.s4) {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Label { title.recipe(.labelLarge, color: DS.paper) } icon: { Image(systemName: symbol).foregroundStyle(tone) }
                detail.recipe(.secondary, color: DS.onArtSecondary).fixedSize(horizontal: false, vertical: true)   // entero, nunca «…»
            }
            if let prep = game.prep, prep.active {
                SwitchPrepProgress(game: game, reachable: reachable)
            }
            VStack(spacing: DS.Space.s2) {
                switch game.prep?.step {
                case .waitsMac?, .mac?, .phone?:
                    Button(action: close) { Text("Listo, avísame").frame(maxWidth: .infinity) }
                        .dsPrimaryButton().dsControlSize(.large)
                case .ready?:
                    Button(action: retry) { Label("Abrir otra vez", systemImage: "arrow.clockwise").frame(maxWidth: .infinity) }
                        .dsPrimaryButton().dsControlSize(.large)
                    ask(Text("Volver a pedírselo a tu Mac"), primary: false)
                case .unconvertible?:
                    Button(action: close) { Text("Cerrar").frame(maxWidth: .infinity) }   // 6b: volvería a fallar; no se ofrece
                        .dsPrimaryButton().dsControlSize(.large)
                case .failed?:
                    ask(Text("Volver a pedírselo a tu Mac"), primary: true)
                case nil:
                    ask(Text("Pedírselo a tu Mac"), primary: true)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("switch-missing")
        // Quedó mientras esperabas aquí: se abre solo, sin «Reintentar».
        .onChange(of: game.prep?.step == .ready) { _, ready in if ready { retry() } }
    }

    @ViewBuilder private func ask(_ label: Text, primary: Bool) -> some View {
        let button = Button {
            Task { await GamesCatalog.shared.askPrep(game.id, orbital: env.services.orbital) }
        } label: { Label { label } icon: { Image(systemName: "laptopcomputer.and.arrow.down") }.frame(maxWidth: .infinity) }
            .dsControlSize(.large)
            .disabled(!reachable)
            .accessibilityIdentifier("switch-missing-ask")
        if primary { button.dsPrimaryButton() } else { button.dsSecondaryButton() }
    }

    private var symbol: String {
        switch game.prep?.step {
        case .failed?, .unconvertible?: "exclamationmark.triangle"
        case .waitsMac?, .mac?, .phone?: "laptopcomputer.and.arrow.down"
        default: "exclamationmark.circle"
        }
    }
    private var tone: Color { game.prep?.finishedBadly == true ? DS.danger : DS.warning }

    private var title: Text {
        if game.prep?.macSilent() == true { return Text("Tu Mac no contesta") }
        if game.prep?.macGaveUp == true { return Text("Tu Mac no contestó") }
        return switch game.prep?.step {
        case .waitsMac?: Text("Esperando a tu Mac")
        case .mac?: Text("Tu Mac lo está armando")
        case .phone?: Text("Instalando en tu iPhone")
        case .ready?: Text("Está instalado, pero no abrió")
        case .failed?: Text("No se pudo preparar")
        case .unconvertible?: Text("No se puede convertir")
        case nil: Text("Todavía no está en este iPhone")
        }
    }

    private var detail: Text {
        if game.prep?.macSilent() == true { return Text("Revisa que esté prendida y con internet: sigue sola donde iba.") }
        if game.prep?.macGaveUp == true { return Text("Revisa que esté prendida y con internet, y pídeselo otra vez. Tu partida sigue en la TV.") }
        return switch game.prep?.step {
        case .waitsMac?: Text("Lo arma en cuanto la prendas, aunque cierres esto. Te avisamos cuando esté.")
        case .mac?, .phone?: Text("Tarda unos minutos. Puedes cerrar esto: te avisamos cuando esté.")
        case .ready?: Text("Búscalo en tu pantalla de inicio como «\(Text(verbatim: game.title))» y ábrelo una vez. Si no está, pídeselo otra vez a tu Mac.")   // no-es-título: el nombre de la app del juego
        case .failed?: game.prep?.detailSentence.map { Text("\($0). Tu partida sigue en la TV.") } ?? Text("Algo falló al armarlo. Tu partida sigue en la TV.")
        case .unconvertible?: game.prep?.detailSentence.map { Text("\($0). Se juega en la TV, con tu partida.") }
            ?? Text("Tu Mac no puede armarlo como app de iPhone. Se juega en la TV, con tu partida.")
        case nil:
            reachable
                ? Text("Los juegos de Switch se juegan como su propia app: tu Mac la arma con el juego de la TV y te la instala, con el iPhone cerca. Tu partida se queda en la TV.")
                : Text("Tu Mac lo arma con el juego de la TV, y la TV no está al alcance. Pídeselo cuando estés en casa.")
        }
    }
}
