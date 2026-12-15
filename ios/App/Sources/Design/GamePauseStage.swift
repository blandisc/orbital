import OrbitalCore
import OrbitalPartidas
import SwiftUI

// PZ-C · PZH-1 (Fer, 14 dic 2026: «Vamos con tu sugerencia, solamente pule el que es acostado»): dónde va la pausa de un
// juego. El juego se queda a la vista (sin la tarjeta que lo tapaba): de pie, el nombre arriba y los controles abajo;
// acostado, una columna angosta a un lado, contrario a la isla, y el juego grande del otro. Desde PV-A, sin paneles: cada
// control es su propio vidrio, como en el reproductor. Las
// medidas y las decisiones son las de `PlanDePausa` (OrbitalPartidas), las mismas que sigue `PausaOrbital` en las apps de
// GameCube y Xbox (PU-A).

/// Cómo va la pausa en esta pantalla: abajo o de lado, y lo ancho de la barra de lado.
struct GamePauseLayout: Equatable {
    var form: PlanDePausa.Forma = .abajo
    var sideWidth: CGFloat = DS.Games.pauseSide
    /// Pantalla baja (el Duo cerrado, 466 × 678; el SE): no caben cinco teclas con su nombre y la barra tapa medio juego, así que lo
    /// de vez en cuando va en «Más».
    var tight = false

    /// La isla queda del lado de arriba del aparato: con la pantalla girada a la izquierda, a la derecha.
    @MainActor static func islandRight() -> Bool { AppWindows.scene?.effectiveGeometry.interfaceOrientation == .landscapeLeft }
}

extension EnvironmentValues {
    @Entry var gamePauseLayout = GamePauseLayout()
    /// De pie, lo ancho de lo que se ve del juego cuando es más angosto que la pantalla (el DS): la pausa va de ese ancho,
    /// con el nombre alineado con él; el velo sigue de orilla a orilla. nil: `DS.Games.pauseWidth`.
    @Entry var gamePauseWidth: CGFloat? = nil
}

/// Dónde quedó la pausa (abajo, a la izquierda o a la derecha) y, de pie, hasta dónde baja el nombre de arriba: los avisos
/// del juego van debajo del nombre y arriba de los controles, nunca encima de ellos.
struct GamePauseSpot: Equatable {
    var form: PlanDePausa.Forma = .abajo
    var below: CGFloat = 0
    /// De pie, si lo de arriba se desliza (letra muy grande): cuánto ocupan desde abajo «Volver | Seguir». Los avisos van
    /// justo encima de ellos: debajo del nombre quedaban fuera de la pantalla o sobre lo que se desliza.
    var above: CGFloat?
}

struct GamePauseFormKey: PreferenceKey {
    static let defaultValue: GamePauseSpot? = nil
    static func reduce(value: inout GamePauseSpot?, nextValue: () -> GamePauseSpot?) { value = nextValue() ?? value }
}

/// El escenario de la pausa: lee la pantalla, decide la forma (`PlanDePausa.forma`) y deja tocar el juego para seguir.
/// Acostado y con la foto congelada (los juegos de dentro), el juego se ve grande en lo que deja la barra, con aire.
struct GamePauseStage<Panel: View>: View {
    /// El cuadro donde se quedó el juego (o, en el de muestra, su pantalla): acostado va junto a la columna, nunca debajo de
    /// ella. Sin él (la de regreso), se ve lo que hay atrás.
    var frozen: AnyView?
    let resume: () -> Void
    let panel: Panel
    @Environment(\.verticalSizeClass) private var vertical
    /// De qué lado quedó la isla. Se vuelve a leer al girar: de un lado al otro el tamaño no cambia y la columna se quedaba
    /// junto a la isla (revisión de PV-A, 14 dic 2026).
    @State private var islandRight = GamePauseLayout.islandRight()

    init(frozen: Image? = nil, resume: @escaping () -> Void, @ViewBuilder panel: () -> Panel) {
        self.frozen = frozen.map { AnyView($0.resizable().scaledToFit()) }; self.resume = resume; self.panel = panel()
    }

    /// El juego de muestra: su pantalla, que ya se acomoda sola, en lugar de la foto congelada.
    init(screen: some View, resume: @escaping () -> Void, @ViewBuilder panel: () -> Panel) {
        self.frozen = AnyView(screen); self.resume = resume; self.panel = panel()
    }


