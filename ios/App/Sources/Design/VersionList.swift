import SwiftUI
import OrbitalCore
import OrbitalModels
import OrbitalAddons

/// V1 · «Versión» como lista (Fernando, 9 nov: V1 + V3): renglones con íconos, sin cápsulas. Tu idioma va primero con su
/// bandera de encabezado; los demás, bajo «Otros idiomas» con la bandera en cada renglón. Tocar el renglón reproduce (o la
/// pide, si hay que pedirla); mantenerlo presionado da los detalles y las demás acciones.

/// El encabezado de un grupo de renglones: «🇲🇽 Latino» (tu idioma) u «Otros idiomas».
struct VersionGroupHeader: View {
    let title: Text
    var body: some View {
        title.recipe(.cardTitle, color: DS.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, DS.Space.s2)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Un grupo de renglones en una sola tarjeta, con una raya fina entre uno y otro (como Música o TV de Apple).
/// `inset`: dónde empieza la raya (bajo el texto, no bajo el ícono); los renglones de «Audio y subtítulos» llevan su columna
/// de ícono o bandera más ancha (`DSListRow.separatorInset`). `boxed` en falso: sin tarjeta propia, los renglones sobre la
/// superficie de quien los tiene (OL-A, «Audio y subtítulos»: una sola superficie, sin cajas por dentro).
struct VersionGroup<Content: View>: View {
    var inset: CGFloat = DS.Space.s2 + DS.Version.mark
    var boxed = true
    @ViewBuilder let content: Content
    var body: some View {
        if boxed { stack.dsCard(translucent: true) } else { stack }
    }

    private var stack: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { Rectangle().fill(DS.hairline).frame(height: DS.Stroke.hairline).padding(.leading, inset) }
                    row
                }
            }
        }
    }
}

/// El mismo acceso secundario en la ficha y en el reproductor.
struct VersionListLink: View {
    @Binding var showsAll: Bool
    let count: Int

