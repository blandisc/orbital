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

/// Cómo va tu partida con la TV (P25), en una línea: su ícono y una frase. JP-1A (Fer, 15 dic 2026): un ícono por estado, el
/// mismo en la hoja, la ficha y la pausa (antes un puntito blanco, ámbar o hueco); alerta el ámbar junto con la forma.
struct GameSaveLine: View {
    let save: GameItem.Save

    var body: some View {
        Label { save.text.recipe(.label, color: DS.textMuted) } icon: { GameSaveGlyph(save: save) }
            .accessibilityElement(children: .combine)
    }
}

/// El ícono de un estado de tu partida (`GameItem.Save.symbol`): gris, o ámbar si pide algo.
struct GameSaveGlyph: View {
    let save: GameItem.Save

    var body: some View {
        Image(ds: save.symbol).font(DS.TextRecipe.label.font).foregroundStyle(save.alerts ? DS.warning : DS.textMuted)
            .accessibilityHidden(true)
    }
}

extension GameItem.Save {
    /// JP-1A: un ícono por estado (`DS.Symbol`, la tabla de `docs/ios-interfaz.md` § Íconos).
    var symbol: String {
        switch self {
        case .synced: DS.Symbol.syncedWithTV
        case .pending: DS.Symbol.saveGoesHome
        case .failed: DS.Symbol.saveNotSent
        case .notShared: DS.Symbol.saveNotShared
        case .choose: DS.Symbol.saveChoose
        case .fromTV: DS.Symbol.saveFromTV
        case .notYet: DS.Symbol.saveNotYet
        case .nothingSaved: DS.Symbol.saveNothing
        }
    }
    /// Pide algo (mirar, decidir o hacer): ámbar. Lo que se arregla solo o no tiene arreglo va en gris.
    var alerts: Bool { self == .failed || self == .choose || self == .nothingSaved }

    var text: Text {
        switch self {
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
}

/// Tu partida de ahora en dos renglones (JP-1A): cuándo se jugó con un solo «hace» y cómo va con la TV, con su ícono; debajo,
/// qué pasa con ella si hay algo que decir. La usan la hoja «Partidas» y la tarjeta «Tu partida» de la ficha (JL-B).
struct GameSaveStatus: View {
    let save: GameItem.Save
    /// Cuándo se jugó la de ahora (aquí o, si llega de la TV, allá).
    let played: Date?
    /// La TV contestó, pero no guarda este juego (`GameSaves.tvLacksIt`).
    var tvLacksIt = false
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            Label { title.recipe(.label, color: DS.text).fixedSize(horizontal: false, vertical: true) } icon: { GameSaveGlyph(save: save) }
            if let detail { detail.recipe(.footnote, color: DS.textMuted).fixedSize(horizontal: false, vertical: true) }   // entero, nunca «…»
        }
        .accessibilityElement(children: .combine)
    }

    private var ago: Text? { played.map { Text($0, format: .relative(presentation: .named, unitsStyle: .abbreviated)) } }

    private var title: Text {
        switch save {
        case .synced: ago.map { Text("Jugada \($0) · al día con la TV") } ?? Text("Al día con la TV")
        case .pending: ago.map { Text("Jugada \($0)") } ?? save.text
        case .failed: Text("No se pudo mandar")
        case .fromTV: Text("Lo último lo jugaste en la TV")
        default: save.text
        }
    }

    private var detail: Text? {
        switch save {
        case .pending: ago == nil ? nil : Text("Va a la TV cuando vuelvas a casa.")
        case .failed: Text("Se reintenta solo. La de aquí está a salvo.")
        case .fromTV:
            if let played, let ago { Text("Jugada \(ago) · \(Text(verbatim: saveStamp(played, env))) · se trae al abrir") } else { Text("Se trae al abrir.") }
        case .notYet: tvLacksIt ? Text("Falta agregarla en la TV; mientras, se guarda en este iPhone.") : nil
        default: nil
        }
    }
}