    var body: some View {
        GeometryReader { box in
            let form = PlanDePausa.forma(altoCompacto: vertical == .compact && box.size.width > box.size.height, islaALaDerecha: islandRight)
            let side = CGFloat(PlanDePausa.anchoDeLado(pantalla: box.size.width))
            ZStack {
                // Tocar el juego sigue (antes lo tapaba un velo; ahora se ve tal cual).
                Color.clear.contentShape(Rectangle()).onTapGesture(perform: resume).accessibilityHidden(true)
                if case .lado(let left) = form, let frozen { game(frozen, barLeft: left, side: side) }
                panel
            }
            .environment(\.gamePauseLayout, GamePauseLayout(form: form, sideWidth: side, tight: box.size.height <= DS.Games.pauseShort))
        }
        // Los avisos de giro, también cuando la pausa se abre sin el juego (la de regreso de una app de consola).
        .onAppear { Orientation.beginDeviceNotifications() }
        .onDisappear { Orientation.endDeviceNotifications() }
        .onReceive(NotificationCenter.default.publisher(for: Orientation.deviceDidRotate)) { _ in
            Task { @MainActor in
                islandRight = GamePauseLayout.islandRight()
                guard await Task.nap(for: DS.Games.pauseRotateSettle) else { return }   // la pantalla termina de girar después del aviso
                islandRight = GamePauseLayout.islandRight()
            }
        }
        .environment(\.colorScheme, .dark)
    }

    /// Acostado: el juego congelado, grande, en lo que deja la columna, con aire hasta ella (no pegado). Respeta la zona
    /// segura de los dos lados (la columna ya va dentro de ella, y del otro lado la isla no tapa el juego); solo el fondo
    /// negro llega a las orillas (revisión de PV-A: en el 17 Pro el juego quedaba bajo la isla y encimado con la columna).
    private func game(_ frozen: AnyView, barLeft: Bool, side: CGFloat) -> some View {
        HStack(spacing: 0) {
            if barLeft { Color.clear.frame(width: side + DS.Games.pauseSideGap) }
            frozen.padding(DS.Games.pauseAir).accessibilityLabel(Text("El juego, en pausa"))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture(perform: resume)
            if !barLeft { Color.clear.frame(width: side + DS.Games.pauseSideGap) }
        }
        .background { DS.video.ignoresSafeArea() }
    }
}

/// PX-B: la pausa aparece con un fundido (ya no sube una tarjeta: el juego se queda donde está); la barra de abajo sube un
/// poco. Con «Reducir movimiento», solo el fundido.
private struct GamePauseTransition: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content.transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: DS.Space.s4)))
    }
}

extension View {
    /// Cómo entra y sale la pausa de un juego (`GamePauseStage`).
    func gamePauseTransition() -> some View { modifier(GamePauseTransition()) }
}

extension GameItem {
    /// CL-C: el arte que da color a la pausa (`playerSheetTint(art:)`), el mismo que tiñe el telón al abrir el juego.
    var colorArt: String? { (art.cover ?? art.hero)?.absoluteString }
}

/// CL-C: el color de la pausa de las apps de consola (`PausaOrbital`), que no tienen la portada ni este sistema. Se resuelve
/// aquí con la misma cuenta de las hojas del reproductor (`ArtColors.sheet`, que cuida que se lea, y `PlayerSheetTint.alpha`)
/// y va ya hecho en el pedido del buzón. nil: arte casi gris (el vidrio de siempre).
enum GamePauseTint {
    @MainActor static func forConsole(_ colors: ArtColors?) -> [Double]? {
        guard let glass = (Demo.sheetHue.flatMap(ArtColors.sheetColors(hue:)) ?? colors?.sheet)?.glass else { return nil }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard UIColor(glass).getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        return [Double(r), Double(g), Double(b), PlayerSheetTint.alpha]
    }

    /// Al armar el pedido: si el color del arte aún no llegó (un «Jugar» muy rápido), lo espera un instante con tope
    /// (`DS.Games.pauseTintWait`); si no alcanza, la pausa va con el vidrio de siempre, nunca con la de otro juego.
    @MainActor static func forConsole(_ tint: ArtTint, art: String?) async -> [Double]? {
        if tint.colors == nil, art != nil {
            await withTaskGroup(of: Void.self) { group in
                group.addTask { await tint.load(art) }
                group.addTask { try? await Task.sleep(for: DS.Games.pauseTintWait) }
                await group.next(); group.cancelAll()
            }
        }
        return forConsole(tint.colors)
    }
}