    var body: some View {
        Button { withAnimation(DS.Motion.fade) { showsAll.toggle() } } label: {
            Label { showsAll ? Text("Ver por idioma") : Text("Ver todas las versiones · \(count)") }
                icon: { Image(systemName: showsAll ? "flag" : "list.bullet") }
                .recipe(.secondary, color: DS.textMuted)
                .frame(maxWidth: .infinity, minHeight: DS.Size.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(DSPressStyle(media: true))
        .accessibilityIdentifier("sources-all")
    }
}

/// La misma jerarquía en cada idioma. Cada pantalla aporta su acción y menú.
struct VersionLanguageList<Row: View>: View {
    let rows: [LanguageRow]
    let more: [LanguageRow]
    let uiLanguage: String
    let activeCode: String?
    @ViewBuilder let row: (LanguageRow, VersionOption) -> Row
    @State private var expanded = false

    private func group(_ items: [LanguageRow]) -> some View {
        VersionGroup(inset: DSListRow.textInset, boxed: false) {
            ForEach(items) { item in ForEach(item.options) { row(item, $0) } }
        }
    }

    var body: some View {
        // El audio elegido sigue a la vista aunque proceda de «Más idiomas».
        let pinned = more.filter { $0.code == activeCode }
        let rest = more.filter { $0.code != activeCode }
        group(rows + pinned)
        if !rest.isEmpty {
            DisclosureGroup(isExpanded: $expanded) {
                group(rest)
            } label: {
                let names = rest.map { LanguageFlags.flagged(VersionText.inline(VersionText.name($0.code, uiLanguage), uiLanguage), $0.code) }
                Text("\(Text("Más idiomas · "))\(Text.withFlagImages(names.joined(separator: ", ")))")
                    .font(DS.TextRecipe.secondary.font).foregroundStyle(DS.text)
                    .frame(minHeight: DS.Size.touchTarget, alignment: .leading)
            }
            .padding(.horizontal, DS.Space.s2)
            .tint(DS.textMuted)
        }
    }
}

/// Un ícono de estado de una versión: qué es, de qué color y cómo se dice (VoiceOver y la ⓘ).
struct VersionMark: Equatable {
    let symbol: String
    let color: Color
    let words: String
    /// Se explica al tocarlo (un globito con `words`): «¿Otro título?», que antes era un aviso amarillo de texto (R4).
    var tip = false

    /// ⚡ al instante, ☁︎ hay que pedirla (o cómo va, si ya la pediste), el triángulo si Real-Debrid no la dejó bajar y ⓘ si
    /// el idioma es «tal vez» (el triángulo es solo de «no lo dejó bajar», PT10; amarillo solo para eso, I6).
    static func marks(_ option: VersionOption, cloud: DebridRequestStatus?, service: DebridService = .realDebrid, _ tr: (String) -> String) -> [VersionMark] {
        var marks: [VersionMark] = []
        // I6 · la duda va en gris (ⓘ): el amarillo queda para el riesgo de verdad (Real-Debrid no la dejó bajar).
        if option.evidence == .maybe { marks.append(VersionMark(symbol: "info.circle", color: DS.textMuted, words: tr("Tal vez"))) }
        // R4 · «¿Otro título?» (u otro episodio): su ícono, que se explica al tocarlo y en VoiceOver; nunca una cápsula de texto.
        if option.otherEpisode {
            marks.append(VersionMark(symbol: DS.Symbol.otherTitle, color: DS.textMuted, words: tr("¿Otro episodio? El nombre dice otra temporada."), tip: true))
        } else if option.otherTitle {
            marks.append(VersionMark(symbol: DS.Symbol.otherTitle, color: DS.textMuted, words: tr("¿Otro título? El nombre dice otro año: puede ser otra película."), tip: true))
        }
        if option.refused {
            marks.append(VersionMark(symbol: DebridRequestWords.Icon.refused, color: DS.warning, words: service.spoken(tr("Real-Debrid no lo dejó bajar"))))   // edición: un rechazo solo existe con pedidos a la nube (instantStreams)
        } else if option.speed == .cloudMustDownload, let cloud {
            marks.append(VersionMark(symbol: cloud.symbol, color: cloud.warn ? DS.warning : DS.textMuted, words: cloud.title))
        } else if option.speed == .cloudMustDownload {
            marks.append(VersionMark(symbol: DS.Symbol.cloud, color: DS.textMuted, words: tr("Hay que pedirla")))
        } else if option.speed == .inCloud {
            marks.append(VersionMark(symbol: DS.Symbol.instant, color: DS.success, words: tr(option.requested ? "Al instante · la pediste" : "Al instante")))
        }
        return marks
    }
}

/// La bandera, el idioma y la calidad encabezan la fila. La segunda línea indica el tamaño y la disponibilidad.
/// Un toque hace lo de siempre (`action`); mantenerlo presionado, `menu` con `VersionPreview`.
struct VersionListRow<Menu: View>: View {
    let option: VersionOption
    let code: String
    let uiLanguage: String
    /// Solo una combinación de fuente e idioma lleva la palomita.
    var selected = false
    var inPlayback = false
    /// Ya pedida: cómo va en la nube.
    var cloud: DebridRequestStatus?
    /// Tu nube («TorBox no lo dejó bajar»).
    var service: DebridService = .realDebrid
    let action: () -> Void
    @ViewBuilder let menu: Menu
    @Environment(\.locale) private var locale

    private func tr(_ key: String) -> String { Strings.tr(key, language: uiLanguage) }

    /// El audio que sonará al tocar va primero. Los demás quedan en un segundo plano.
    private func audioHeading(_ name: String) -> Text {
        let title = Text(verbatim: name)
        guard let other = option.alsoHas.first else { return title }
        let count = option.alsoHas.count > 1 ? " +\(option.alsoHas.count - 1)" : ""
        let extra = VersionText.name(other, uiLanguage) + count
        let secondary = Text("  ·  \(Text.flag(other))\(Text(verbatim: extra))")
            .font(DS.TextRecipe.secondary.font).foregroundStyle(DS.textMuted)
        return Text("\(title)\(secondary)")
    }

    var body: some View { bodyContent.pointerHover(.highlight) }
    @ViewBuilder private var bodyContent: some View {
        let marks = VersionMark.marks(option, cloud: cloud, service: service, tr)
        let language = option.showsLanguage ? VersionText.name(code, uiLanguage) : tr("No dice idioma")
        let heading = audioHeading(language)
        let spokenLanguages = ([language] + option.alsoHas.map { VersionText.name($0, uiLanguage) }).joined(separator: ", ")
        let size = VersionText.size(option, locale: locale)
        let warning = marks.first(where: \.tip).map { AnyView(VersionMarkTip(mark: $0)) }
        let state = marks.filter { !$0.tip && ($0.symbol != DS.Symbol.instant || option.requested) }.map(\.words)
        let inference: String? = switch option.evidence {
        case .checked: tr("Comprobado")
        case .name: option.unnamedSecondAudio ? tr("Segundo audio sin identificar") : tr("Según el nombre")
        case .original: tr("Sin confirmar")
        case .sibling: tr("Lo trajo otro episodio")
        case .site: tr("Según la fuente")
        default: nil
        }
        let recommendation = option.recommended && selected && !inPlayback && !option.refused && !option.otherTitle
            && option.showsLanguage && option.speed != .cloudMustDownload ? tr("Recomendada") : nil
        let facts = [recommendation, inference].compactMap { $0 }
        let detail = (state + facts).joined(separator: " · ")
        DSListRow(lead: .flag(option.showsLanguage ? code : "und"), title: heading.accessibilityLabel(Text(verbatim: spokenLanguages)),
                  detail: detail.isEmpty ? nil : Text(verbatim: detail), quality: option.reportedQuality, fileSize: size, alignFlagToTitle: true,
                  mark: selected ? .check : .none,
                  identifier: "version-\(code)-\(option.quality)", action: action, trailing: warning, selected: selected,
                  hint: option.speed == .cloudMustDownload && !option.refused ? "Toca para pedirla. Mantén presionado para más." : "Mantén presionado para más.")
            .contextMenu { menu } preview: { VersionPreview(option: option, code: code, uiLanguage: uiLanguage, marks: marks) }
    }
}

/// Lo que se ve al mantener presionado un renglón (lo que decía la tarjeta): el idioma y la calidad, sus datos, cómo sabemos
/// el idioma, qué más trae, de qué complemento viene y, si toca, «¿Otro título?».
struct VersionPreview: View {
    let option: VersionOption
    let code: String
    let uiLanguage: String
    let marks: [VersionMark]
    @Environment(\.locale) private var locale

    var body: some View {
        let language = option.showsLanguage ? VersionText.name(code, uiLanguage) : Strings.tr("No dice idioma", language: uiLanguage)
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                let heading = [language, option.reportedQuality].compactMap { $0 }.joined(separator: " · ")
                Text("\(Text.flag(option.showsLanguage ? code : nil))\(Text(verbatim: heading))").recipe(.cardTitle, color: DS.text)
                let facts = [VersionText.size(option, locale: locale), option.badges.isEmpty ? nil : option.badges.joined(separator: " · ")]
                    .compactMap { $0 } + marks.filter { !$0.tip }.map(\.words)
                Text(verbatim: facts.joined(separator: " · ")).recipe(.footnote)
                HStack(spacing: DS.Space.s1) { AddonMark(kind: option.from); AddonMark.name(option.from).recipe(.caption) }
            }
            // Su ícono con la explicación (R4: antes, un aviso amarillo de texto).
            ForEach(marks.filter(\.tip), id: \.symbol) { mark in
                Label { Text(verbatim: mark.words) } icon: { Image(systemName: mark.symbol) }.recipe(.footnote)
            }
            VersionEvidence(evidence: option.evidence, language: language, release: option.release, site: option.site)
            if !option.alsoHas.isEmpty {
                Text("\(Text("También trae: "))\(Text.withFlagImages(option.alsoHas.map { LanguageFlags.flagged(Streams.versionLanguageName($0, in: uiLanguage), $0) }.joined(separator: ", ")))")
                    .recipe(.footnote)
            }
        }
        .padding(DS.Space.s4)
        .frame(width: DS.Version.preview, alignment: .leading)
    }
}

