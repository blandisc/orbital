import OrbitalCore
import OrbitalPartidas
import SwiftUI

// PX-B · MO-B (Fernando, 3 dic 2026: «vamos con tu sugerencia»). La pausa de los juegos, una sola para los que se juegan
// dentro (GameInsideView) y los de muestra (GamePlayView): «Seguir» grande arriba, tres teclas (lo que más se toca), tus
// momentos como fotos y lo de vez en cuando abajo. Sube desde abajo y deja el juego congelado a la vista; acostado va a la
// derecha y el juego se hace chico a la izquierda. Siempre de vidrio oscuro: el claro no se leía sobre un juego claro
// (`DesignRulesTests.testGamePausesAreTheSamePause`).

/// Una tecla de la fila de la pausa (Sonido, Acelerar, Guardar este momento).
struct GamePauseKey: Identifiable {
    let name: Text
    let symbol: String
    var active = false
    /// Lo que no cabe en el nombre («o mantén Orbital»): VoiceOver lo dice.
    var hint: Text?
    let id: String
    let action: () -> Void

    /// La tecla de guardar un momento: se apaga mientras se escribe otro.
    static let save = "save"

    init(_ id: String, name: Text, symbol: String, active: Bool = false, hint: Text? = nil, action: @escaping () -> Void) {
        self.id = id; self.name = name; self.symbol = symbol; self.active = active; self.hint = hint; self.action = action
    }
}

/// La pausa de un juego: el contenido. Dónde se pone lo decide `GamePauseStage`.
struct GamePause<Moments: View, Extras: View>: View {
    let title: String
    let keys: [GamePauseKey]
    /// Qué pasó con la partida del juego (la de su menú, la que va a la TV), bajo el título. Nil en el juego de muestra.
    var saved: Text?
    /// La marca de la línea de arriba: ✓ guardada, ⓘ falta guardar; sin marca si se guarda al salir (GB/GBC).
    var savedMark: String?
    /// Guardando al volver a Orbital: todo queda quieto y se dice.
    var leaving = false
    /// Un momento escribiéndose por detrás: Seguir, Guardar y Volver esperan a que quede (revisión del 14 dic 2026).
    var writing = false
    let resume: () -> Void
    let back: () -> Void
    let moments: Moments
    let extras: Extras
    @Environment(\.dynamicTypeSize) private var typeSize

    init(title: String, keys: [GamePauseKey], saved: Text? = nil, savedMark: String? = nil, leaving: Bool = false, writing: Bool = false,
         resume: @escaping () -> Void, back: @escaping () -> Void, @ViewBuilder moments: () -> Moments,
         @ViewBuilder extras: () -> Extras) {
        self.title = title; self.keys = keys; self.saved = saved; self.savedMark = savedMark; self.leaving = leaving; self.writing = writing
        self.resume = resume; self.back = back; self.moments = moments(); self.extras = extras()
    }

    var body: some View {
        // Tres grupos con aire entre ellos (crítica del 14 dic 2026: todo iba a 8 pt y la salida se leía como un ajuste más):
        // lo de seguir jugando, tus momentos y lo de vez en cuando con la salida.
        VStack(alignment: .leading, spacing: DS.Games.pauseGroupGap) {
            VStack(alignment: .leading, spacing: DS.Space.s2) { head; resumeButton; keyRow }
            moments
            VStack(alignment: .leading, spacing: DS.Space.s2) { extras; backRow }
        }
        .disabled(leaving)
    }

    private var head: some View {
        HStack(spacing: DS.Space.s2) {
            VStack(alignment: .leading, spacing: 0) {
                // PP-1 (Fer, 14 dic 2026): solo el nombre del juego; «en pausa» sobraba (la tarjeta ya lo dice).
                Text(verbatim: title).recipe(.cardTitle).lineLimit(2)
                // El guardado se lee de un vistazo (Fer, 13 dic 2026: «no es claro el guardado»): con su marca, ✓ si ya va a la
                // TV y ⓘ si todavía hay que guardar desde el menú del juego.
                if let saved, let savedMark {
                    Label { saved } icon: { Image(systemName: savedMark) }
                        .recipe(.footnote, color: DS.textMuted)
                        .accessibilityIdentifier("pause-game-saved")
                } else if let saved {
                    saved.recipe(.footnote, color: DS.textMuted).accessibilityIdentifier("pause-game-saved")
                }
            }
            Spacer(minLength: 0)
        }
        // Sin ✕ (Fer, 11 dic 2026: «que tenga comportamiento de tarjeta»): se cierra bajando la tarjeta, tocando el juego o
        // con Esc; VoiceOver, con la barrita.
        .background { Button("Cerrar y seguir jugando", action: resume).shownKeyboardShortcut(.cancelAction).hidden().disabled(writing) }
    }

