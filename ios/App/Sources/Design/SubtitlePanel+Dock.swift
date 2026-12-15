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
/// - Al pie, cuatro círculos de vidrio con su nombre: Tiempo y Tamaño (abren sus «−» «+»), Una línea y Versión.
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
    /// El botón abierto del pie: el tiempo o el tamaño, con sus «−» «+».
    enum Tool { case time, size }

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
    @State private var headerHeight: CGFloat = 0
    @State private var toolsHeight: CGFloat = 0
    @State private var toolPanelHeight: CGFloat = 0
    /// Lo que mide la tarjeta por dentro (sin su aire): con el pie fijo, lo que le queda a la lista.
    @State private var cardHeight: CGFloat = 0
    /// Acabas de abrir «Tiempo» o «Tamaño» y el pie aún está fijo: si abrirlo lo pasa a la lista, la lista baja hasta él (una vez).
    @State private var revealFooter = false
    @State private var tool: Tool?
    /// Cerraste «Tiempo» tú: ya no se abre solo mientras la tarjeta siga abierta.
    @State private var timeClosedByYou = false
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
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: DS.Space.s2) {
                        list.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tallestList = max(tallestList, $0) }
                        if footerScrolls { footer.id(Self.footerID) }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                // Solo al ABRIR «Tiempo» o «Tamaño» con el pie dentro de la lista (o si abrirlo lo pasa a ella), la lista baja hasta
                // el pie: lo que tocaste y sus «−» «+» quedan a la vista (revisión de 46de5e73c, punto 2). Una vez: si después el
                // pie sale y vuelve (tocar un idioma lo deja sin círculos mientras carga), la lista no se mueve (revisión de
                // 105580d57, punto 2).
                .onChange(of: tool) { _, open in
                    guard open != nil else { revealFooter = false; return }
                    if footerScrolls { reveal(proxy) } else { revealFooter = true }
                }
                .onChange(of: footerScrolls) { _, inList in
                    if inList, revealFooter { reveal(proxy) }
                    revealFooter = false
                }
                // Si abrirlo no movió el pie, el aviso no se queda guardado para un cambio de después.
                .task(id: revealFooter) { if revealFooter { _ = await Task.nap(for: DS.Motion.tabSettle); revealFooter = false } }
            }
            .frame(maxHeight: tallestList > 0 ? tallestList + (footerScrolls ? footerHeight : 0) : nil)
            // Los círculos del pie y los «−» «+» de Tiempo o Tamaño, fijos bajo la lista: cuando la lista no cabe (acostado, el
            // Duo cerrado) se desliza ella y lo que tocas queda entero a la vista; antes se iba con la lista y quedaba cortado
            // en la orilla. Si fijos dejarían a la lista menos de dos renglones (el SE acostado con «Tiempo» abierto, letra
            // grande con los círculos de dos en dos), van dentro de la lista y se desliza todo (revisión de 943617024, punto 2).
            if !footerScrolls { footer }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardHeight = $0 }
        // Sin círculos, el pie no mide nada (antes lo ponía en cero `onDisappear`, que podía llegar después de la medida nueva).
        .onChange(of: toolButtons.isEmpty, initial: true) { _, empty in if empty { toolsHeight = 0 } }
        // Los renglones traen su propio aire a los lados (`DSListRow`): la tarjeta pone el resto, y las pestañas, el porqué y
        // los círculos el mismo, para que todo arranque en la misma columna.
        .padding(.horizontal, DS.Space.s2)
        .padding(.vertical, DS.Space.s4)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: DS.PlayerPanel.radius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("subtitle-dock-card")
        .onChange(of: need, initial: true) { _, value in onNeed(value) }
        .onAppear { if openedCompact == nil { openedCompact = fitsCompact } }
        // Mientras oye, «Tiempo» se abre solo (así se ve); y cuando deja de oír sin poder decidir («Acomodar solo»), una vez.
        // Si lo cerraste, se queda cerrado; al volver a abrir la tarjeta no se reabre solo por un «Acomodar solo» viejo.
        .onChange(of: listening != nil, initial: true) { _, on in if on, !timeClosedByYou { tool = .time } }
        .onChange(of: listenAgain != nil) { was, now in if !was, now, !timeClosedByYou { tool = .time } }
    }

    /// Si la tarjeta completa no cabe bajo el video (con la banda 16:9, `PlayerLayout.compactSubtitleDock`).
    private var fitsCompact: Bool {
        guard let space else { return false }
        return PlayerLayout.app.compactSubtitleDock(in: space, margins: DS.PlayerPanel.dockMargins, fullHeight: fullHeight)
    }

    private static let footerID = "subtitle-dock-footer"

    /// Baja la lista hasta el pie (con lo que acabas de abrir).
    private func reveal(_ proxy: ScrollViewProxy) {
        withAnimation(DS.Motion.base(reduceMotion)) { proxy.scrollTo(Self.footerID, anchor: .bottom) }
    }

    /// Los «−» «+» abiertos y los círculos: fijos bajo la lista o, si no cabe, dentro de ella.
    @ViewBuilder private var footer: some View {
        if let tool, version != nil {
            toolPanel(tool).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { toolPanelHeight = $0 }
        }
        tools
    }

    /// Lo que mide el pie (con el aire entre piezas).
    private var footerHeight: CGFloat {
        (toolsHeight > 0 ? DS.Space.s2 + toolsHeight : 0) + (tool != nil && version != nil && toolPanelHeight > 0 ? DS.Space.s2 + toolPanelHeight : 0)
    }

    /// El pie va dentro de la lista cuando fijo le dejaría menos de dos renglones tocables (`DS.Size.touchTarget`).
    private var footerScrolls: Bool {
        guard cardHeight > 0, headerHeight > 0 else { return false }
        return cardHeight - headerHeight - DS.Space.s2 - footerHeight < DS.Size.touchTarget * 2 && cardHeight < need - DS.Space.s4 * 2 - 0.5
    }

    private var need: CGFloat {
        tallestList > 0 && headerHeight > 0
            ? headerHeight + DS.Space.s2 + tallestList + footerHeight + DS.Space.s4 * 2 : 0
    }

    // MARK: arriba

    /// SI-D1 + SI-D3 (Fer, 14 dic 2026): cuando la tarjeta completa no cabe bajo el video (el Duo cerrado, el SE), la misma
    /// tarjeta, más bajita: sin el porqué al final ni la segunda línea de «Solo carteles». Acostado (pestañas de fuera), nunca.
    /// Con letra de accesibilidad también va compacta si no cabe.
    private var compact: Bool { (openedCompact ?? fitsCompact) && tabs == nil }

    private var header: some View {
        DockTopBar(tabs: AnyView(tabBar), help: help, done: done).padding(.horizontal, DS.Space.s2)
    }

    @ViewBuilder private var tabBar: some View {
        if let tabs { tabs } else {
            DockTabs(tabs: [.init(id: .heard, label: "Audio", detail: heard.value, identifier: "subtitle-dock-heard"),
                            .init(id: .read, label: "Subtítulos", detail: read.value, why: read.detail, identifier: "subtitle-dock-read")],
                     selection: Binding(get: { side == .heard ? .heard : .read }, set: { side = $0 == .heard ? .heard : .read }))
        }
    }

    // MARK: la lista

    private var list: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            if side == .read { readList } else { heardList }
        }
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

    // MARK: el pie

    /// Tiempo y Tamaño (solo con subtítulos puestos), Una línea (si la versión trae frases) y Versión (si hay otras): cuatro
    /// círculos con su nombre, del mismo ancho; con letra grande, dos y dos.
    @ViewBuilder private var tools: some View {
        let buttons = toolButtons
        if !buttons.isEmpty {
            // Con letra de accesibilidad, dos y dos (se sabe por el tamaño de letra: sin probar versiones con `ViewThatFits`).
            let perRow = typeSize.isAccessibilitySize ? 2 : buttons.count
            Grid(horizontalSpacing: DS.Space.s2, verticalSpacing: DS.Space.s2) {
                ForEach(Array(stride(from: 0, to: buttons.count, by: perRow)), id: \.self) { i in
                    GridRow {
                        ForEach(buttons[i..<min(i + perRow, buttons.count)]) { $0 }
                        if perRow == 2, i + 1 >= buttons.count { Color.clear }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DS.Space.s2)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { toolsHeight = $0 }
        }
    }

    private var toolButtons: [ToolButton] {
        var all: [ToolButton] = []
        if let delay, version != nil {
            all.append(ToolButton(id: "subtitle-dock-time", title: delay == 0 ? Strings.tr("Tiempo", language: language) : SubtitleSyncWords.amount(delay, language),
                                  symbol: DS.Symbol.subtitleSync, active: tool == .time,
                                  value: delay == 0 ? Strings.tr("A tiempo", language: language) : SubtitleSyncWords.amount(delay, language),
                                  spoken: Strings.tr("Tiempo", language: language)) { toggle(.time) })
        }
        if version != nil {
            all.append(ToolButton(id: "subtitle-dock-size", title: Strings.tr("Tamaño", language: language), symbol: DS.Symbol.subtitleSize,
                                  active: tool == .size, value: sizeName) { toggle(.size) })
        }
        if let sync, version != nil {
            all.append(ToolButton(id: "subtitle-dock-sync", title: Strings.tr("Una línea", language: language), symbol: DS.Symbol.syncWithLine,
                                  spoken: Strings.tr("Sincronizar con una línea", language: language), action: sync))
        }
        // Acostado, «Versión» ya es una pestaña de la barra de arriba: sin círculo repetido (revisión de 2ab239464, punto 2).
        if !videoVersion.isEmpty, tabs == nil {
            all.append(ToolButton(id: "player-version", title: Strings.tr("Versión", language: language), symbol: DS.Symbol.videoVersion,
                                  value: LanguageFlags.withoutFlags(videoVersion), action: openVersion))
        }
        return all
    }

    private func toggle(_ next: Tool) {
        if tool == .time, next == .time { timeClosedByYou = true }
        withAnimation(DS.Motion.base(reduceMotion)) { tool = tool == next ? nil : next }
    }

    /// Lo que abre «Tiempo» (sincronía y «Acomodar solo») o «Tamaño», encima de los botones.
    private func toolPanel(_ open: Tool) -> some View {
        VersionGroup(inset: DSListRow.textInset, boxed: false) {
            switch open {
            case .time:
                if let delay { syncRow(delay) }
                if listenAgain != nil || listening != nil { autoSyncRow }
            case .size: sizeRow
            }
        }
        .transition(.opacity)
    }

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
