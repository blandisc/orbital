import SwiftUI
import OrbitalCore
import OrbitalModels

/// «Audio y subtítulos»: un panel chico sobre el video (no una hoja que lo tapa), para arreglarlos sin dejar de ver la escena.
/// SI-A «Oyes y lees» (Fer, 14 dic 2026: «Implementa la nueva tarjeta de acuerdo a tus recomendaciones»; antes: «se siente como
/// que no parte del app… más fácil, sencillo, vistoso, pero sin perder ninguna funcionalidad»). Arriba el título (o las
/// pestañas, en horizontal) y «Listo», fijos; debajo, lo que se desplaza por dentro si no cabe:
/// - Dos tarjetas grandes: «Oyes» (el audio que suena) y «Lees» (los subtítulos, «Solo carteles» con su nombre). Juntas dicen
///   por qué no hay subtítulos completos. Tocar una cambia la lista de abajo.
/// - Lees: Apagados, Solo carteles, un renglón por idioma (el elegido con ✓, su versión en gris y ‹ 1 de 2 ›), «Otro idioma».
/// - Oyes: las pistas de este archivo con ✓ y, aparte, los idiomas que solo trae otra versión (antes, otra hoja encima).
/// - Al pie, cuatro botones con ícono: Tiempo y Tamaño (abren sus «−» «+»), Una línea y Versión.
/// Sigue S1: renglones con palomita, sin cápsulas ni acordeones.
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
    /// Lo que dice una de las dos tarjetas de arriba: «🇲🇽 Latino» y «2 pistas»; «Solo carteles» y «Tu audio ya va en español».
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
    /// Las dos tarjetas de arriba.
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
    /// En horizontal: las pestañas «Audio y subtítulos · Versión» en el lugar del título.
    var tabs: AnyView?
    /// El «?» de la lección de idiomas (AF2-B), junto a «Listo».
    var help: AnyView?
    /// Lo que mide entero (título, lista y aire): en vertical el video se acomoda arriba de él.
    var onNeed: (CGFloat) -> Void = { _ in }

    /// Lo más alto que ha medido la lista con la tarjeta abierta: al pasar a la lista corta (el audio) la tarjeta no se encoge
    /// y el video no brinca (revisión de f4d32c4c7, punto 10).
    @State private var tallestList: CGFloat = 0
    @State private var headerHeight: CGFloat = 0
    @State private var side = Side.read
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
            ScrollView {
                list.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tallestList = max(tallestList, $0) }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: tallestList > 0 ? tallestList : nil)
        }
        .padding(DS.Space.s4)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: DS.PlayerPanel.radius, style: .continuous))
        .accessibilityElement(children: .contain)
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

    private var need: CGFloat {
        tallestList > 0 && headerHeight > 0 ? headerHeight + DS.Space.s2 + tallestList + DS.Space.s4 * 2 : 0
    }

    // MARK: arriba

    /// SI-D1 + SI-D3 (Fer, 14 dic 2026): cuando la tarjeta no cabe (el Duo cerrado, `\.compactSubtitleDock`), sin el título
    /// «Audio y subtítulos»: las dos tarjetas, más bajitas, van arriba con «?» y «Listo» a su derecha. Con letra de
    /// En horizontal (pestañas), como siempre. Con letra de accesibilidad también va compacta si no cabe: las tarjetas ya se
    /// apilan y la completa no dejaba ver ningún idioma.
    private var compact: Bool { (openedCompact ?? fitsCompact) && tabs == nil }

    @ViewBuilder private var header: some View {
        if compact {
            HStack(alignment: .center, spacing: DS.Space.s2) {
                summaries
                if let help { help }
                doneButton
            }
        } else {
            HStack(spacing: DS.Space.s2) {
                if let tabs { tabs } else { Text("Audio y subtítulos").recipe(.cardTitle).accessibilityAddTraits(.isHeader) }
                Spacer(minLength: DS.Space.s2)
                if let help { help }
                doneButton
            }
            .frame(minHeight: DS.Size.touchTarget)
        }
    }

    private var doneButton: some View {
        Button(action: done) { Text("Listo").font(DS.TextRecipe.label.font) }
            .dsPrimaryButton(size: .small)
            .accessibilityIdentifier("subtitle-dock-done")
    }

    // MARK: la lista

    private var list: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            if !compact { summaries }
            if side == .read { readList } else { heardList }
            if let tool, version != nil { toolPanel(tool) }
            tools
        }
    }

    /// «Oyes» y «Lees», lado a lado; con letra muy grande, una sobre otra.
    private var summaries: some View {
        let pair = Group {
            SummaryTile(symbol: DS.Symbol.audioTrack, label: "Oyes", value: heard.value, detail: heard.detail, selected: side == .heard, compact: compact,
                        identifier: "subtitle-dock-heard") { choose(.heard) }
            SummaryTile(symbol: DS.Symbol.subtitleVersion, label: "Lees", value: read.value, detail: read.detail, selected: side == .read, compact: compact,
                        identifier: "subtitle-dock-read") { choose(.read) }
        }
        return Group {
            if typeSize.isAccessibilitySize { VStack(spacing: DS.Space.s2) { pair } }
            else { HStack(alignment: .top, spacing: DS.Space.s2) { pair }.fixedSize(horizontal: false, vertical: true) }
        }
    }

    private func choose(_ next: Side) {
        withAnimation(DS.Motion.base(reduceMotion)) { side = next }
    }

    private var readList: some View {
        VersionGroup(inset: DSListRow.textInset) {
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
    }

    /// Las pistas de este archivo y, aparte, los idiomas que solo trae otra versión (con el ícono de cambiar de versión).
    @ViewBuilder private var heardList: some View {
        let mine = audio.filter { !$0.other }, others = audio.filter(\.other)
        VersionGroup(inset: DSListRow.textInset) {
            ForEach(mine) { a in
                DSListRow(lead: .symbol(DS.Symbol.audioTrack), title: Text.flagged(a.title), mark: a.selected ? .check : .none,
                          identifier: "subtitle-dock-audio-\(a.id)", action: { pickAudio(a) }, selected: a.selected)
            }
        }
        if !others.isEmpty {
            PanelGroupTitle(title: "En otra versión")
            VersionGroup(inset: DSListRow.textInset) {
                ForEach(others) { o in
                    DSListRow(lead: .symbol(DS.Symbol.switchVersion), title: Text.flagged(o.title), detail: o.detail.map { Text(verbatim: $0) },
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
    /// botones con ícono, del mismo tamaño; con letra grande, dos y dos.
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
        if !videoVersion.isEmpty {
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
        VersionGroup(inset: DSListRow.textInset) {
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
