import SwiftUI
import OrbitalCore
import OrbitalModels

/// Sincronizar los subtítulos con una línea del video y la vista previa del subtítulo.

/// Cómo se dice un ajuste de sincronía: «+2,5 s» en español (coma decimal, como la TV) y «+2.5 s» en inglés.
enum SubtitleSyncWords {
    static func amount(_ seconds: Double, _ language: String) -> String {
        let text = String(format: "%+.1f s", seconds)
        return language.hasPrefix("en") ? text : text.replacingOccurrences(of: ".", with: ",")
    }

    /// Solo el número, sin signo ni «s» («Listo: subtítulos 2,5 s antes»).
    static func number(_ seconds: Double, _ language: String) -> String {
        let text = String(format: "%.1f", seconds)
        return language.hasPrefix("en") ? text : text.replacingOccurrences(of: ".", with: ",")
    }
}

/// «Sincronizar con una línea»: tres frases que vienen; tocas la que escuchas en el momento en que la oyes y el tiempo se
/// ajusta solo (se recuerda para esa versión). Luego, «¿Ya van bien?»: Sí, u Otra vez con las siguientes.
struct SubtitleSyncView: View {
    let lines: [SubtitleLine]
    /// La frase que tocaste y el ajuste que quedó.
    var picked: Double?
    var result: Double?
    let pick: (SubtitleLine) -> Void
    let confirm: () -> Void
    let again: () -> Void
    let back: () -> Void
    var compact = false
    var language = "es"

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? DS.Space.s2 : DS.Space.s2) {
            HStack(spacing: DS.Space.s2) {
                Button(action: back) {
                    Image(systemName: "chevron.left").font(DS.TextRecipe.labelLarge.font).foregroundStyle(DS.text)
                        .frame(width: DS.Size.touchTarget, height: DS.Size.touchTarget)
                        .background(DS.fill, in: Circle())
                }
                .buttonStyle(.plain).accessibilityLabel(Text("Volver"))
                Text("Sincronizar con una línea").recipe(.cardTitle).lineLimit(1).minimumScaleFactor(DS.Size.statScale)
            }
            if lines.isEmpty {
                Text("Esta versión no trae frases de texto para sincronizar. Usa Antes y Después.").recipe(.footnote)
            } else if let result {
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    Text(resultTitle(result)).recipe(.labelLarge, color: DS.onSolidPrimary)
                    Text("¿Ya van bien? Se recuerda para esta versión.").recipe(.caption, color: DS.onSolidPrimary)
                    HStack(spacing: DS.Space.s2) {
                        answer(Text("Sí"), primary: true, action: confirm).accessibilityIdentifier("subtitle-sync-yes")
                        answer(Text("Otra vez"), primary: false, action: again).accessibilityIdentifier("subtitle-sync-again")
                    }
                }
                .padding(DS.Space.s2)
                .background(DS.solidPrimary, in: RoundedRectangle(cornerRadius: DS.PlayerPanel.rowRadius, style: .continuous))
            } else {
                Text("Toca la frase en el momento en que la escuches.").recipe(.footnote)
                ForEach(lines) { line in
                    Button { pick(line) } label: {
                        Text(verbatim: line.text).recipe(.secondary, color: DS.text).lineLimit(compact ? 1 : 2).multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, minHeight: DS.Size.touchTarget, alignment: .leading)
                            .padding(.horizontal, DS.Space.s2)
                            .background(picked == line.start ? DS.fillStrong : DS.fill, in: RoundedRectangle(cornerRadius: DS.PlayerPanel.rowRadius, style: .continuous))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("subtitle-sync-line")
                }
            }
        }
        .padding(compact ? DS.Space.s2 : DS.Space.s4)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: DS.PlayerPanel.radius, style: .continuous))
    }

    private func resultTitle(_ value: Double) -> String {
        if abs(value) < 0.05 { return Strings.tr("Listo: ya iban a tiempo", language: language) }
        let key = value > 0 ? "Listo: subtítulos %@ s después" : "Listo: subtítulos %@ s antes"
        return String(format: Strings.tr(key, language: language), SubtitleSyncWords.number(abs(value), language))
    }

    private func answer(_ title: Text, primary: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { title.font(DS.TextRecipe.label.font).lineLimit(1).frame(maxWidth: .infinity) }
            .dsOnSolidButton(primary: primary)
    }
}

/// Ajustes › Subtítulos: una escena de muestra con una línea dibujada con tu estilo (fondo, tamaño, posición).
struct SubtitlePreview: View {
    let look: SubtitleLook

    var body: some View {
        GeometryReader { geo in
            let size = max(DS.Subtitle.minFont, geo.size.width / DS.Poster.stillAspect * look.heightFraction)
            Text("— Así se van a ver.")
                .font(.system(size: size, weight: .semibold))   // ds-exception: la letra se mide con el video, como en el reproductor
                .foregroundStyle(look.text)
                .subtitleLook(look, size: size)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, geo.size.height * (look.raised ? DS.Subtitle.raisedMargin : DS.Subtitle.edgeMargin) * 2)
        }
        .aspectRatio(DS.Poster.stillAspect, contentMode: .fit)
        .background(LinearGradient(colors: [DS.backdropDeep, DS.warning.opacity(DesignTokens.Opacity.disabled), DS.backdropDeep],   // ds-exception: la barra de sincronía (ámbar), no un velo
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: DS.PlayerPanel.rowRadius, style: .continuous))
        .accessibilityHidden(true)
    }
}
