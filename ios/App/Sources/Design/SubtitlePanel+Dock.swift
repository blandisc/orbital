import SwiftUI
import OrbitalCore
import OrbitalModels

/// «Audio y subtítulos»: un panel chico sobre el video (no una hoja que lo tapa), para arreglarlos sin dejar de ver la escena.
/// SI-A (Fer, 14 dic 2026: «Implementa la nueva tarjeta de acuerdo a tus recomendaciones»; antes: «se siente como que no
/// parte del app… más fácil, sencillo, vistoso, pero sin perder ninguna funcionalidad») con el estilo OL-A (Fer, 14 dic 2026:
/// «se ve cruda»; eligió OL-A): una sola superficie de vidrio, sin cajas por dentro ni anillo blanco. Arriba, fijas, las
/// pestañas y «?» «Listo»; debajo, lo que se desplaza por dentro si no cabe:
/// - Las pestañas «Audio» y «Subtítulos», con lo que tienes puesto debajo en gris (acostado, «Audio | Subtítulos | Versión»).
/// - Subtítulos: Apagados, Solo carteles, un renglón por idioma (el elegido con ✓, su versión en gris y ‹ 1 de 2 ›), «Otro
///   idioma» y, en gris al final, por qué no hay completos («Tu audio ya va en español»).
/// - Audio: las pistas de este archivo con ✓ y, aparte, los idiomas que solo trae otra versión (antes, otra hoja encima).
/// - Arriba, junto al «?», «Aa» abre «Cómo se ven» en la misma tarjeta: Tamaño y Tiempo con sus «−» «+» y Una línea (PF-B,
///   Fer, 14 dic 2026: sin los circulitos del pie; la tarjeta queda para elegir idioma). De pie, «Versión» es el último renglón.
/// Sigue S1: renglones con palomita sobre la tarjeta, divididos por una raya fina; sin cápsulas ni acordeones.
struct SubtitleDock: View {
    /// Un idioma de subtítulos (o «Apagados», con id vacío).
    struct LanguagePick: Identifiable {
        let id: String
        /// El nombre sin bandera (la bandera la pinta el renglón, en su columna).
        let name: String
        var selected = false
        /// La segunda línea: cuántas versiones hay, o por qué no hay («Sin conexión», «No hay para este video»).
        var detail: String?
        /// Se están buscando sus versiones en internet: la ruedita en el lugar de la palomita.
        var searching = false
        /// Sin conexión y sin subtítulos de ese idioma: se ve apagado y lo dice.
        var unavailable = false
    }
    /// La versión puesta del idioma elegido: su nombre, por qué está ahí («Misma versión») y «2 de 9».
    struct Version: Equatable { let title: String; let reason: String?; let index: Int; let count: Int }
    /// Lo que va bajo una pestaña («🇲🇽 Latino», «Solo carteles») y, en los subtítulos, por qué («Tu audio ya va en español»,
    /// en gris al final de la lista).
    struct Summary: Equatable { let value: String; var detail: String? }
    /// «Solo carteles» (lo que se dice o se lee en otro idioma): si está puesto, qué dice debajo y cómo se pone.
    struct Signs { let selected: Bool; let detail: String; let pick: () -> Void }
    /// Una pista de audio de este archivo, o un idioma que solo trae otra versión (`other`: cambia de archivo).
    struct AudioPick: Identifiable { let id: String; let title: String; var selected = false; var detail: String?; var other = false }
    /// Qué enseña la lista de abajo: lo que lees (de entrada) o lo que oyes.
    enum Side { case read, heard }

