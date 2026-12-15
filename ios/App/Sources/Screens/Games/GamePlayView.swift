import SwiftUI

/// Jugando (P13–P22). Lo dibuja cada app de motor con esta misma pieza (etapa 1) y, más adelante, «Orbital Juegos». Aquí, sin
/// motores, el juego es su portada. Cómo se acomoda:
/// - Consolas de TV de lado: el juego a todo lo alto; sin mando, botones medio transparentes encima (E2-A).
/// - Portátiles parado (y cualquiera con el Duo medio abierto, E1-A): el juego arriba y los botones abajo; el DS con sus dos
///   pantallas, una sobre otra o una en cada mitad.
/// - Duo cerrado: se puede, con el aviso de que se ve mejor abierto, una vez por partida (E5-A).
/// La pausa es de Orbital, igual en todas las consolas: el botón de inicio del mando o ☰ en la pantalla.
struct GamePlayView: View {
    let game: GameItem
    let exit: (GameExit) -> Void
    @State private var pads = GamePads()
    @State private var hidePads = false   // «Botones» en la pausa: esconder los de la pantalla sin mando
    @State private var halfOpen = false
    @State private var paused = Demo.has("-demo-game-paused")
    @State private var outerNotice = false
    /// El tamaño de la pantalla entera (la del juego ignora la zona segura): de pie, el DS mide aquí sus dos pantallas y la
    /// pausa va del ancho de ellas.
    @State private var screen: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { box in
            let landscape = box.size.width > box.size.height
            ZStack {
                DS.video
                if halfOpen {
                    halves(box.size)
                } else if landscape {
                    sideways
                } else {
                    upright(box.size)
                }
            }
            .onChange(of: box.size, initial: true) { _, now in screen = now }   // la pantalla entera, como la miden las del DS
            // De lado, arriba al centro (en las esquinas van los gatillos); parado, arriba a la derecha (al centro, la isla).
            .overlay(alignment: landscape ? .top : .topTrailing) {
                if !paused {
                    // El mismo botón de Orbital de los juegos de verdad (14 dic 2026: una pieza en todas las consolas).
                    GameOrbitalButton { paused = true }.padding(.horizontal, DS.Space.s2)
                        // Nunca pegado a la orilla de arriba (antes a 8): aquí no hay área segura, se cuenta desde la pantalla.
                        .padding(.vertical, DS.PlayerPanel.topEdge)
                }
            }
            .overlay(alignment: .top) {
                if outerNotice { DSToastPill(text: "Se ve mejor con el Duo abierto", dark: true).padding(.top, DS.Space.s4).transition(.opacity) }
            }
        }
        .animation(DS.Motion.base(reduceMotion), value: paused)
        .ignoresSafeArea()
        // La pausa, por fuera de lo que ignora la zona segura: su nombre no queda bajo la cámara (Duo cerrado, 14 dic 2026).
        // Con el DS de pie, del ancho de sus pantallas: el nombre se salía por la orilla de ellas (15 dic 2026).
        .overlay { if paused { pause.gamePauseTransition() } }
        .animation(DS.Motion.base(reduceMotion), value: paused)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .tracksDuoHalfOpen($halfOpen)
        // El iPhone vive en vertical; un juego gira libre. Las consolas de la TV abren de lado (como el reproductor) y las
        // portátiles parado; al salir, vuelve a vertical. En iPad, la Mac y el Duo abierto decide el sistema.
        .onAppear { Orientation.rotate(allowed: .allButUpsideDown, to: game.layout == .tv ? .landscape : .portrait) }
        .onDisappear { Orientation.rotate(allowed: .portrait, to: .portrait) }
        .task {
            guard WindowMetrics.duoOuter else { return }
            withAnimation(DS.Motion.noticeIn(reduceMotion)) { outerNotice = true }
            try? await Task.sleep(for: DS.Games.outerNoticeFor)
            withAnimation(DS.Motion.leave(reduceMotion)) { outerNotice = false }
        }
    }

    /// De lado: el juego a lo alto y, sin mando, los botones encima.
    private var sideways: some View {
        GameScreen(game: game, aspect: game.layout == .tv ? DS.Games.tvAspect : DS.Games.gbaAspect, paused: paused)
            .overlay { if showPads { GameTouchPad(layout: game.layout, over: true).pausedAway(paused) } }
    }

    /// Parado: el juego arriba y los botones abajo (el iPhone es una Game Boy).
    private func upright(_ size: CGSize) -> some View {
        VStack(spacing: 0) {
            if game.layout == .dualScreen {
                // Las dos pantallas del DS, sin quitarle a los botones más de lo que les toca.
                let each = Self.dsScreenHeight(size)
                GameScreen(game: game, aspect: DS.Games.dsAspect, label: "Pantalla de arriba", paused: paused).frame(height: each)
                GameScreen(game: game, aspect: DS.Games.dsAspect, label: "Pantalla táctil", paused: paused).frame(height: each)
            } else {
                // Parado, también las de la TV: el juego arriba y los botones abajo, sin taparlo; de lado, a todo lo ancho.
                let aspect = game.layout == .tv ? DS.Games.tvAspect : DS.Games.gbaAspect
                GameScreen(game: game, aspect: aspect, paused: paused).frame(height: size.width / aspect)
            }
            if showPads { GameTouchPad(layout: game.layout, over: false).pausedAway(paused) } else { Spacer(minLength: 0) }
        }
        .padding(.top, DS.Space.s16)
    }

    /// Medio abierto: el juego en la mitad de arriba y, abajo, los botones (o la pantalla táctil del DS).
    private func halves(_ size: CGSize) -> some View {
        VStack(spacing: 0) {
            GameScreen(game: game, aspect: game.layout == .tv ? DS.Games.tvAspect : DS.Games.dsAspect,
                       label: game.layout == .dualScreen ? "Pantalla de arriba" : nil, paused: paused)
                .frame(height: size.height / 2)
            ZStack {
                if game.layout == .dualScreen {
                    GameScreen(game: game, aspect: DS.Games.dsAspect, label: "Pantalla táctil", paused: paused)
                    if showPads { GameTouchPad(layout: .dualScreen, over: true, compact: true).pausedAway(paused) }
                } else if showPads {
                    GameTouchPad(layout: game.layout, over: false).pausedAway(paused)
                }
            }
            .frame(height: size.height / 2)
        }
    }

    /// Los botones de la pantalla: sin mando y si no los escondiste en la pausa.
    private var showPads: Bool { !pads.connected && !hidePads }

    /// De pie, el alto de cada pantalla del DS: las dos, sin quitarle a los botones más de lo que les toca.
    private static func dsScreenHeight(_ size: CGSize) -> CGFloat {
        min(size.width / DS.Games.dsAspect, size.height * DS.Games.uprightGameShare / 2)
    }

    /// De pie con el DS, el ancho de sus pantallas: la pausa va de ese ancho (el nombre, alineado con ellas).
    private var dsWidth: CGFloat? {
        guard game.layout == .dualScreen, !halfOpen, screen.height > screen.width else { return nil }
        return Self.dsScreenHeight(screen) * DS.Games.dsAspect
    }

    private var padsHint: Text {
        if pads.connected { return Text("Apagados con mando") }
        return hidePads ? Text("Escondidos") : Text("Prendidos")
    }

    /// La pausa de Orbital, la misma que la de los juegos que se juegan dentro (`GamePause`, PX-B): sube desde abajo (con el
    /// Duo medio abierto queda en la mitad de abajo) y, acostado, va a la derecha.
    private var pause: some View {
        // Acostado, la pantalla del juego va junto a la columna, como la foto congelada de los de verdad: el nombre del arte
        // pasaba por debajo de ella y se cortaba (15 dic 2026).
        GamePauseStage(screen: GameScreen(game: game, aspect: game.layout == .tv ? DS.Games.tvAspect : DS.Games.gbaAspect, paused: true),
                       resume: { paused = false }) {
            GamePause(title: game.title, keys: [
                GamePauseKey("save", name: Text("Guardado rápido"), symbol: DS.Symbol.saveState, hint: Text("Solo este iPhone")) { paused = false },
            ], more: [
                // «Botones» esconde o vuelve a poner los de la pantalla; «Ajustes» se quitó: no había nada que ajustar (3 dic).
                GamePauseKey("pads", name: Text("Botones"), symbol: "circle.grid.cross", active: showPads, hint: padsHint) {
                    hidePads.toggle()
                },
            ], resume: { paused = false }, back: { exit(.saved(game.save)) }) {
                EmptyView()
            }
        }
        .playerSheetTint(art: game.colorArt)   // CL-C: la pausa, del color del juego
        .environment(\.gamePauseWidth, dsWidth)
    }
}

