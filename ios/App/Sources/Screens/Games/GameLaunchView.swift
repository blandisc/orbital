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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let playing {
            GameInsideView(game: game, playing: playing, exit: { close($0) }, paused: $insidePaused)
        } else if let phone = game.phoneGame, !Demo.has("-demo-game-play") {
            curtain(phone)
        } else if ready {
            GamePlayView(game: game) { close($0) }
        } else {
            sample
        }
    }

    /// El telón (UX1-B; pulido el 1 dic 2026, Fernando: «la página antes de lanzar Delta está muy fea»): el arte difuminado de
    /// fondo, la caja del juego al centro con su logo o su nombre, la consola y la app que lo abre, y debajo qué pasa ahora
    /// («Abriendo Delta…» con su indicador) y una línea honesta de tu partida. Lo mismo que la portada de Juegos, no una
    /// portada estirada a pantalla completa con el nombre en una esquina.
    private func curtain(_ phone: PhoneGame) -> some View {
        ZStack {
            GameArt(title: game.title, url: game.art.hero ?? game.art.cover, showsTitle: false)
                .blur(radius: DS.Games.curtainBlur).ignoresSafeArea()
            ArtVeil(kind: .full, strength: .deep).ignoresSafeArea()
            VStack(spacing: DS.Layout.betweenSubsections) {
                Spacer(minLength: DS.Space.s8)
                GameArt(title: game.title, url: game.art.cover ?? game.art.hero, showsTitle: false, whole: true)
                    .aspectRatio(game.console.boxAspect, contentMode: .fit)
                    .frame(width: DS.Games.curtainCover)
                    .clipShape(.rect(cornerRadius: DS.Radius.lg, style: .continuous))
                VStack(spacing: DS.Space.s2) {
                    TitleLogo(url: game.art.logo?.absoluteString, title: game.title, size: .hero, centered: true)
                    DataLine(parts: [String(localized: game.console.dataName)] + [game.playedWith].compactMap { $0 }, color: DS.onArtSecondary)
                }
                status(phone).frame(maxWidth: DS.Games.curtainWidth)
                Spacer(minLength: DS.Space.s8)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, DS.Space.gutter)
        }
        .background(DS.backdropDeep)
        .onArt()   // sobre el arte, siempre la letra y el vidrio del modo oscuro (en claro, el nombre salía negro sobre negro)
        .overlay(alignment: .topLeading) {
            DSIconButton(symbol: "xmark", label: "Cerrar", size: .regular) { close(nil) }.shownKeyboardShortcut(.cancelAction).padding(DS.Space.gutter)
        }
        .task { await open(phone) }
        .appSheet(isPresented: $choosing) {
            if let saves {
                GameConflictChoice(game: game, saves: saves) { cual in
                    choosing = false
                    guard let cual else { return }
                    saves.choose(cual); chose = true
                    Task { await open(phone) }
                }
            }
        }
    }

    /// Qué pasa ahora, debajo del nombre: lo que falta con su arreglo, elegir partida o «Abriendo…» con tu partida.
    @ViewBuilder private func status(_ phone: PhoneGame) -> some View {
        VStack(spacing: DS.Space.s4) {
            if let missing, case .slow = missing {
                GameMissingNote(missing: missing)
                // Fase 5: se avisa antes de abrir un juego lentísimo. StikDebug da el modo rápido; o se juega así.
                VStack(spacing: DS.Space.s2) {
                    Button { GameMissing.openStikDebug() } label: { Label("Abrir StikDebug", systemImage: "bolt").frame(maxWidth: .infinity) }
                        .dsPrimaryButton().dsControlSize(.large)
                    Button { self.missing = nil; slowOK = true; Task { await open(phone) } } label: { Text("Jugar así").frame(maxWidth: .infinity) }
                        .dsSecondaryButton().dsControlSize(.large)
                }
            } else if let missing {
                GameMissingNote(missing: missing)
                // Fase 3: el camino de regreso. Instalaste la app o prendiste StikDebug: se vuelve a revisar aquí mismo.
                Button { self.missing = nil; Task { await open(phone) } } label: {
                    Label("Reintentar", systemImage: "arrow.clockwise").frame(maxWidth: .infinity)
                }
                .dsPrimaryButton().dsControlSize(.large)   // el único arreglo es el principal
            } else if saves?.mustChoose == true, saves?.tv != nil, !chose {
                GameNewsLine(news: .waiting, shares: true)
                Button { choosing = true } label: { Text("Elegir con cuál sigues").frame(maxWidth: .infinity) }
                    .dsPrimaryButton().dsControlSize(.large)
            } else {
                DSInlineProgress(text: rapidFailed ? Text("No se pudo activar el modo rápido; abriendo como antes")
                                 : rapid ? Text("Preparando el modo rápido…")
                                 : inside && InsideLaunch.ready(phone, console: game.console.id) ? Text("Abriendo el juego…")
                                 : Text("Abriendo \(Text(verbatim: phone.engine.name))…"))   // no-es-título: la app de consola
                GameNewsLine(news: GameSaveNews.from(phone.partida.flatMap { EngineLink.saveStates()[$0] }, since: nil),
                             shares: phone.partida != nil)
                // Fernando, 3 dic 2026: «cuando picas iniciar un juego sin querer… un botoncito de cancelar». Mientras el telón
                // espera (antes de abrir la app), además de la ✕.
                if !rapid, !rapidFailed {
                    Button { close(nil) } label: { Text("Cancelar").frame(maxWidth: .infinity) }
                        .dsSecondaryButton().dsControlSize(.large)
                        .accessibilityIdentifier("game-launch-cancel")
                }
            }
        }
        .multilineTextAlignment(.center)
    }

    private func open(_ phone: PhoneGame) async {
        // DL-A: con el motor en la app y el juego bajado se juega aquí mismo (sin revisar que esté la app Delta).
        let here = inside && InsideLaunch.ready(phone, console: game.console.id)
        if !here, let found = GameMissing.check(phone, slowOK: slowOK) { withAnimation(DS.Motion.base(reduceMotion)) { missing = found }; return }
        // Fase 6: si las dos avanzaron por separado, se elige aquí, con las fotos, antes de abrir (la app lo cumple al
        // abrir). Se le pregunta a la TV como mucho 3 s: si no contesta, se abre y la app junta como siempre.
        if let partida = phone.partida, !chose {
            let found = saves ?? GameSaves(partida: partida, motor: phone.engine.id, juego: phone.id)
            saves = found
            await found.load(espera: .seconds(3))
            // Solo con la TV contestando: sin ella la app tampoco podría cumplir la elección.
            if found.mustChoose, found.tv != nil { choosing = true; return }
        }
        guard !Demo.has("-demo-game-hold") else { return }
        if here { await openInside(phone); return }
        // Cerraste el telón o tocaste «Cancelar»: no se abre nada (antes `try?` seguía y abría el juego igual).
        do { try await Task.sleep(for: DS.Games.curtain) } catch { return }
        let since = Date()
        // En el simulador no hay consolas: se finge el regreso (con `-demo-jit`, después de pasar por el modo rápido fingido).
        if Demo.has("-demo-engines"), Demo.value(after: "-demo-jit") == nil { close(.handedOff(since)); return }
        // Fase 2: el pedido va en el buzón y la dirección solo despierta a la app. Si el buzón no se pudo escribir, la
        // dirección de siempre (abre la app con el juego, sin «Volver a Orbital»), no una app que despierta sin saber qué abrir.
        var url = phone.openURL
        if phone.engine.usesMailbox {
            await leaveArt(phone)
            do { try Buzon.dejar(PedidoDeJuego(juego: phone.id, abrir: phone.launchHint, nombre: game.title, partida: phone.partida), motor: phone.engine.id) }
            catch { url = phone.launch }
        }
        // JT-B: con el pedido en el buzón, Orbital Ultra abre la app ya con el modo rápido (sin StikDebug). Un juego nunca deja
        // la pantalla negra esperando: si no quedó (el vigilante la cerró, sin VPN, tiempo), el telón lo dice y se abre como
        // antes, con el pedido otra vez en el buzón (la app pudo haberlo tomado).
        if url == phone.openURL, await RapidLaunch.applies(phone) {
            withAnimation(DS.Motion.base(reduceMotion)) { rapid = true }
            let outcome = await RapidLaunch.prepare(phone)
            if outcome == .ready { rapid = false; close(.handedOff(since)); return }
            await whileAway()   // si la app se cerró, Orbital sigue atrás: se espera a que vuelvas para abrir
            withAnimation(DS.Motion.base(reduceMotion)) { rapidFailed = true; rapid = false }
            do { try await Task.sleep(for: DS.Games.rapidFallbackNotice) } catch { return }   // cerraste el telón
            do {
                try Buzon.dejar(PedidoDeJuego(juego: phone.id, abrir: phone.launchHint, nombre: game.title, partida: phone.partida),
                                motor: phone.engine.id)
            } catch { url = phone.launch }   // sin buzón, la dirección de siempre
        }
        if Demo.has("-demo-engines") { close(.handedOff(since)); return }
        guard !Task.isCancelled else { return }
        UIApplication.shared.open(url) { opened in
            Task { @MainActor in
                if opened { close(.handedOff(since)) } else { missing = .engine(phone.engine) }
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
    private func openInside(_ phone: PhoneGame) async {
        let session = InsideLaunch.session(phone, console: game.console.id)
        await session?.partidas.antesDeJugar()
        do { try await Task.sleep(for: DS.Games.curtain) } catch { return }   // cerraste el telón
        guard let session, let open = InsideLaunch.open(session, onPause: { insidePaused = true }) else {
            missing = .engine(phone.engine); return   // el motor no lo abrió: el arreglo es la app de la consola
        }
        playing = InsideOpen(open: open, session: session)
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
            try? await Task.sleep(for: DS.Games.demoLaunch)
            ready = true
        }
    }
}

/// Lo que falta para abrir un juego: su app o StikDebug (el modo rápido). El telón lo dice en lugar de abrir.
enum GameMissing: Equatable {
    /// `slow`: la última vez su app abrió sin el modo rápido (fase 5, lo anota la app en la carpeta compartida).
    case engine(GameEngine), stikDebug, slow(GameEngine)

    @MainActor static func check(_ phone: PhoneGame, slowOK: Bool = false) -> GameMissing? {
        if let raw = Demo.value(after: "-demo-game-missing") {
            if raw == "slow" { return slowOK ? nil : .slow(phone.engine) }
            return raw == "stik" ? .stikDebug : .engine(phone.engine)
        }
        if Demo.has("-demo-engines") { return nil }
        guard UIApplication.shared.canOpenURL(phone.openURL) else { return .engine(phone.engine) }
        // Solo las apps que necesitan el modo rápido (iCube, DukeX, Olympus, XeniOS): Mario Party es nativo y Delta no lo necesita.
        if phone.engine.needsJIT, !GameEngine.stikDebugSchemes.contains(where: { URL(string: "\($0)://").map(UIApplication.shared.canOpenURL) ?? false }) {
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
            Label { title.recipe(.labelLarge, color: DS.paper) } icon: { Image(systemName: "exclamationmark.circle").foregroundStyle(DS.warning) }
            detail.recipe(.secondary, color: DS.onArtSecondary)
        }
    }

    private var title: Text {
        switch missing {
        case .engine(let engine) where engine.fromMac: Text("Todavía no está en este iPhone")
        case .engine(let engine): Text("Falta \(engine.name) en tu iPhone")   // no-es-título: el nombre de una app del iPhone
        case .stikDebug: Text("Falta StikDebug en tu iPhone")
        case .slow(let engine): Text("La última vez \(Text(verbatim: engine.name)) abrió lento")   // no-es-título: la app de consola
        }
    }
    private var detail: Text {
        switch missing {
        case .engine(let engine) where engine.fromMac: Text("En su ficha, «Bajar al iPhone»: tu Mac lo arma y te lo instala. Tu partida se queda en la TV.")
        case .engine: Text("Se instala desde la Mac, con el iPhone cerca. Tu partida se queda en la TV.")
        case .stikDebug: Text("Es la app que hace que los juegos corran rápido; sin ella, este no abre.")
        case .slow: Text("Le faltó el modo rápido. En StikDebug, revisa que LocalDevVPN esté prendido y vuelve a jugar.")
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
        Label { text.recipe(onArt ? .secondary : .labelLarge, color: color) } icon: { Image(systemName: symbol).foregroundStyle(color) }
    }

    private var symbol: String {
        switch news {
        case .agreed, .reachedTV: "checkmark.circle"   // no la nube: se confundía con iCloud y con tu OneDrive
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
