import OrbitalCore
import OrbitalPartidas
import SwiftUI

// PZ-C · PZH-1 · PZM-A (Fer, 14 dic 2026: «Vamos con tu sugerencia, solamente pule el que es acostado»). La pausa de los
// juegos, una sola para los que se juegan dentro (GameInsideView), el de muestra (GamePlayView) y la de regreso de una app de
// consola (GameAwayPause). El juego se queda a la vista: arriba, una franja de vidrio con el nombre y la línea de tu partida;
// abajo, una barra con tus momentos, las teclas con su nombre y, en el rincón del pulgar, «Volver» y «Seguir». Acostado, una
// barra angosta a un lado. Siempre de vidrio oscuro (`DesignRulesTests.testGamePausesAreTheSamePause`); dónde va lo decide
// `GamePauseStage` con `PlanDePausa`, el mismo plan que sigue `PausaOrbital` en GameCube y Xbox.

/// Una tecla de la pausa (Sonido, Acelerar, Trucos, Piel, Botones): un ícono con su nombre.
struct GamePauseKey: Identifiable {
    let name: Text
    let symbol: String
    var active = false
    /// Lo que no cabe en el nombre («o mantén Orbital»): VoiceOver lo dice.
    var hint: Text?
    let id: String
    let action: () -> Void

    init(_ id: String, name: Text, symbol: String, active: Bool = false, hint: Text? = nil, action: @escaping () -> Void) {
        self.id = id; self.name = name; self.symbol = symbol; self.active = active; self.hint = hint; self.action = action
    }
}