/// JL-B (Fer, 15 dic 2026): la única puerta a tus partidas en la ficha, bajo de qué trata (antes una tarjeta «Partidas» y un
/// renglón que abrían lo mismo). La foto chica de dónde te quedaste, «Tu partida» y cómo va; con letra grande la foto se
/// quita para que el texto quepa entero. Un juego que sigue en la TV dice «Tu partida en la TV» y abre sus anteriores.
struct GameSaveDoor: View {
    let game: GameItem
    let photo: URL?
    /// Cómo va la de aquí; nil si el juego sigue en la TV (no se ha jugado aquí).
    let save: GameItem.Save?
    let played: Date?
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        Button(action: open) {
            HStack(spacing: DS.Space.s4) {
                if let photo, !typeSize.isAccessibilitySize {
                    GameSavePhoto(url: photo, game: game).frame(width: DS.Games.savePhotoWidth)
                }
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Text(save == nil ? "Tu partida en la TV" : "Tu partida").recipe(.labelLarge, color: DS.text)
                    if let save {
                        GameSaveStatus(save: save, played: played)
                    } else {
                        Label { tvLine.recipe(.label, color: DS.textMuted).fixedSize(horizontal: false, vertical: true) }
                              icon: { Image(systemName: "tv").font(DS.TextRecipe.label.font).foregroundStyle(DS.textMuted) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward").font(DS.TextRecipe.caption.font).foregroundStyle(DS.textMuted).accessibilityHidden(true)
            }
            .padding(DS.Space.s2)
            .frame(minHeight: DS.Size.touchTarget)
            .dsCard(.row)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Abre tus partidas"))
        .accessibilityIdentifier("game-saves-door")
    }

    private var tvLine: Text {
        guard let played else { return Text("Se guarda en la TV") }
        return Text("Jugada \(Text(played, format: .relative(presentation: .named, unitsStyle: .abbreviated))) · \(Text(verbatim: saveStamp(played, env)))")
    }
}

// Lo que la ficha dice con palabras fijas (las mismas de la TV donde aplica).
extension GameDetailView {
    /// Fase 7: lo que viaja con un juego de Switch, con las palabras de la TV (`extras` en menus-settings.js).
    static func extrasText(_ game: GameItem) -> Text? {
        switch (game.withUpdate, game.extras) {
        case (false, 0): nil
        case (true, 0): Text("Con su actualización")
        case (true, 1): Text("Con su actualización · 1 extra")
        case (true, let n): Text("Con su actualización · \(n) extras")
        case (false, 1): Text("1 extra")
        case (false, let n): Text("\(n) extras")
        }
    }

    /// Cómo va la copia en tu OneDrive (fase 8), con las mismas palabras que la TV (`cloudValue` en menus-settings.js;
    /// design/vocabulario.json lo cuida). El porcentaje se trunca en los dos: nunca «100 %» antes de terminar.
    static func cloudText(_ cloud: OrbitalRemote.Cloud) -> Text {
        switch cloud.state {
        case "listo": Text("En tu OneDrive")
        case "subiendo": Text("Subiendo \(Int(cloud.fraction * 100))\u{00A0}%")
        case "preparando": Text("Preparando")
        case "problema": Text("No se pudo subir")
        default: Text("En fila para subir")
        }
    }

    /// Qué pasa al bajar: de dónde viene y si te avisa (solo con permiso de avisos).
    static func downloadNote(cloud: Bool, notifies: Bool) -> LocalizedStringKey {
        switch (cloud, notifies) {
        case (true, true): "Se baja aunque cierres Orbital: en casa, de la TV; fuera, de tu OneDrive. Te aviso al terminar."
        case (true, false): "Se baja aunque cierres Orbital: en casa, de la TV; fuera, de tu OneDrive."
        case (false, true): "Se baja en casa, por wifi, aunque cierres Orbital. Te aviso al terminar."
        case (false, false): "Se baja en casa, por wifi, aunque cierres Orbital."
        }
    }

    /// Por qué «Guardar en OneDrive» no se puede ahora, en el subtítulo del menú.
    static func cloudBlocked(_ game: GameItem, reachable: Bool) -> LocalizedStringResource {
        if !game.cloudOk { return "Falta el permiso de OneDrive en la TV" }
        if !(game.tvFile || game.downloadable) && game.cloud == nil { return "La TV no tiene su archivo" }
        return reachable ? "Falta el permiso de OneDrive en la TV" : "Con la TV al alcance"
    }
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

/// La ficha del juego en reposo (15 dic 2026): el arte cede hasta que «Tu partida» (JL-B; sin ella, las tarjetas) quede arriba de las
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