    /// Lo que haces 9 de cada 10 veces, grande y arriba.
    private var resumeButton: some View {
        Button(action: resume) {
            Label("Seguir", systemImage: "play.fill").font(DS.TextRecipe.cardTitle.font)
                .frame(maxWidth: .infinity, minHeight: DS.Games.pauseResume)
        }
        .dsPrimaryButton(shape: .capsule)
        .disabled(writing)
        .accessibilityIdentifier("pause-resume")
    }

    /// Las teclas de siempre, de un toque y sin leer una lista (las del control y la ficha).
    private var keyRow: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: DS.Space.s2)) : AnyLayout(HStackLayout(spacing: DS.Space.s2))
        return layout {
            ForEach(keys) { key in
                Button(action: key.action) { ActionTileLabel(style: .key, title: key.name, symbol: key.symbol, active: key.active, tint: DS.switchOn) }   // no-es-título: el nombre de una tecla
                    .buttonStyle(.plain)
                    .accessibilityHint(key.hint ?? Text(verbatim: ""))
                    .accessibilityAddTraits(key.active ? .isSelected : [])
                    .disabled(writing && key.id == GamePauseKey.save)
                    .accessibilityIdentifier("pause-key-\(key.id)")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var backRow: some View {
        DSRow(title: Text("Volver a Orbital"), detail: Text("Sigues justo aquí al volver. Tu avance va a la TV"),
              symbol: "arrow.uturn.backward", action: back)
            .disabled(writing)
        if leaving { DSInlineProgress(text: Text("Guardando tu partida…")) }
        else if writing { DSInlineProgress(text: Text("Guardando el momento…")) }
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

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            // Fer, 13 dic 2026: «no es claro el guardado». Los momentos son guardados rápidos de este iPhone; la partida del
            // juego (arriba) es la que va a la TV.
            // PP-2B (Fer, 14 dic 2026): «Guardar» vive con tus momentos, en su encabezado, aunque todavía no haya ninguno;
            // arriba quedan solo Sonido y Acelerar.
            HStack(alignment: .center, spacing: DS.Space.s2) {
                Text("Tus momentos").recipe(.labelLarge)
                Text("Solo en este iPhone").recipe(.caption, color: DS.textMuted)
                Spacer(minLength: 0)
                Button(action: save) { Label("Guardar", systemImage: DS.Symbol.saveState) }
                    .dsSecondaryButton().dsControlSize(.regular)
                    .accessibilityHint(full ? Text("Reemplaza el más viejo") : Text(verbatim: ""))
                    .accessibilityIdentifier("pause-moments-save")
            }
            if moments.isEmpty {
                Button(action: save) {
                    HStack(spacing: DS.Space.s4) {
                        GameMomentPhoto(photo: nil).frame(width: DS.Games.momentMin)
                        Text("Guarda un momento y vuelve a él cuando quieras.").recipe(.footnote, color: DS.textMuted)
                            .multilineTextAlignment(.leading)
                    }
                }
                .buttonStyle(.plain)
            } else {
                HStack(alignment: .top, spacing: DS.Space.s2) {
                    ForEach(moments.prefix(InsideStates.inPause)) { moment in
                        GameMomentButton(moment: moment, open: open, delete: delete)
                    }
                    // Con 4 o más, sin huecos (antes el rango quedaba al revés y la app se cerraba al guardar el cuarto).
                    ForEach(min(moments.count, InsideStates.inPause) ..< InsideStates.inPause, id: \.self) { _ in Spacer(minLength: 0).frame(maxWidth: .infinity) }
                    Button(action: all) {
                        VStack(alignment: .leading, spacing: DS.Space.s1) {
                            RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous).fill(DS.fill)
                                .aspectRatio(DS.Games.momentAspect, contentMode: .fit)
                                .overlay { Text("Todos").recipe(.labelLarge) }
                            Text("\(total) de \(InsideStates.keep)").recipe(.caption, color: DS.textMuted).monospacedDigit()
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
                            GameMomentPhoto(photo: nil)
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

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
        Group {
            if let photo {
                photo.resizable().scaledToFill()
            } else {
                Image(systemName: DS.Symbol.saveState).font(DS.TextRecipe.cardTitle.font).foregroundStyle(DS.text)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(shape.strokeBorder(DS.textFaint, style: StrokeStyle(lineWidth: DS.Stroke.selected, dash: [DS.Space.s1])))
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(DS.Games.momentAspect, contentMode: .fit)
        .clipShape(shape)
        .accessibilityHidden(true)
    }
}

/// Dónde va la pausa. De pie: sube desde abajo, el juego congelado sigue a la vista arriba. Acostado (y el Duo abierto): a la
/// derecha, y el juego (su foto congelada) se hace chico a la izquierda. Tocar el juego cierra la pausa.
struct GamePauseStage<Panel: View>: View {
    /// El cuadro donde se quedó el juego; sin él (el de muestra), acostado se ve el juego de atrás, oscurecido.
    var frozen: Image?
    /// El color del juego (su arte): tiñe la tarjeta desde arriba (11 dic 2026, Fer: «ponle un poquito más de color»).
    var accent: Color = DS.brandMoon
    let resume: () -> Void
    let panel: Panel
    @State private var drag: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(frozen: Image? = nil, accent: Color = DS.brandMoon, resume: @escaping () -> Void, @ViewBuilder panel: () -> Panel) {
        self.frozen = frozen; self.accent = accent; self.resume = resume; self.panel = panel()
    }

    /// El resplandor del color del juego, de arriba hacia abajo (de lado, desde la orilla de adentro).
    private func glow(_ start: UnitPoint, _ end: UnitPoint) -> some View {
        ZStack {
            // El turquesa de la marca siempre (un arte gris no deja la pausa sin color) y encima el color del juego.
            RadialGradient(colors: [DS.brandMoon.opacity(DS.Games.pauseGlow), DS.brandMoon.opacity(DS.Games.pauseGlowEnd)], center: start, startRadius: 0, endRadius: DS.Games.pauseWidth * 0.8)
            LinearGradient(colors: [accent.opacity(DS.Games.pauseGlow), accent.opacity(DS.Games.pauseGlowEnd)], startPoint: start, endPoint: end)
        }
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    var body: some View {
        GeometryReader { box in
            let sideways = box.size.width > box.size.height * DS.Games.pauseSideRatio
            if sideways { side(box.size) } else { bottom }
        }
        .environment(\.colorScheme, .dark)
    }

    private var card: RoundedRectangle { RoundedRectangle(cornerRadius: DS.Radius.xxl, style: .continuous) }

    /// La barrita de arriba: dice que la tarjeta se baja (y se toca para cerrarla).
    private var grabber: some View {
        Capsule().fill(DS.textFaint)
            .frame(width: DS.Size.grabber, height: DS.Size.grabberHeight)
            .frame(maxWidth: .infinity, minHeight: DS.Size.touchTarget)
            .contentShape(Rectangle())
            .onTapGesture(perform: resume)
            .accessibilityElement()
            .accessibilityLabel(Text("Cerrar y seguir jugando"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { resume() }
            .accessibilityIdentifier("pause-grabber")
    }

    /// Bajarla la cierra; subirla cede un poco y regresa (11 dic 2026).
    private var cardDrag: some Gesture {
        DragGesture()
            .onChanged { drag = $0.translation.height }
            .onEnded { g in
                if g.translation.height > DS.Games.pauseDismissDrag || g.predictedEndTranslation.height > DS.Games.pauseDismissDrag * 2 {
                    resume()
                }
                withAnimation(DS.Motion.spring(reduceMotion)) { drag = 0 }
            }
    }

    private var bottom: some View {
        ZStack(alignment: .bottom) {
            DS.scrim.ignoresSafeArea().onTapGesture(perform: resume)
            VStack(spacing: 0) {
                grabber
                ViewThatFits(in: .vertical) {
                    panel.padding([.horizontal, .bottom], DS.Space.s4)
                    ScrollView { panel.padding([.horizontal, .bottom], DS.Space.s4) }.scrollBounceBehavior(.basedOnSize)
                }
            }
            .frame(maxWidth: DS.Games.pauseWidth)
            .background(glow(.top, .center).clipShape(card))
            .glassEffect(.regular.tint(DS.scrimStrong), in: card)
            .padding([.horizontal, .bottom], DS.Space.s2)
            .offset(y: drag > 0 ? drag : drag * DS.Games.pauseRubber)
            .gesture(cardDrag)
        }
    }

    private func side(_ size: CGSize) -> some View {
        HStack(spacing: 0) {
            ZStack {
                if let frozen {
                    DS.video
                    frozen.resizable().scaledToFit().padding(DS.Space.s4).accessibilityLabel(Text("El juego, en pausa"))
                } else {
                    DS.scrim
                }
            }
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture(perform: resume)
            ScrollView { panel.padding(DS.Space.s4) }
                .scrollBounceBehavior(.basedOnSize)
                .frame(width: min(DS.Games.pauseSide, size.width * DS.Games.pauseSideShare))
                .background(glow(.topLeading, .center).clipShape(card))
                .glassEffect(.regular.tint(DS.scrimStrong), in: card)
                .padding(DS.Space.s2)
        }
    }
}

/// PX-B: la pausa sube desde abajo, la misma en los dos juegos; con «Reducir movimiento» solo aparece.
private struct GamePauseTransition: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content.transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
    }
}

extension View {
    /// Cómo entra y sale la pausa de un juego (`GamePauseStage`).
    func gamePauseTransition() -> some View { modifier(GamePauseTransition()) }
}