/// La primera vez que abres «Versión»: qué quiere decir el destello (la recomendada) y el rayo (lista al instante). Después
/// de verla una vez ya no sale (revisión 2 del 11 nov: los dos íconos no se explicaban en ningún lado).
struct VersionLegend: View {
    static let seenKey = "version-legend-seen"
    @AppStorage(VersionLegend.seenKey) private var seen = false
    /// Al abrir la hoja: si ya se había visto antes. Así no desaparece mientras la lees.
    @State private var shownBefore: Bool?

    var body: some View {
        Group {
            if shownBefore == false {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: DS.Space.s2) { items }
                    VStack(alignment: .leading, spacing: DS.Space.s1) { items }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
        .onAppear { if shownBefore == nil { shownBefore = seen; seen = true } }
    }

    @ViewBuilder private var items: some View {
        Label { Text("Recomendada").recipe(.caption) } icon: { Image(systemName: DS.Symbol.recommended).foregroundStyle(DS.brandMoon) }
            .font(DS.TextRecipe.caption.font)
        Label { Text("Lista al instante").recipe(.caption) } icon: { Image(systemName: DS.Symbol.instant).foregroundStyle(DS.success) }
            .font(DS.TextRecipe.caption.font)
    }
}

/// El ícono de un aviso que se explica al tocarlo (`VersionMark.tip`): un globito con sus palabras, que VoiceOver lee igual.
/// El toque es del ícono, no del renglón (tocar el resto del renglón la sigue abriendo).
struct VersionMarkTip: View {
    let mark: VersionMark
    @State private var shown = false

    var body: some View {
        Image(systemName: mark.symbol).font(DS.TextRecipe.footnote.font).foregroundStyle(mark.color)
            .padding(.horizontal, DS.Space.s1)
            .frame(minHeight: DS.Size.touchTarget)
            .contentShape(Rectangle())
            .onTapGesture { shown = true }
            .popover(isPresented: $shown) {
                Text(verbatim: mark.words).recipe(.footnote, color: DS.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: DS.Version.preview)
                    .padding(DS.Space.s2)
                    .presentationCompactAdaptation(.popover)
            }
            .accessibilityLabel(Text(verbatim: mark.words))
    }
}