/// Cómo se salió de un juego: guardando (con cómo quedó la partida) o porque se cerró solo.
/// Cómo terminó: en el juego de muestra, guardado o cerrado; con la app de una consola, «se fue a jugar» a tal hora (UX1-B).
enum GameExit: Hashable { case saved(GameItem.Save), crashed, handedOff(Date) }

/// La imagen del juego. Sin motores todavía, su portada a la proporción de la consola.
private struct GameScreen: View {
    let game: GameItem
    let aspect: CGFloat
    var label: LocalizedStringKey?
    /// En pausa, sin su letrero: el nombre ya lo dice la pausa, alineado con sus controles (antes salía dos veces, uno al
    /// centro y otro en la columna).
    var paused = false

    var body: some View {
        GameArt(title: game.title, showsTitle: false)
            .overlay {
                if !paused { Text(label ?? LocalizedStringKey(game.title)).recipe(.title, color: DS.paper).lineLimit(2).minimumScaleFactor(DS.Games.pauseNameShrink).multilineTextAlignment(.center).padding(DS.Space.s4) }
            }
            .aspectRatio(aspect, contentMode: .fit)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Los botones en pantalla, según la consola: palancas y gatillos en las de TV; cruceta, A, B, L, R, Select y Start en las
/// portátiles. `over`: encima del juego (medio transparentes); si no, en su propio espacio abajo.
private struct GameTouchPad: View {
    let layout: GameItem.Layout
    let over: Bool
    var compact = false

    var body: some View {
        VStack(spacing: DS.Space.s4) {
            HStack {
                shoulder(layout == .tv ? "L · ZL" : "L")
                Spacer()
                shoulder(layout == .tv ? "R · ZR" : "R")
            }
            HStack(alignment: .center) {
                VStack(spacing: DS.Space.s4) {
                    if layout == .tv { stick }
                    dpad
                }
                Spacer()
                VStack(spacing: DS.Space.s4) {
                    faces
                    if layout == .tv { stick }
                }
            }
            if !compact {
                HStack(spacing: DS.Space.s4) {
                    pill(layout == .tv ? "−" : "Select")
                    pill(layout == .tv ? "+" : "Start")
                }
            }
        }
        .padding(.horizontal, DS.Space.s6)
        .padding(.vertical, over ? DS.Space.s4 : DS.Space.s6)
        .frame(maxHeight: .infinity, alignment: over ? .bottom : .center)
        .opacity(over ? DS.Games.padSeeThrough : 1)
        .accessibilityHidden(true)   // son controles del juego; VoiceOver no juega
    }

    private var stick: some View {
        Circle().fill(DS.fillStrong).frame(width: DS.Games.padStick, height: DS.Games.padStick)
            .overlay { Circle().fill(DS.fill).padding(DS.Space.s6) }
    }

    private var dpad: some View {
        let arm = DS.Games.padDpad / 3
        return ZStack {
            RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous).fill(DS.fillStrong).frame(width: arm, height: DS.Games.padDpad)
            RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous).fill(DS.fillStrong).frame(width: DS.Games.padDpad, height: arm)
        }
    }

