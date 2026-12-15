import OrbitalCore
import OrbitalPartidas
import SwiftUI

// Las piezas de la ficha de un juego (GameDetailView): renglones de datos, estado, partida y avisos.

/// Un renglón de datos: el nombre a la izquierda y el valor a la derecha.
struct GameFact: View {
    let label: LocalizedStringKey
    let value: Text

    var body: some View {
        LabeledContent {
            value.recipe(.labelLarge, color: DS.text).multilineTextAlignment(.trailing)
        } label: {
            Text(label).recipe(.secondary, color: DS.textMuted)
        }
        .padding(.vertical, DS.Space.s2)
        .overlay(alignment: .bottom) { Rectangle().fill(DS.hairline).frame(height: DS.Stroke.hairline) }
    }
}

/// Una línea de estado con su ícono (P4).
struct GameStatusLine: View {
    let symbol: String
    let text: Text

    var body: some View {
        Label { text.recipe(.label, color: DS.textMuted) } icon: { Image(systemName: symbol).font(DS.TextRecipe.label.font).foregroundStyle(DS.textMuted) }
    }
}

/// Cómo va tu partida con la TV (P25): un punto y una frase.
struct GameSaveLine: View {
    let save: GameItem.Save

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            Circle().fill(dot).frame(width: DS.Games.statusDot, height: DS.Games.statusDot)
                .overlay { if save == .notShared || save == .notYet || save == .failed { Circle().strokeBorder(ring, lineWidth: DS.Stroke.regular) } }
            text.recipe(.label, color: DS.textMuted)
        }
        .accessibilityElement(children: .combine)
    }

    private var text: Text {
        switch save {
        case .synced: Text("Partida al día con la TV")
        case .pending: Text("Va a la TV cuando vuelvas a casa")
        case .failed: Text("No se pudo mandar · se reintenta solo")
        case .notShared: Text("Esta consola todavía no comparte partidas")
        case .choose: Text("Jugaste aquí y en la TV · elige con cuál sigues")
        case .fromTV: Text("Al abrir el juego llega la de la TV")
        case .notYet: Text("Todavía no se junta con la TV")
        case .nothingSaved: Text("Este juego todavía no guarda · hazlo desde su menú")
        }
    }
    private var dot: Color { switch save { case .synced, .fromTV: DS.text; case .pending, .choose: DS.warning; case .nothingSaved: DS.warning; case .failed, .notShared, .notYet: .clear } }
    private var ring: Color { save == .failed ? DS.warning : DS.textMuted }
}


/// Qué detuvo la bajada (fase 3), en dos líneas: qué pasó y qué hace el botón.
struct GameIssueNote: View {
    let issue: EngineLink.DownloadState.Issue

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            Label { title.recipe(.labelLarge) } icon: { Image(systemName: "exclamationmark.circle").foregroundStyle(DS.warning) }
            detail.recipe(.secondary, color: DS.textMuted)
        }
    }

    private var title: Text {
        switch issue {
        case .noNetwork: Text("Se cortó la red")
        case .tvDown: Text("La TV no responde")
        case .changed: Text("El juego cambió en la TV")
        case .incomplete: Text("Un archivo llegó incompleto")
        case .noSpace: Text("Se llenó el iPhone")
        case .failed: Text("No se pudo bajar")
        case .noCloud: Text("No llego a tu OneDrive")
        }
    }
    private var detail: Text {
        switch issue {
        case .noNetwork: Text("Lo que ya bajó se queda. Sigue donde iba.")
        case .tvDown: Text("Prende Orbital en la TV. Lo que ya bajó se queda.")
        case .changed: Text("Se baja de nuevo solo lo que cambió.")
        case .incomplete: Text("Se vuelve a bajar ese archivo; lo demás se queda.")
        case .noSpace: Text("Quita juegos que ya no juegas y sigue donde iba. Tus partidas se quedan en la TV.")
        case .failed: Text("Lo que ya bajó se queda. Vuelve a intentarlo.")
        case .noCloud: Text("Prende Orbital en la TV o conecta OneDrive en Ajustes. Lo que ya bajó se queda.")
        }
    }
}