/// La pausa de un juego: el contenido. Dónde va (abajo o de lado) lo dice `GamePauseStage`.
struct GamePause<Moments: View>: View {
    let title: String
    /// Lo de siempre, siempre a la vista (Sonido, Acelerar).
    let keys: [GamePauseKey]
    /// Lo de vez en cuando (Trucos, Piel, Botones): sueltas si caben; con letra grande, en el Duo cerrado y acostado, en «Más».
    var more: [GamePauseKey] = []
    /// PZM-A: la línea de tu partida (la del menú del juego, la que va a la TV), bajo el nombre. Nil en el de muestra.
    var saved: Text?
    /// …y corta, para la barra de lado («Guardada hace 2 min»).
    var savedShort: Text?
    /// Su marca: ✓ guardada, ⓘ aún sin guardar; sin marca si se guarda al salir (GB/GBC).
    var savedMark: String?
    /// Guardando al volver a Orbital: todo queda quieto y se dice.
    var leaving = false
    /// Un momento escribiéndose por detrás: Seguir, Guardar y Volver esperan a que quede (revisión del 14 dic 2026).
    var writing = false
    let resume: () -> Void
    let back: () -> Void
    let moments: Moments
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.gamePauseLayout) private var layout
    /// De pie: hasta dónde baja la franja de arriba (los avisos del juego van debajo).
    @State private var headBottom: CGFloat = 0

    init(title: String, keys: [GamePauseKey], more: [GamePauseKey] = [], saved: Text? = nil, savedShort: Text? = nil,
         savedMark: String? = nil, leaving: Bool = false, writing: Bool = false, resume: @escaping () -> Void,
         back: @escaping () -> Void, @ViewBuilder moments: () -> Moments) {
        self.title = title; self.keys = keys; self.more = more; self.saved = saved; self.savedShort = savedShort
        self.savedMark = savedMark; self.leaving = leaving; self.writing = writing; self.resume = resume; self.back = back
        self.moments = moments()
    }

    var body: some View {
        Group {
            switch layout.form {
            case .abajo: standing
            case .lado(let left): lying(left: left)
            }
        }
        .disabled(leaving)
        .preference(key: GamePauseFormKey.self, value: GamePauseSpot(form: layout.form, below: headBottom))
        // Sin ✕ (Fer, 11 dic 2026): se cierra con «Seguir», tocando el juego, con Esc o con B o inicio en el mando (PM-A).
        .background { Button("Cerrar y seguir jugando", action: resume).shownKeyboardShortcut(.cancelAction).hidden().disabled(writing) }
    }

    /// De pie (y en el Duo abierto, el iPad y la Mac): franja arriba, barra abajo, las dos con su ancho máximo y al centro.
    private var standing: some View {
        VStack(spacing: 0) {
            head.padding(DS.Games.pauseAir).frame(maxWidth: .infinity, alignment: .leading).gamePauseGlass(from: .top)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headBottom = $0 + DS.Space.s2 * 2 }
            Spacer(minLength: DS.Space.s4)
            ViewThatFits(in: .vertical) {
                bar
                ScrollView { bar }.scrollBounceBehavior(.basedOnSize)
            }
            .fixedSize(horizontal: false, vertical: true)
            .gamePauseGlass(from: .bottom)
        }
        .frame(maxWidth: DS.Games.pauseWidth, maxHeight: .infinity)
        .padding(DS.Space.s2)
    }

    private var bar: some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            moments
            keyRow
            status
            actions
        }
        .padding(DS.Games.pauseAir)
    }

    /// PZH-1: acostado, una barra angosta del lado contrario a la isla; el juego grande del otro lado. Todo cabe sin deslizar
    /// en el SE de lado (si la letra es muy grande, se desliza).
    private func lying(left: Bool) -> some View {
        HStack(spacing: 0) {
            if !left { Spacer(minLength: 0) }
            ViewThatFits(in: .vertical) {
                sideBar
                ScrollView { sideBar }.scrollBounceBehavior(.basedOnSize)
            }
            .frame(width: layout.sideWidth)
            .frame(maxHeight: .infinity)
            .gamePauseGlass(from: left ? .trailing : .leading)
            .padding(.vertical, DS.Space.s2)
            if left { Spacer(minLength: 0) }
        }
    }

    private var sideBar: some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            head
            moments
            keyRow
            Spacer(minLength: 0)
            status
            actions
        }
        .padding(DS.Space.s4)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            // PP-1: solo el nombre del juego.
            Text(verbatim: title).recipe(layout.form.deLado ? .labelLarge : .cardTitle).lineLimit(2)
            // PZM-A: corta y con cuándo; de lado, aún más corta.
            if let line = layout.form.deLado ? savedShort ?? saved : saved {
                Group {
                    if let savedMark { Label { line } icon: { Image(systemName: savedMark) }.recipe(.footnote, color: DS.textMuted) }
                    else { line.recipe(.footnote, color: DS.textMuted) }
                }
                .accessibilityIdentifier("pause-game-saved")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// Sonido y Acelerar siempre; Trucos, Piel y Botones sueltos si caben y si no en «Más» (`PlanDePausa.juntaEnMas`). Con
    /// letra muy grande, en lista con el nombre al lado (se lee completo).
    private var keyRow: some View {
        let big = typeSize.isAccessibilitySize
        let gather = PlanDePausa.juntaEnMas(letraGrande: big, duoCerrado: layout.tight, forma: layout.form)
        let shown = gather ? keys : keys + more
        let shape: ActionTileLabel.KeyShape = big ? .inline : .stacked
        let row = big ? AnyLayout(VStackLayout(spacing: DS.Space.s2)) : AnyLayout(HStackLayout(spacing: DS.Space.s2))
        return row {
            ForEach(shown) { key in
                Button(action: key.action) { ActionTileLabel(style: .key, keyShape: shape, title: key.name, symbol: key.symbol, active: key.active, tint: DS.switchOn) }   // no-es-título: el nombre de una tecla
                    .buttonStyle(.plain)
                    .accessibilityHint(key.hint ?? Text(verbatim: ""))
                    .accessibilityAddTraits(key.active ? .isSelected : [])
                    .accessibilityIdentifier("pause-key-\(key.id)")
            }
            if gather, !more.isEmpty {
                Menu {
                    ForEach(more) { key in
                        Button(action: key.action) { Label { key.name } icon: { Image(systemName: key.symbol) } }
                    }
                } label: {
                    ActionTileLabel(style: .key, keyShape: shape, title: Text("Más"), symbol: "ellipsis")   // no-es-título: el nombre de una tecla
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("pause-key-more")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var status: some View {
        if leaving { DSInlineProgress(text: Text("Guardando tu partida…")) }
        else if writing { DSInlineProgress(text: Text("Guardando el momento…")) }
    }

    /// En el rincón del pulgar, donde está el botoncito que abrió la pausa: «Volver» (sale directo, guardando dónde ibas) y
    /// «Seguir», ancho.
    private var actions: some View {
        HStack(spacing: DS.Space.s2) {
            Button(action: back) {
                Label("Volver", systemImage: "arrow.uturn.backward")
                    .labelStyle(.titleAndIcon)
                    .frame(minHeight: DS.Games.pauseResume)
            }
            .dsSecondaryButton()
            .disabled(writing)
            .accessibilityLabel(Text("Volver a Orbital"))
            .accessibilityHint(Text("Sigues justo aquí al volver"))
            .accessibilityIdentifier("pause-back")
            Button(action: resume) {
                Label("Seguir", systemImage: "play.fill").font(DS.TextRecipe.cardTitle.font)
                    .frame(maxWidth: .infinity, minHeight: DS.Games.pauseResume)
            }
            .dsPrimaryButton(shape: .capsule)
            .disabled(writing)
            .accessibilityIdentifier("pause-resume")
        }
    }
}

/// El botón de Orbital dentro de un juego (Fer, 14 dic 2026: «que siempre aparezca … un botón muy pequeño, elegante,
/// minimalista, transparente»): la marca de Orbital en un círculo de vidrio, abajo a la derecha, que abre la pausa. Es la
/// pieza de OrbitalPartidas (`BotonOrbitalVista`), la misma que ponen las apps de consola (Xbox, GameCube): se ve igual en
/// las cinco consolas. Se toca en 44 pt aunque se vea de 30. `DesignRulesTests.testOneOrbitalButtonInEveryGame` lo cuida.
struct GameOrbitalButton: View {
    let action: () -> Void

    var body: some View {
        BotonOrbitalVista(accion: action)
            .padding(DS.Games.orbitalButtonInset)
            .accessibilityIdentifier("game-orbital-button")
    }
}

/// Un momento guardado (DL-3, MO-B): su foto y cuándo se tomó.
struct GameMoment: Identifiable {
    let id: URL
    let photo: Image?
    let date: Date
}

/// «Tus momentos» en la pausa: los últimos tres como fotos y «Todos» (la colección). Tocar una foto vuelve a ese instante;
/// mantenerla abre «Volver aquí» y «Borrar». Un juego nuevo invita a guardar el primero.
struct GameMomentStrip: View {
    let moments: [GameMoment]
    let total: Int
    let open: (GameMoment) -> Void
    let delete: (GameMoment) -> Void
    let save: () -> Void
    let all: () -> Void
    /// Ya hay 12: guardar reemplaza el más viejo (se avisa antes).
    var full = false
    @Environment(\.gamePauseLayout) private var layout

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            // Fer, 13 dic 2026: «no es claro el guardado». Los momentos son guardados rápidos de este iPhone; la partida del
            // juego (arriba) es la que va a la TV.
            // PP-2B (Fer, 14 dic 2026): «Guardar» vive con tus momentos, en su encabezado, aunque todavía no haya ninguno;
            // arriba quedan solo Sonido y Acelerar.
            // PZ-C: «Tus momentos · 3 de 12» (sin la frase de cada vez); de lado, «Guardar» es solo su ícono.
            HStack(alignment: .center, spacing: DS.Space.s2) {
                Text("Tus momentos · \(total) de \(InsideStates.keep)").recipe(layout.form.deLado ? .footnote : .labelLarge).monospacedDigit()
                Spacer(minLength: 0)
                Button(action: save) {
                    Label("Guardar", systemImage: DS.Symbol.saveState)
                        .labelStyle(GamePauseSaveLabel(iconOnly: layout.form.deLado))
                }
                    .dsSecondaryButton().dsControlSize(.regular)
                    .accessibilityLabel(Text("Guardar un momento"))
                    .accessibilityHint(full ? Text("Reemplaza el más viejo") : Text(verbatim: ""))
                    .accessibilityIdentifier("pause-moments-save")
            }
            if moments.isEmpty {
                // Sin lugar punteado: «Guardar» ya está en el encabezado (revisión del 14 dic 2026).
                Text("Guarda un momento y vuelve a él cuando quieras.").recipe(.footnote, color: DS.textMuted)
                    .multilineTextAlignment(.leading)
            } else {
                HStack(alignment: .top, spacing: DS.Space.s2) {
                    ForEach(moments.prefix(InsideStates.inPause)) { moment in
                        GameMomentButton(moment: moment, open: open, delete: delete)
                    }
                    // Con 4 o más, sin huecos (antes el rango quedaba al revés y la app se cerraba al guardar el cuarto).
                    ForEach(0 ..< InsideStates.pauseGaps(moments.count), id: \.self) { _ in Spacer(minLength: 0).frame(maxWidth: .infinity) }
                    Button(action: all) {
                        VStack(alignment: .leading, spacing: DS.Space.s1) {
                            RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous).fill(DS.fill)
                                .aspectRatio(DS.Games.momentAspect, contentMode: .fit)
                                .overlay { Text("Todos").recipe(.labelLarge) }
                        }
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(Text("Todos tus momentos, \(total) de \(InsideStates.keep)"))
                    .accessibilityIdentifier("pause-moments-all")
                }
            }
        }
    }
}

/// «Todos»: la colección de un juego (hasta 12), la más nueva primero, con su fecha; «Guardar ahora» al final si cabe.
struct GameMomentsGallery: View {
    let title: String
    let moments: [GameMoment]
    let open: (GameMoment) -> Void
    let delete: (GameMoment) -> Void
    let save: () -> Void

    var body: some View {
        ScrollView {
            DSSheet(title: Text("Tus momentos"),
                    subtitle: Text("\(title) · \(moments.count) de \(InsideStates.keep)")) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: DS.Games.momentMin), spacing: DS.Space.s2, alignment: .top)],
                          alignment: .leading, spacing: DS.Space.s4) {
                    ForEach(moments) { moment in GameMomentButton(moment: moment, open: open, delete: delete) }
                    Button(action: save) {
                        VStack(alignment: .leading, spacing: DS.Space.s1) {
                            GameMomentPhoto(photo: nil, saveSlot: true)
                            Text("Guardar ahora").recipe(.caption, color: DS.textMuted).lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .dsSheetContent(bottom: false)   // el aire de abajo lo pone fittedScrollSheet
        }
        .scrollBounceBehavior(.basedOnSize)
        .fittedScrollSheet()
        .preferredColorScheme(.dark)   // vidrio oscuro siempre, como la pausa de la que sale (MO-B)
    }
}

/// Una foto de un momento que se toca (volver) o se mantiene (volver o borrar).
private struct GameMomentButton: View {
    let moment: GameMoment
    let open: (GameMoment) -> Void
    let delete: (GameMoment) -> Void
    @State private var confirming = false

    var body: some View {
        Button { open(moment) } label: {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                GameMomentPhoto(photo: moment.photo)
                Text(moment.date, format: .relative(presentation: .named, unitsStyle: .abbreviated))
                    .recipe(.caption, color: DS.textMuted).lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .contextMenu {
            Button("Volver aquí", systemImage: "arrow.uturn.backward") { open(moment) }
            Button("Borrar", systemImage: "trash", role: .destructive) { confirming = true }
        }
        // Aquí y no en la pantalla: desde «Todos» (una hoja encima) el aviso de la pantalla no salía.
        .confirmationDialog("¿Borrar este momento?", isPresented: $confirming, titleVisibility: .visible) { // ds-exception: sí/no corto y destructivo
            Button("Borrar", role: .destructive) { delete(moment) }
            Button("Conservarlo", role: .cancel) {}
        }
        .accessibilityLabel(Text("Momento de \(moment.date.formatted(.relative(presentation: .named)))"))
        .accessibilityHint(Text("Vuelve a este momento"))
        .accessibilityAction(named: Text("Borrar")) { confirming = true }
    }
}

/// La foto (3:2) o, sin foto, el hueco punteado de «guarda uno».
private struct GameMomentPhoto: View {
    let photo: Image?
    /// El lugar para guardar uno nuevo (solo en «Todos»): punteado y con el ícono de guardar. Un momento sin foto no lo es:
    /// se ve quieto, con el ícono del juego (revisión del 14 dic 2026: el punteado se leía como «agrega aquí»).
    var saveSlot = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
        Group {
            if let photo {
                photo.resizable().scaledToFill()
            } else if saveSlot {
                Image(systemName: DS.Symbol.saveState).font(DS.TextRecipe.cardTitle.font).foregroundStyle(DS.text)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(shape.strokeBorder(DS.textFaint, style: StrokeStyle(lineWidth: DS.Stroke.selected, dash: [DS.Space.s1])))
            } else {
                Image(systemName: DS.Symbol.missingGame).font(DS.TextRecipe.cardTitle.font).foregroundStyle(DS.textMuted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(DS.fill)
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(DS.Games.momentAspect, contentMode: .fit)
        .clipShape(shape)
        .accessibilityHidden(true)
    }
}

/// «Guardar» con su nombre o, en la barra de lado, solo el ícono.
private struct GamePauseSaveLabel: LabelStyle {
    let iconOnly: Bool
    func makeBody(configuration: Configuration) -> some View {
        if iconOnly { configuration.icon } else { Label(configuration) }
    }
}