    let choices: [LanguagePick]
    let pick: (String) -> Void
    let otherLanguage: () -> Void
    /// Sin conexión: qué subtítulos hay (los del video y los guardados con la descarga); nil con red.
    var offlineNote: String?
    /// nil sin subtítulos o mientras llega la elegida (`loading`).
    let version: Version?
    var loading = false
    let step: (Int) -> Void
    let allVersions: () -> Void
    /// Lo que va bajo las pestañas «Audio» y «Subtítulos».
    var heard = Summary(value: "")
    var read = Summary(value: "")
    var signs: Signs?
    var audio: [AudioPick] = []
    var pickAudio: (AudioPick) -> Void = { _ in }
    /// El tiempo solo si los subtítulos los dibuja la app (con AVPlayer no se pueden mover); `restored`: lo puso solo, porque
    /// ya lo habías ajustado para esta versión.
    let delay: Double?
    var restored = false
    /// SU-A: la sincronía la puso sola la app («+2,5 s · ajustado solo»).
    var autoAdjusted = false
    /// SU-A: «Acomodar solo» (no pudo decidir sola): vuelve a oír. `listening`: cuánto lleva oído (0–1) mientras escucha.
    var listenAgain: (() -> Void)?
    var listening: Double?
    let nudge: (Double) -> Void
    let resetDelay: () -> Void
    /// nil: esta versión no trae frases de texto (PGS) o el motor no lo permite.
    var sync: (() -> Void)?
    let sizeName: String
    let smaller: (() -> Void)?
    let larger: (() -> Void)?
    /// La versión del video («Inglés · 1080p · 12.3 GB») y abrir su página (nil: no hay otras, p. ej. una descarga sin red).
    var videoVersion = ""
    var openVersion: (() -> Void)?
    let done: () -> Void
    /// El idioma de la app (para los textos armados con números).
    var language = "es"
    /// Qué lista va abajo (vive en el reproductor: acostado, la barra «Audio | Subtítulos | Versión» la cambia desde fuera).
    @Binding var side: Side
    /// Acostado: la barra de tres pestañas del reproductor, en el lugar de las dos de aquí.
    var tabs: AnyView?
    /// El «?» de la lección de idiomas (AF2-B), junto a «Listo».
    var help: AnyView?
    /// Lo que mide entero (título, lista y aire): en vertical el video se acomoda arriba de él.
    var onNeed: (CGFloat) -> Void = { _ in }