    /// Cuatro botones (X, Y, A, B) en las de la TV y el DS; la Game Boy solo tiene B y A, en diagonal como la de verdad.
    @ViewBuilder private var faces: some View {
        let b = DS.Games.padButton
        if layout == .portable {
            ZStack {
                face("B").offset(x: -b / 2, y: b / 3)
                face("A").offset(x: b / 2 + DS.Space.s2, y: -b / 3)
            }
            .frame(width: b * 3, height: b * 2)
        } else {
            ZStack {
                face("X").offset(y: -b)
                face("Y").offset(x: -b)
                face("A").offset(x: b)
                face("B").offset(y: b)
            }
            .frame(width: b * 3, height: b * 3)
        }
    }

    private func face(_ letter: String) -> some View {
        Circle().fill(DS.fillStrong).frame(width: DS.Games.padButton, height: DS.Games.padButton)
            .overlay { Text(verbatim: letter).recipe(.labelLarge, color: DS.paper) }
    }

    private func shoulder(_ text: String) -> some View {
        Text(verbatim: text).recipe(.label, color: DS.paper)
            .frame(width: DS.Games.padShoulder.width, height: DS.Games.padShoulder.height)
            .background(DS.fillStrong, in: .rect(cornerRadius: DS.Radius.sm, style: .continuous))
    }

    private func pill(_ text: String) -> some View {
        Text(verbatim: text).recipe(.label, color: DS.paper)
            .padding(.horizontal, DS.Space.s4).padding(.vertical, DS.Space.s1)
            .background(DS.fillStrong, in: .capsule)
    }
}

private extension View {
    /// En pausa, los botones de la pantalla se van todos por igual (no unos sí y otros a medias detrás de la pausa) y no se
    /// pueden tocar: la pausa tiene los suyos (15 dic 2026).
    func pausedAway(_ paused: Bool) -> some View { opacity(paused ? 0 : 1).allowsHitTesting(!paused).accessibilityHidden(paused) }
}