extension EngineLink.DownloadState.Issue {
    var action: LocalizedStringKey {
        switch self {
        case .noNetwork, .tvDown, .incomplete, .failed, .noCloud: "Reintentar"
        case .changed: "Bajar la versión nueva"
        case .noSpace: "Ver qué quitar"
        }
    }
}

/// Arriba de la ficha, al deslizar: la caja chica y el nombre del juego, como el título de la barra (Fer, 13 dic 2026: «el
/// icono del póster… que se quede arriba en el título cuando hagas scroll»).
struct GamePinnedTitle: View {
    let game: GameItem

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            if let cover = game.art.cover ?? game.art.hero {
                GameArt(title: game.title, url: cover, showsTitle: false, whole: true, maxPoints: DS.Games.boxArtPoints)
                    .aspectRatio(game.console.boxAspect, contentMode: .fit)
                    .frame(height: DS.Games.pinnedBox)
                    .clipShape(.rect(cornerRadius: DS.Radius.sm, style: .continuous))
                    .accessibilityHidden(true)
            }
            Text(game.title).recipe(.labelLarge).lineLimit(1).minimumScaleFactor(DS.Games.factShrink)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("game-pinned-title")
    }

    /// Arriba, junto a ‹, como el nombre en la ficha de una película (`TitleScrollChrome`: se dibuja encima porque en la barra
    /// transparente el sistema no lo enseña). Siempre está y solo cambia su opacidad: sin entrar y salir no se duplica.
    func pinnedInBar(_ shown: Bool) -> some View {
        frame(maxWidth: .infinity, minHeight: DS.Size.touchTarget, alignment: .leading)
            .padding(.leading, DS.TitleAction.barTitleLeading + DS.Space.s2)
            .padding(.trailing, DS.TitleAction.barGroupPadding + DS.TitleAction.barButton * 2 + DS.TitleAction.barLogoGap)
            // Lo que sube por debajo se apaga detrás de la barra (no se encima con el nombre).
            .background {
                LinearGradient(colors: [DS.bg, DS.bg, DS.bg, .clear], startPoint: .top, endPoint: .bottom)
                    .padding(.top, -DS.Size.touchTarget * 2).padding(.bottom, -DS.Space.s4)
            }
            .offset(y: -DS.Size.touchTarget - DS.Space.s2)
            .opacity(shown ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(!shown)
            .dsChromeType()   // en la barra: con letra muy grande no crece más que ella
    }
}

/// La ficha del juego en reposo (15 dic 2026): el arte cede hasta que la fila Favorito · Más · Bajar quede arriba de las
/// barras de abajo, con la tira «Jugando en la consola» si está (`tabAccessoryRoom`; la tapaba, y a «Ajustes para jugar»),
/// con el tope de la ficha de una película. Lo de abajo se cuenta con la ventana, la barra de pestañas y la tira que dice la
/// raíz, no midiendo lo que se ve: medirlo hacía un ciclo con las barras y la ficha se congelaba.
enum GameHeroFit {
    /// Donde se mide hasta dónde llega la fila (`measuresBelowHero`).
    static let space = "game-details"

    /// Ancho / alto del arte sin lo que sube detrás de la barra (`extra`); `base` si aún no se midió la fila.
    static func aspect(width: CGFloat, base: CGFloat, extra: CGFloat, below: CGFloat, accessory: CGFloat, bigType: Bool) -> CGFloat {
        let cap = bigType ? DS.TitleAction.heroAspectMaxLarge
            : WindowMetrics.shortPhone ? DS.TitleAction.heroAspectMaxShortPhone : DS.TitleAction.heroAspectMax
        let room = WindowMetrics.column.height - DS.Toast.clearance - accessory - extra - DS.Layout.titleToContent - below
        return below > 0 && room > 0 && width > 0 ? min(max(cap, base), max(base, width / room)) : base
    }
}

extension View {
    /// Mide hasta dónde llega esta fila en la ficha (`GameHeroFit.space`). Con umbral: una décima de punto de ida y vuelta
    /// entre el arte y la fila congelaba la ficha.
    func measuresBelowHero(_ below: Binding<CGFloat>) -> some View {
        onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(GameHeroFit.space)).maxY } action: { new in
            if abs(new - below.wrappedValue) >= 1 { below.wrappedValue = new }
        }
    }
}
