import OrbitalCore
import OrbitalPartidas
import SwiftUI

// PZ-C · PZH-1 · PZM-A (Fer, 14 dic 2026: «Vamos con tu sugerencia, solamente pule el que es acostado»). La pausa de los
// juegos, una sola para los que se juegan dentro (GameInsideView), el de muestra (GamePlayView) y la de regreso de una app de
// consola (GameAwayPause). El juego se queda a la vista: arriba, el nombre y la línea de tu partida;
// abajo, tus momentos, las teclas con su nombre y, en el rincón del pulgar, «Volver» y «Seguir». Acostado, una columna
// angosta a un lado. PV-A (Fer, 14 dic 2026: «Como el reproductor»): sin franja ni barra; cada control flota solo en un
// círculo o cápsula de vidrio oscuro como los del reproductor, sobre un velo (`ArtVeil`) que deja leer sobre un juego claro
// (`DesignRulesTests.testThePauseLooksLikeThePlayerControls`). Dónde va lo decide `GamePauseStage` con `PlanDePausa`, el
// mismo plan que sigue `PausaOrbital` en GameCube y Xbox.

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
    /// D2-C (15 dic 2026): la pausa de un juego que sigue en su app de consola dice «Terminar y volver» y «Seguir jugando»;
    /// las demás, «Volver» y «Seguir». VoiceOver dice la palabra entera (o «Volver a Orbital»), con su pista.
    var backWord: LocalizedStringKey = "Volver"
    var backHint: Text = Text("Sigues justo aquí al volver")
    var backSymbol = "arrow.uturn.backward"
    var resumeWord: LocalizedStringKey = "Seguir"
    private var backLabel: Text { backWord == "Volver" ? Text("Volver a Orbital") : Text(backWord) }
    let moments: Moments
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.gamePauseLayout) private var layout
    @Environment(\.gamePauseWidth) private var gameWidth
    /// El alto de «Volver» y «Seguir», que crece con la letra: con letra muy grande las dos siguen midiendo igual.
    @ScaledMetric(relativeTo: .subheadline) private var resumeHeight = DS.Games.pauseResume
    /// Con letra muy grande, «Volver» y «Seguir» solo con la palabra y de alto fijo: su alto escalado (~157 pt) se comía la
    /// pantalla.
    private var bigType: Bool { typeSize.isAccessibilitySize }
    /// Y de pie, «Volver» encima de «Seguir», los dos a todo lo ancho: lado a lado no cabía «Seguir». Acostado (AX1-B, Fer,
    /// 14 dic 2026), «Volver» sigue en su círculo junto a «Seguir», en un renglón.
    private var actionsStacked: Bool { bigType && !backIsCircle }
    /// Acostado, «Volver» de siempre es solo su círculo. Otra palabra («Terminar y volver») se escribe: un círculo con el
    /// mismo ícono se confundía con «Volver» (revisión del 15 dic 2026).
    private var backIsCircle: Bool { layout.form.deLado && backWord == "Volver" }
    /// Con letra muy grande, el nombre y la línea de tu partida se achican antes de partirse letra por letra.
    private var headShrink: CGFloat { bigType ? DS.Games.pauseNameShrink : 1 }
    private var actionHeight: CGFloat { bigType ? DS.Games.pauseResume : resumeHeight }
    /// De pie, lo que se mide una vez (no en cada cuadro al deslizar): el marco de lo que se desliza en la pausa
    /// (`GamePauseVeil.space`), el alto de su contenido, el del nombre y dónde empiezan los controles dentro del contenido.
    @State private var scrollFrame: CGRect = .zero
    @State private var contentHeight: CGFloat = 0
    @State private var headHeight: CGFloat = 0
    @State private var controlsOffset: CGFloat = 0
    @State private var paneHeight: CGFloat = 0
    /// De pie, lo de arriba no cabe y se desliza (letra muy grande).
    private var scrolls: Bool { contentHeight > scrollFrame.height + 1 }
    /// De pie: hasta dónde baja la franja de arriba (los avisos del juego van debajo), también cuando lo de arriba se desliza.
    private var headBottom: CGFloat { headHeight + DS.Games.pauseAir * 2 }
    /// De pie, en la pausa: dónde acaba el nombre y dónde empiezan los controles (el velo va pegado a ellos). Si no cabe y se
    /// desliza, el velo va firme desde donde empieza lo que se desliza.
    private var veilHead: CGFloat { scrollFrame.minY + headHeight }
    private var veilControls: CGFloat {
        scrolls ? scrollFrame.minY : scrollFrame.minY + controlsOffset
    }

    init(title: String, keys: [GamePauseKey], more: [GamePauseKey] = [], saved: Text? = nil, savedShort: Text? = nil,
         savedMark: String? = nil, leaving: Bool = false, writing: Bool = false, resume: @escaping () -> Void,
         back: @escaping () -> Void, backWord: LocalizedStringKey = "Volver", backHint: Text = Text("Sigues justo aquí al volver"),
         backSymbol: String = "arrow.uturn.backward", resumeWord: LocalizedStringKey = "Seguir", @ViewBuilder moments: () -> Moments) {
        self.title = title; self.keys = keys; self.more = more; self.saved = saved; self.savedShort = savedShort
        self.savedMark = savedMark; self.leaving = leaving; self.writing = writing; self.resume = resume; self.back = back
        self.backWord = backWord; self.backHint = backHint; self.backSymbol = backSymbol; self.resumeWord = resumeWord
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
        .preference(key: GamePauseFormKey.self, value: GamePauseSpot(form: layout.form, below: headBottom, above: scrolls ? paneHeight - scrollFrame.maxY : nil))
        // Sin ✕ (Fer, 11 dic 2026): se cierra con «Seguir», tocando el juego, con Esc o con B o inicio en el mando (PM-A).
        .background { Button("Cerrar y seguir jugando", action: resume).shownKeyboardShortcut(.cancelAction).hidden().disabled(writing) }
    }

    /// De pie (y en el Duo abierto, el iPad y la Mac): el nombre arriba sobre el velo y, abajo, los controles sueltos; con
    /// ancho máximo y al centro.
    private var standing: some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            // Lo que tocas nunca queda fuera: si no cabe (letra muy grande), lo de arriba se desliza y «Volver | Seguir» se
            // quedan fijos abajo (el velo, firme desde donde empieza lo que se desliza). Un solo `ScrollView`, que solo se
            // desliza si no cabe, y no dos copias con `ViewThatFits`: cada copia de «Tus momentos» tenía su estado y, al
            // abrirlo o al salir «Guardando el momento…», saltaba a la otra y se cerraba sola.
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.s4) {
                    head.frame(maxWidth: .infinity, alignment: .leading)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headHeight = $0 }
                    Spacer(minLength: 0)
                    VStack(alignment: .leading, spacing: DS.Space.s4) { moments; keyRow }
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(GamePauseVeil.content)).minY } action: { controlsOffset = $0 }
                }
                .frame(minHeight: scrollFrame.height, alignment: .top)
                .coordinateSpace(.named(GamePauseVeil.content))
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .contentShape(Rectangle())   // atrapa el dedo en todo su ancho: deslizar en el hueco junto al texto reanudaba el juego
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(GamePauseVeil.space)) } action: { scrollFrame = $0 }
            status
            actions
        }
        .padding(DS.Games.pauseAir)
        .frame(maxWidth: min(DS.Games.pauseWidth, gameWidth ?? .infinity), maxHeight: .infinity)
        .frame(maxWidth: .infinity)
        .background { GamePauseVeil(form: layout.form, headBottom: veilHead, controlsTop: veilControls) }
        .coordinateSpace(.named(GamePauseVeil.space))
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { paneHeight = $0 }
    }

    /// PZH-1: acostado, una columna angosta del lado contrario a la isla; el juego grande del otro lado. Todo cabe sin deslizar
    /// en el SE de lado (si la letra es muy grande, lo de arriba se desliza y «Volver | Seguir» se quedan fijos abajo).
    private func lying(left: Bool) -> some View {
        HStack(spacing: 0) {
            if !left { Spacer(minLength: 0) }
            sideBar
            .frame(width: layout.sideWidth)
            .frame(maxHeight: .infinity)
            // El velo, solo del ancho de la columna y el hueco hasta el juego (no de toda la pantalla ni sobre el juego).
            .background { GamePauseVeil(form: layout.form).padding(left ? .trailing : .leading, -DS.Games.pauseSideVeil) }
            if left { Spacer(minLength: 0) }
        }
    }

    private var sideBar: some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            // Lo que tocas nunca queda fuera: si no cabe, solo lo de arriba se desliza (un solo `ScrollView`, ver `standing`).
            ScrollView { VStack(alignment: .leading, spacing: DS.Space.s4) { head; moments; keyRow }.frame(maxWidth: .infinity, alignment: .leading) }
                .scrollBounceBehavior(.basedOnSize).contentShape(Rectangle())   // atrapa el dedo en todo su ancho: deslizar en el hueco junto al texto reanudaba el juego
            status
            actions
        }
        .padding(DS.Games.pauseAir)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            // PP-1: solo el nombre del juego.
            // Con letra muy grande, acostada, el nombre y la línea se partían letra por letra («Po / k…»): se achican.
            Text(verbatim: title).recipe(layout.form.deLado ? .labelLarge : .cardTitle).lineLimit(2).minimumScaleFactor(headShrink)
            // PZM-A: corta y con cuándo; de lado, aún más corta (siempre dice adónde va).
            if let line = layout.form.deLado ? savedShort ?? saved : saved {
                Group {
                    if let savedMark, !bigType { Label { line } icon: { Image(systemName: savedMark) }.recipe(.footnote, color: DS.textMuted) }
                    else { line.recipe(.footnote, color: DS.textMuted) }
                }
                .lineLimit(bigType ? 2 : nil).minimumScaleFactor(headShrink)
                .accessibilityIdentifier("pause-game-saved")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// Sonido y Acelerar siempre; Trucos, Piel y Botones sueltos si caben y si no en «Más» (`PlanDePausa.juntaEnMas`; un «Más»
    /// de una sola no se hace). Cada tecla es un círculo de vidrio como los botones del reproductor, con su nombre debajo, en
    /// columnas iguales (los centros quedan parejos aunque un nombre sea más largo). Con letra muy grande, en lista con el
    /// nombre al lado (se lee completo).
    private var keyRow: some View {
        let big = typeSize.isAccessibilitySize
        let all = keys + more
        let loose = PlanDePausa.sueltas(de: all.count, siempre: keys.count,
                                        junta: PlanDePausa.juntaEnMas(letraGrande: big, duoCerrado: layout.tight, forma: layout.form))
        let shown = Array(all.prefix(loose)), gathered = Array(all.dropFirst(loose))
        let row = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Space.s2)) : AnyLayout(HStackLayout(alignment: .top, spacing: DS.Space.s2))
        return row {
            ForEach(shown) { key in
                Button(action: key.action) { GamePauseKeyLabel(name: key.name, symbol: key.symbol, active: key.active, inline: big) }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, alignment: big ? .leading : .center)
                    .accessibilityLabel(key.name)   // el nombre, no el ícono (no-es-título: el nombre de una tecla)
                    .accessibilityHint(key.hint ?? Text(verbatim: ""))
                    .accessibilityAddTraits(key.active ? .isSelected : [])
                    .accessibilityIdentifier("pause-key-\(key.id)")
            }
            if !gathered.isEmpty {
                // El Menu va encima de la tecla dibujada: como etiqueta de un Menu, la tecla perdía el aire entre el círculo y su nombre.
                // Dibujada como botón (sin acción ni toque) para que se apague igual que las demás mientras se guarda.
                Button {} label: { GamePauseKeyLabel(name: Text("Más"), symbol: "ellipsis", inline: big) }
                    .buttonStyle(.plain)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .frame(maxWidth: .infinity, alignment: big ? .leading : .center)
                    .overlay {
                        Menu {
                            ForEach(gathered) { key in
                                Button(action: key.action) { Label { key.name } icon: { Image(systemName: key.symbol) } }
                            }
                        } label: {
                            Color.clear.contentShape(Rectangle())
                        }
                        .accessibilityLabel(Text("Más"))
                        .accessibilityIdentifier("pause-key-more")
                    }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var status: some View {
        if leaving { DSInlineProgress(text: Text("Guardando tu partida…")) }
        else if writing { DSInlineProgress(text: Text("Guardando el momento…")) }
    }

    /// En el rincón del pulgar, donde está el botoncito que abrió la pausa: «Volver» (sale directo, guardando dónde ibas) y
    /// «Seguir», ancho, de vidrio teñido de turquesa hasta su orilla. De lado, «Volver» es solo su círculo, del alto de
    /// «Seguir». Las dos con la misma letra (la jerarquía la da el turquesa) y el mismo vidrio recortado: responden igual.
    private var actions: some View {
        let order = actionsStacked ? AnyLayout(VStackLayout(spacing: DS.Space.s2)) : AnyLayout(HStackLayout(spacing: DS.Space.s2))
        return order {
            Button(action: back) {
                if backIsCircle {   // acostado, también con letra muy grande (AX1-B)
                    // Un círculo de vidrio del alto de «Seguir», con su misma letra (`labelLarge`). Con letra muy grande, círculo
                    // e ícono con tope: «Seguir» se queda el resto del renglón y se lee entero (antes quedaba «S…»).
                    Group {
                        if bigType {
                            Image(systemName: backSymbol).resizable().scaledToFit().fontWeight(DS.Weight.strong)
                                .frame(width: DS.Games.pauseBackGlyph, height: DS.Games.pauseBackGlyph)
                        } else {
                            Image(systemName: backSymbol).font(DS.TextRecipe.labelLarge.font)
                        }
                    }
                        .foregroundStyle(DS.text)
                        .frame(width: actionHeight, height: actionHeight)
                        .background {
                            Circle().fill(.clear)
                                .playerSheetGlass(in: Circle())   // sobre el juego, del color de lo que juegas (CL-C)
                                .clipShape(Circle())
                        }
                        .contentShape(Circle())
                } else {
                    actionLabel(backWord, symbol: backSymbol)
                        .lineLimit(1).minimumScaleFactor(DS.Size.statScale)   // con letra muy grande, un renglón que se achica
                        .padding(.horizontal, DS.Space.s4).padding(.vertical, actionsStacked ? DS.Space.s2 : 0)
                        .frame(maxWidth: actionsStacked ? .infinity : nil, minHeight: actionHeight)
                        .background {
                            Capsule().fill(.clear)
                                .playerSheetGlass(in: Capsule())   // sobre el juego, del color de lo que juegas (CL-C)
                                .clipShape(Capsule())
                        }
                        .contentShape(Capsule())
                }
            }
            .buttonStyle(.plain)
            .disabled(writing)
            .accessibilityLabel(backLabel)
            .accessibilityHint(backHint)
            .accessibilityIdentifier("pause-back")
            Button(action: resume) {
                actionLabel(resumeWord, symbol: "play.fill")
                    .lineLimit(1).minimumScaleFactor(bigType ? DS.Games.pauseResumeShrink : DS.Size.statScale)   // acostado con letra muy grande se partía letra por letra
                    .padding(.horizontal, DS.Space.s4)   // con letra muy grande, la palabra no toca la orilla de la cápsula
                    .padding(.vertical, actionsStacked ? DS.Space.s2 : 0)
                    .frame(maxWidth: .infinity, minHeight: actionHeight)
                    .background {
                        // Recortado a su cápsula: el turquesa llega a la orilla, sin el contorno oscuro del vidrio (la regla del ×2).
                        Capsule().fill(.clear)
                            .glassEffect(.regular.tint(DS.Games.pauseResumeTint).interactive(), in: Capsule())
                            .clipShape(Capsule())
                    }
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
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

/// «Tus momentos» en la pausa (PV-A): una cápsula de vidrio con la última foto y la cuenta; al tocarla se abren los últimos
/// tres y «Todos» (la colección). Junto a ella, «Guardar» en su círculo. Tocar una foto vuelve a ese instante; mantenerla abre
/// «Volver aquí» y «Borrar». Un juego nuevo invita a guardar el primero.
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            if expanded { opened.transition(.opacity) }
            // PP-2B: «Guardar» vive con tus momentos, también sin ninguno.
            HStack(alignment: .center, spacing: DS.Space.s2) {
                Button { withAnimation(DS.Motion.base(reduceMotion)) { expanded.toggle() } } label: { capsule }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Tus momentos, \(Int(total)) de \(InsideStates.keep)"))
                    .accessibilityValue(expanded ? Text("Abierta") : Text("Cerrada"))
                    .accessibilityHint(expanded ? Text("Esconde tus momentos") : Text("Muestra tus momentos"))
                    .accessibilityIdentifier("pause-moments")
                Spacer(minLength: 0)   // «Guardar» en la orilla
                Button(action: save) { PlayerCircleGlyph(symbol: DS.Symbol.saveState, sheetGlass: true, glyphSize: typeSize.isAccessibilitySize ? DS.Games.pauseBackGlyph : nil) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Guardar un momento"))
                    .accessibilityHint(full ? Text("Reemplaza el más viejo") : Text(verbatim: ""))
                    .accessibilityIdentifier("pause-moments-save")
            }
        }
    }

    /// Abierta: los últimos tres y «Todos» (acostado, el último a todo lo ancho); sin ninguno, la invitación a guardar el
    /// primero.
    @ViewBuilder private var opened: some View {
        if let last = moments.first {
            if layout.form.deLado { wide(last) } else { row }
        } else {
            Text("Guarda un momento y vuelve a él cuando quieras.").recipe(.footnote, color: DS.textMuted)
                .multilineTextAlignment(.leading)
        }
    }

    /// MD1-B (Fer, 14 dic 2026): acostado, el último momento llena el ancho de la columna, para reconocer de un vistazo en qué
    /// parte ibas (en tres por renglón salía del tamaño de una estampa); debajo, cuándo fue y «Todos».
    private func wide(_ last: GameMoment) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            GameMomentButton(moment: last, open: open, delete: delete, caption: false)
            HStack(spacing: DS.Space.s1) {
                Text(last.date, format: .relative(presentation: .named, unitsStyle: .abbreviated)).recipe(.caption, color: DS.textMuted)
                Text(verbatim: "·").recipe(.caption, color: DS.textMuted).accessibilityHidden(true)
                Button(action: all) {
                    HStack(spacing: DS.Space.s1) {
                        Text("Todos").recipe(.caption, color: DS.text)
                        Image(systemName: "chevron.right").font(DS.TextRecipe.footnote.font).foregroundStyle(DS.text)
                    }
                    .frame(minHeight: DS.PlayerPanel.circle).contentShape(Rectangle())   // del alto de un toque
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Todos tus momentos, \(Int(total)) de \(InsideStates.keep)"))
                .accessibilityIdentifier("pause-moments-all")
            }
            .lineLimit(1).minimumScaleFactor(DS.Size.statScale)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// La cápsula: la última foto (redonda como ella, con su aire) y «Tus momentos · 4 de 12» (de lado, «Momentos · 4»); sin
    /// ninguno, solo el ícono del juego.
    private var capsule: some View {
        HStack(spacing: DS.Space.s2) {
            Group {
                if let last = moments.first { GameMomentPhoto(photo: last.photo, round: true) }
                else { Image(systemName: DS.Symbol.missingGame).font(DS.TextRecipe.secondary.font).foregroundStyle(DS.textMuted).dsChromeType() }
            }
            .frame(width: DS.Games.momentChip * DS.Games.momentAspect, height: DS.Games.momentChip)
            (layout.form.deLado ? Text("Momentos · \(Int(total))") : Text("Tus momentos · \(Int(total)) de \(InsideStates.keep)"))
                .recipe(.labelLarge).monospacedDigit().lineLimit(1).minimumScaleFactor(DS.Size.statScale).dsChromeType()   // con tope, como el chevron: con letra muy grande quedaba «M…»
            Image(systemName: expanded ? "chevron.down" : "chevron.up").font(DS.TextRecipe.footnote.font).foregroundStyle(DS.textMuted).dsChromeType()
        }
        .padding(.leading, DS.Space.s2).padding(.trailing, DS.Space.s4)
        .frame(minHeight: DS.PlayerPanel.circle)
        .background {
            Capsule().fill(.clear)
                .playerSheetGlass(in: Capsule())   // sobre el juego, del color de lo que juegas (CL-C)
                .clipShape(Capsule())
        }
        .contentShape(Capsule())
    }

    /// Los últimos tres y «Todos».
    private var row: some View {
        HStack(alignment: .top, spacing: DS.Space.s2) {
            ForEach(moments.prefix(InsideStates.inPause)) { moment in
                GameMomentButton(moment: moment, open: open, delete: delete)
            }
            // Con 4 o más, sin huecos (antes el rango quedaba al revés y la app se cerraba al guardar el cuarto).
            ForEach(0 ..< InsideStates.pauseGaps(moments.count), id: \.self) { _ in Spacer(minLength: 0).frame(maxWidth: .infinity) }
            Button(action: all) {
                // Una tecla más: su círculo con el nombre debajo, como Sonido o Acelerar.
                GamePauseKeyLabel(name: Text("Todos"), symbol: "square.grid.2x2")
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
            .accessibilityLabel(Text("Todos tus momentos, \(Int(total)) de \(InsideStates.keep)"))
            .accessibilityIdentifier("pause-moments-all")
        }
        // Su alto, no el que sobre: acostado, la columna le daba poco y las fotos quedaban diminutas (revisión de PV-A).
        .fixedSize(horizontal: false, vertical: true)
    }
}
/// PV-A: una tecla de la pausa como los botones del reproductor (`PlayerCircleGlyph`), con su nombre debajo; prendida, en
/// turquesa. Con letra muy grande, el nombre al lado.
private struct GamePauseKeyLabel: View {
    let name: Text
    let symbol: String
    var active = false
    var inline = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Con letra muy grande el ícono no se sale de su círculo y el nombre se achica (se partía letra por letra, «So / ni…»),
        // también debajo del círculo («Todos», en la fila de momentos).
        let big = inline || typeSize.isAccessibilitySize
        let glyph = PlayerCircleGlyph(symbol: symbol, tint: active ? DS.switchOn : DS.text, sheetGlass: true, glyphSize: big ? DS.Games.pauseBackGlyph : nil)
        if inline {
            HStack(spacing: DS.Space.s2) { glyph; name.recipe(.labelLarge).lineLimit(1).minimumScaleFactor(DS.Games.pauseNameShrink) }
        } else {
            VStack(spacing: DS.Space.s1) {
                glyph
                name.recipe(.caption).lineLimit(big ? 1 : 2).minimumScaleFactor(big ? DS.Games.pauseNameShrink : 1).multilineTextAlignment(.center)
            }
            .frame(minWidth: DS.PlayerPanel.circle)
        }
    }
}

private extension GamePause {
    /// «Volver» y «Seguir»: con letra muy grande, solo la palabra (el ícono, del tamaño de la letra, no dejaba lugar y la cortaba).
    @ViewBuilder func actionLabel(_ title: LocalizedStringKey, symbol: String) -> some View {
        if bigType { Text(title).recipe(.labelLarge, color: DS.text) } else { Label(title, systemImage: symbol).recipe(.labelLarge, color: DS.text) }
    }
}

/// El velo de la pausa (PV-A, como arriba en el reproductor), pegado a lo que deja leer: de pie, suave bajo el nombre y
/// firme desde `pauseVeilLead` antes de los controles hasta abajo (el juego no queda apagado); acostado, del ancho de la
/// columna y su margen. El juego se sigue viendo y tocarlo sigue jugando.
private struct GamePauseVeil: View {
    /// Donde se miden el nombre, los controles y el velo.
    nonisolated static let space = "game-pause"
    /// De pie, el contenido de lo que se desliza: ahí se mide dónde empiezan los controles sin releerlo al deslizar.
    nonisolated static let content = "game-pause-content"
    let form: PlanDePausa.Forma
    /// De pie, en la pausa: dónde acaba el nombre y dónde empiezan los controles.
    var headBottom: CGFloat = 0
    var controlsTop: CGFloat = 0

    var body: some View {
        GeometryReader { box in
            let frame = box.frame(in: .named(Self.space))
            switch form {
            case .abajo:
                ZStack {
                    ArtVeil(kind: .top, at: share(headBottom + DS.Games.pauseVeilLead, in: frame), strength: .soft)
                    if controlsTop > 0 {
                        ArtVeil(kind: .bottom, at: share(controlsTop - DS.Games.pauseVeilLead, in: frame), until: share(controlsTop, in: frame))
                    }
                }
            case .lado(let left):
                ArtVeil(kind: .leading, until: Double(max(frame.width - DS.Games.pauseSideVeil, 0) / max(frame.width, 1)))
                    .scaleEffect(x: left ? 1 : -1)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Dónde cae esta altura de la pantalla en el velo (0 arriba, 1 abajo).
    private func share(_ y: CGFloat, in frame: CGRect) -> Double {
        Double(min(max((y - frame.minY) / max(frame.height, 1), 0), 1))
    }
}