    /// Lo más alto que ha medido la lista con la tarjeta abierta: al pasar a la lista corta (el audio) la tarjeta no se encoge
    /// y el video no brinca (revisión de f4d32c4c7, punto 10).
    @State private var tallestList: CGFloat = 0
    /// Lo que mide la lista de ahora: «Cómo se ven» toma su propio alto (antes guardaba el de la lista y dejaba ~300 pt vacíos).
    @State private var listHeight: CGFloat = 0
    @State private var headerHeight: CGFloat = 0
    /// PF-B: «Cómo se ven» (tamaño, tiempo y una línea) en el lugar de la lista.
    @State private var looks = false
    /// Cerraste «Cómo se ven» tú: ya no se abre solo mientras la tarjeta siga abierta.
    @State private var looksClosedByYou = false
    /// VoiceOver: al abrir «Cómo se ven» el foco va a «‹»; al volver, a «Aa» (sin esto, el botón tocado desaparecía y el foco
    /// quedaba huérfano).
    @AccessibilityFocusState private var looksFocus: LooksFocus?
    enum LooksFocus { case open, back }
    /// El modo (compacta o completa) con que abrió: no cambia mientras está abierta (al medirse el video, con las rayas o al
    /// cambiar de versión ya no brinca).
    @State private var openedCompact: Bool?
    /// El alto de la tarjeta completa, que crece con tu letra como sus renglones.
    @ScaledMetric(relativeTo: .body) private var fullHeight = DS.PlayerPanel.dockCompactBelow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.subtitleDockSpace) private var space

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            header
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
            // Siempre en un ScrollView del alto de la lista (nunca más): si cabe no se mueve; si no (SE, horizontal, letra
            // grande), se desplaza por dentro y nada se corta en la orilla. Antes un `ViewThatFits` lo dibujaba tres veces.
            ScrollView {
                list.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0; tallestList = max(tallestList, $0) }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: listCap)
        }
        // Los renglones traen su propio aire a los lados (`DSListRow`): la tarjeta pone el resto, y las pestañas y el porqué el
        // mismo, para que todo arranque en la misma columna.
        .padding(.horizontal, DS.Space.s2)
        .padding(.vertical, DS.Space.s4)
        .playerSheetGlass(in: RoundedRectangle(cornerRadius: DS.PlayerPanel.radius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("subtitle-dock-card")
        // Frotar con dos dedos: en «Cómo se ven» vuelve a la lista; en la lista cierra la tarjeta (antes cerraba el reproductor).
        .accessibilityAction(.escape) { if looks { setLooks(false) } else { done() } }
        // «Cómo se ven» es más bajo: la tarjeta se ajusta y se queda arriba, pegada al video, y el video no se mueve (el lugar
        // que pidió la lista sigue siendo suyo, vacío y transparente, abajo).
        .frame(height: looks && need > 0 ? need : nil, alignment: .top)
        .onChange(of: need, initial: true) { _, value in onNeed(value) }
        .onAppear { if openedCompact == nil { openedCompact = fitsCompact } }
        // Mientras oye, «Cómo se ven» se abre solo (así se ve «Tiempo»); y cuando deja de oír sin poder decidir («Acomodar
        // solo»), una vez. Si lo cerraste, se queda cerrado; al volver a abrir la tarjeta no se reabre por un «Acomodar solo» viejo.
        .onChange(of: listening != nil, initial: true) { _, on in if on, !looksClosedByYou, languageChosen { looks = true } }
        .onChange(of: listenAgain != nil) { was, now in if !was, now, !looksClosedByYou, languageChosen { looks = true } }
        // Sin subtítulos elegidos («Apagados») no hay nada que ajustar: de vuelta a la lista.
        .onChange(of: languageChosen) { _, chosen in if !chosen { looks = false } }
    }

    /// Si la tarjeta completa no cabe bajo el video (con la banda 16:9, `PlayerLayout.compactSubtitleDock`).
    private var fitsCompact: Bool {
        guard let space else { return false }
        return PlayerLayout.app.compactSubtitleDock(in: space, margins: DS.PlayerPanel.dockMargins, fullHeight: fullHeight)
    }

    /// El alto de la lista: el más alto que ha medido (la tarjeta no se encoge al pasar al audio), salvo «Cómo se ven».
    private var listCap: CGFloat? {
        guard tallestList > 0 else { return nil }
        return looks && listHeight > 0 ? min(listHeight, tallestList) : tallestList
    }

    private var need: CGFloat {
        tallestList > 0 && headerHeight > 0 ? headerHeight + DS.Space.s2 + tallestList + DS.Space.s4 * 2 : 0
    }

    // MARK: arriba

    /// SI-D1 + SI-D3 (Fer, 14 dic 2026): cuando la tarjeta completa no cabe bajo el video (el Duo cerrado, el SE), la misma
    /// tarjeta, más bajita: sin el porqué al final ni la segunda línea de «Solo carteles». Acostado (pestañas de fuera), nunca.
    /// Con letra de accesibilidad también va compacta si no cabe.
    private var compact: Bool { (openedCompact ?? fitsCompact) && tabs == nil }

    /// La fila de arriba crece con la letra solo hasta `DS.chromeTypeMax`, como las barras: con letra de accesibilidad en el SE
    /// acostado ya no se comía la tarjeta (PF-B).
    private var header: some View {
        DockTopBar(tabs: AnyView(tabBar), help: looks ? nil : AnyView(HStack(spacing: 0) { looksButton; help }), done: done)
            .padding(.horizontal, DS.Space.s2)
            .dsChromeType()
    }

    /// Hay subtítulos elegidos (un idioma o «Solo carteles»), aunque su versión siga cargando: «Aa» no parpadea mientras llega.
    private var languageChosen: Bool { choices.contains { $0.selected && !$0.id.isEmpty } || signs?.selected == true }

    /// «Aa»: abre «Cómo se ven» (solo con subtítulos elegidos: con «Apagados» no hay qué ajustar). Su lugar queda guardado
    /// aunque no se vea, para que la fila de arriba no cambie de ancho ni de alto.
    private var looksButton: some View {
        Button { setLooks(true) } label: {
            Image(systemName: DS.Symbol.subtitleSize).font(DS.TextRecipe.section.font)
        }
        .buttonStyle(.plain).foregroundStyle(DS.textMuted)
        .frame(minWidth: DS.Size.touchTarget, minHeight: DS.Size.touchTarget)
        .contentShape(Rectangle())
        .opacity(languageChosen ? 1 : 0)
        .disabled(!languageChosen)
        .accessibilityHidden(!languageChosen)
        .accessibilityLabel(Text("Cómo se ven"))
        .accessibilityHint(Text("Tamaño, tiempo y una línea"))
        .accessibilityIdentifier("subtitle-dock-looks")
        .accessibilityFocused($looksFocus, equals: .open)
    }

    private func setLooks(_ open: Bool) {
        if !open { looksClosedByYou = true }
        withAnimation(DS.Motion.base(reduceMotion)) { looks = open }
        Task { @MainActor in looksFocus = open ? .back : .open }
    }

    @ViewBuilder private var tabBar: some View {
        if looks {
            // «Cómo se ven»: volver a la lista y el título, en el lugar de las pestañas.
            HStack(spacing: DS.Space.s1) {
                DSIconButton(symbol: "chevron.backward", label: "Volver a la lista", size: .regular) { setLooks(false) }
                    .accessibilityIdentifier("subtitle-dock-looks-back")
                    .accessibilityFocused($looksFocus, equals: .back)
                Text("Cómo se ven").recipe(.cardTitle).lineLimit(1).minimumScaleFactor(DS.Size.statScale)
            }
        } else if let tabs { tabs } else {
            DockTabs(tabs: [.init(id: .heard, label: "Audio", detail: heard.value, identifier: "subtitle-dock-heard"),
                            .init(id: .read, label: "Subtítulos", detail: read.value, why: read.detail, identifier: "subtitle-dock-read")],
                     selection: Binding(get: { side == .heard ? .heard : .read }, set: { side = $0 == .heard ? .heard : .read }))
        }
    }

    // MARK: la lista

    private var list: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            if looks { looksList } else {
                if side == .read { readList } else { heardList }
                // De pie, la versión del video es el último renglón (acostado ya es una pestaña de arriba: sin repetirla).
                if !videoVersion.isEmpty, tabs == nil {
                    VersionGroup(inset: DSListRow.textInset, boxed: false) {
                        DSListRow(lead: .symbol(DS.Symbol.videoVersion), title: Text("Versión"), detail: Text.flagged(videoVersion),
                                  mark: .opens, dimmed: openVersion == nil, identifier: "player-version", action: openVersion)
                    }
                }
            }
        }
    }

    /// PF-B: «Cómo se ven»: Tamaño, Tiempo (con «Acomodar solo» mientras oye o si no pudo decidir) y Una línea, en renglones.
    private var looksList: some View {
        VersionGroup(inset: DSListRow.textInset, boxed: false) {
            sizeRow
            if let delay { syncRow(delay) }
            if listenAgain != nil || listening != nil { autoSyncRow }
            if let sync {
                DSListRow(lead: .symbol(DS.Symbol.syncWithLine), title: Text("Una línea"), detail: Text("Pon a tiempo con una frase"),
                          mark: .opens, identifier: "subtitle-dock-sync", action: sync, hint: "Sincronizar con una línea")
            }
        }
        .transition(.opacity)
    }

    @ViewBuilder private var readList: some View {
        VersionGroup(inset: DSListRow.textInset, boxed: false) {
            ForEach(choices) { choice in
                languageRow(choice)
                // «Solo carteles» justo debajo de «Apagados»: son las dos formas de leer poco.
                if choice.id.isEmpty, let signs {
                    DSListRow(lead: .symbol(DS.Symbol.forcedSubtitles), title: Text("Solo carteles"), detail: compact ? nil : Text(verbatim: signs.detail),
                              mark: signs.selected ? .check : .none, identifier: "subtitle-dock-signs", action: signs.pick, selected: signs.selected)
                }
            }
            DSListRow(lead: .symbol(DS.Symbol.otherLanguage), title: Text("Otro idioma"), mark: .opens,
                        identifier: "subtitle-dock-other", action: otherLanguage)
            if let offlineNote {
                DSListRow(lead: .symbol(DS.Symbol.offline), title: Text("Sin conexión"), detail: Text(verbatim: offlineNote),
                            identifier: "subtitle-dock-offline")
            }
        }
        // Por qué no hay completos, en gris al final (antes, en la ficha de arriba). Compacta o acostada (donde el alto es de la
        // pantalla y cortaba los círculos del pie), no se ve; VoiceOver lo dice en la pestaña.
        if !compact, tabs == nil, let why = read.detail {
            Text(verbatim: why).recipe(.footnote, color: DS.textMuted).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, DS.Space.s2)
        }
    }

    /// Las pistas de este archivo y, aparte, los idiomas que solo trae otra versión (con el ícono de cambiar de versión).
    @ViewBuilder private var heardList: some View {
        let mine = audio.filter { !$0.other }, others = audio.filter(\.other)
        VersionGroup(inset: DSListRow.textInset, boxed: false) {
            // El video no dice qué pistas trae: un renglón con lo que suena, para que la pestaña no quede vacía (revisión de
            // 2ab239464, punto 5). Cuenta solo las de este archivo: con idiomas solo de otra versión, sigue saliendo marcado lo
            // que suena (revisión de 70e2a953b, punto 3).
            if mine.isEmpty {
                DSListRow(lead: .symbol(DS.Symbol.audioTrack), title: Text("Del video"), mark: .check, identifier: "subtitle-dock-audio-video",
                          action: nil, selected: true)
            }
            ForEach(mine) { a in
                let row = SubtitleLead.split(a.title, or: DS.Symbol.audioTrack)
                DSListRow(lead: row.lead, title: Text(verbatim: row.label), mark: a.selected ? .check : .none,
                          identifier: "subtitle-dock-audio-\(a.id)", action: { pickAudio(a) }, selected: a.selected)
            }
        }
        if !others.isEmpty {
            PanelGroupTitle(title: "En otra versión").padding(.horizontal, DS.Space.s2)
            VersionGroup(inset: DSListRow.textInset, boxed: false) {
                ForEach(others) { o in
                    let row = SubtitleLead.split(o.title, or: DS.Symbol.switchVersion)
                    DSListRow(lead: row.lead, title: Text(verbatim: row.label), detail: o.detail.map { Text(verbatim: $0) },
                              mark: .opens, identifier: "subtitle-dock-audio-other-\(o.id)", action: { pickAudio(o) },
                              hint: "Abre otra versión del video en el mismo punto")
                }
            }
        }
    }

    @ViewBuilder private func languageRow(_ choice: LanguagePick) -> some View {
        if choice.id.isEmpty {
            DSListRow(lead: .symbol(DS.Symbol.subtitlesOff), title: Text(verbatim: choice.name), mark: choice.selected ? .check : .none,
                        identifier: "subtitle-dock-off", action: { pick("") }, selected: choice.selected)
        } else if choice.selected {
            selectedRow(choice)
        } else {
            DSListRow(lead: .flag(choice.id), title: Text(verbatim: choice.name), detail: choice.detail.map { Text(verbatim: $0) },
                        mark: choice.searching ? .loading : .none, dimmed: choice.unavailable, identifier: "subtitle-dock-\(choice.id)",
                        action: { pick(choice.id) })
        }
    }

    /// El idioma puesto: ✓, su versión en gris y, si hay más de una, ‹ 1 de 2 › debajo. Tocar el nombre abre todas las
    /// versiones (no recarga nada); solo ‹ › cambian de versión.
    private func selectedRow(_ choice: LanguagePick) -> some View {
        let named = version.map { [$0.title, $0.reason].compactMap { $0 }.joined(separator: " · ") }
        let position = version.map { String(format: Strings.tr("%lld de %lld", language: language), $0.index + 1, $0.count) }
        let several = (version?.count ?? 0) > 1
        let steps: AnyView? = several ? AnyView(
            SubtitleSteps(back: "chevron.left", forward: "chevron.right", backLabel: "Subtítulo anterior", forwardLabel: "Subtítulo siguiente",
                          value: Text(verbatim: position ?? ""), backID: "subtitle-dock-previous", forwardID: "subtitle-dock-next", step: step)) : nil
        let spoken = [named.map(LanguageFlags.withoutFlags),
                      version.map { String(format: Strings.tr("versión %lld de %lld", language: language), $0.index + 1, $0.count) }]
            .compactMap { $0 }.joined(separator: ", ")
        return DSListRow(lead: .flag(choice.id), title: Text(verbatim: choice.name), detail: named.map { Text.flagged($0) } ?? Text("Cargando subtítulos"),
                           mark: loading || version == nil ? .loading : .check, opensList: version != nil, identifier: "subtitle-dock-versions",
                           action: version == nil ? nil : allVersions, below: steps,
                           selected: true, spoken: spoken, hint: "Ver todas las versiones", versionStep: several ? step : nil)
    }

    // MARK: cómo se ven

    /// «Sincronía»: el valor abajo («A tiempo», «+1,0 s», con la coma de `SubtitleSyncWords` en los tres casos: antes «recordado
    /// para esta versión» decía «+4.9 s» y «ajustado solo» «+4,9 s») y «−» «+» de 0.5 s (mantener presionado repite). Con ajuste, tocar el
    /// valor lo regresa a cero; si lo puso solo («recordado para esta versión») lo dice ahí, sin tarjeta aparte.
    private func syncRow(_ value: Double) -> some View {
        let amount = SubtitleSyncWords.amount(value, language)
        let detail: Text = value == 0 ? Text("A tiempo")
            : autoAdjusted ? Text(verbatim: "\(amount) · \(Strings.tr("ajustado solo", language: language))")
            : restored ? Text(verbatim: "\(amount) · \(Strings.tr("recordado para esta versión", language: language))")
            : Text("\(Text(verbatim: amount + " · "))\(Image(systemName: DS.Symbol.resetDelay)) \(Text("Volver a cero"))")
        let limit = PlayerModel.subtitleMaxDelay
        let nudgeStep = { (d: Int) in nudge(Double(d) * PlayerModel.subtitleStep) }
        return DSListRow(lead: .symbol(DS.Symbol.subtitleSync), title: Text("Sincronía"), detail: detail, identifier: "subtitle-dock-time-steps",
                           action: value == 0 ? nil : resetDelay,
                           trailing: AnyView(SubtitleSteps(back: "minus", forward: "plus", backLabel: "Subtítulos antes", forwardLabel: "Subtítulos después",
                                                           canBack: value > -limit, canForward: value < limit, repeats: true, step: nudgeStep)),
                           spoken: value == 0 ? Strings.tr("A tiempo", language: language) : amount,
                           hint: value == 0 ? nil : "Volver a cero", adjust: nudgeStep)
    }

    /// «Acomodar solo»: oye la película otra vez y pone los subtítulos a tiempo; mientras oye, «Escuchando… sigue viendo» y
    /// una raya de avance.
    private var autoSyncRow: some View {
        DSListRow(lead: .symbol(DS.Symbol.autoSync), title: Text("Acomodar solo"),
                  detail: listening == nil ? nil : Text("Escuchando… sigue viendo"), identifier: "subtitle-dock-autosync",
                  action: listening == nil ? listenAgain : nil,
                  below: listening.map { AnyView(DSProgress(fraction: $0)) })
    }

    private var sizeRow: some View {
        let change = { (d: Int) in _ = d < 0 ? smaller?() : larger?() }
        return DSListRow(lead: .symbol(DS.Symbol.subtitleSize), title: Text("Tamaño"), detail: Text(verbatim: sizeName), identifier: "subtitle-dock-size-steps",
                           trailing: AnyView(SubtitleSteps(back: "minus", forward: "plus", backLabel: "Más chico", forwardLabel: "Más grande",
                                                           canBack: smaller != nil, canForward: larger != nil, step: change)),
                           spoken: sizeName, adjust: change)
    }
}

extension EnvironmentValues {
    /// SI-D1 + SI-D3: la pantalla de «Audio y subtítulos» en vertical, bajo el video (nil: acostado o fija en el iPad). La
    /// tarjeta decide con ella si va compacta (`PlayerLayout.compactSubtitleDock`).
    @Entry var subtitleDockSpace: CGSize? = nil
}
