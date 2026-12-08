// AetherEngine: el motor principal (FFmpeg + VideoToolbox: MKV, HDR10, Dolby Vision, Atmos, PGS/ASS, PiP).
// https://github.com/superuser404notfound/AetherEngine (LGPL-3.0 con excepción de App Store). Fijar la versión exacta.
//
// Revisado contra el código fuente de la versión 7.35.1 (nombres de miembros y tipos), pero NO compilado ni probado en un iPhone.
// Si el nombre de algún miembro cambió, el compilador lo marcará aquí y solo aquí. Se activa con la bandera de compilación
// AETHER_ENGINE (en project.yml); sin ella la app usa AVPlayer y compila igual.
#if AETHER_ENGINE
import AetherEngine
import AVKit
import Combine
import SwiftUI
import OrbitalCore
import OrbitalModels

/// Los subtítulos de AetherEngine dibujados sobre el video: las líneas que tocan según el reloj del cuadro que se ve
/// (`clock.sourceTime`), en texto (con color, negrita y cursiva del archivo) o como imagen (PGS de Blu-ray), colocados
/// sobre el rectángulo real del video (no sobre las franjas negras). Suben con los controles, y más si está la píldora «2×».
struct AetherSubtitleOverlay: View {
    @ObservedObject var engine: AetherEngine
    @ObservedObject var clock: PlaybackClock
    let lifted: Bool
    /// La píldora «2×» está a la vista: la línea sube por encima de ella.
    var speedPill = false
    /// Lo que no se tapa (la barra de arriba con el nombre, lo de abajo), en pantalla: la línea baja o sube lo justo.
    var clear: SubtitleClearance = .none
    let look: SubtitleLook
    let fills: Bool
    /// La sincronía elegida (s): con +1 cada línea sale un segundo después.
    var delay: Double = 0

    var body: some View {
        GeometryReader { geo in
            let video = videoRect(in: geo.size)
            let clear = clear.local(origin: geo.frame(in: .global).minY)
            let now = clock.sourceTime - delay
            let active = engine.subtitleCues.filter { $0.startTime <= now && now < $0.endTime }
            ZStack(alignment: .topLeading) {
                ForEach(active.filter { if case .image = $0.body { true } else { false } }) { cue in
                    if case .image(let image) = cue.body { bitmap(image, in: video, clear: clear) }
                }
                let texts = active.filter { if case .image = $0.body { false } else { true } }
                if !texts.isEmpty { textBlock(texts, video: video, screen: geo.size, clear: clear) }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .animation(nil, value: now)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Dónde está el video en pantalla: lo mide la capa de AVPlayer (vía nativa) o se calcula con el tamaño del cuadro (software).
    private func videoRect(in size: CGSize) -> CGRect {
        if let layer = engine.nativePlayerLayer, !layer.videoRect.isEmpty { return layer.videoRect }
        guard let picture = engine.softwareDisplaySize, picture.width > 0, picture.height > 0, size.width > 0, size.height > 0 else {
            // Sin saber todavía cómo es el cuadro: 16:9 centrado (antes se tomaba todo el rectángulo y, con un hueco arriba y abajo
            // del video —el panel en vertical de un Pro Max—, la línea quedaba fuera de la imagen).
            guard size.width > 0, size.height > 0 else { return CGRect(origin: .zero, size: size) }
            let scale = fills ? max(size.width, size.height * DS.Poster.stillAspect) : min(size.width, size.height * DS.Poster.stillAspect)
            let w = scale, h = scale / DS.Poster.stillAspect
            return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
        }
        let scale = fills ? max(size.width / picture.width, size.height / picture.height) : min(size.width / picture.width, size.height / picture.height)
        let w = picture.width * scale, h = picture.height * scale
        return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }

    private func textBlock(_ cues: [SubtitleCue], video: CGRect, screen: CGSize, clear: SubtitleClearance) -> some View {
        // La parte del video que se ve (con «llenar pantalla» el video se sale por los lados).
        let visible = video.intersection(CGRect(origin: .zero, size: screen))
        let fontSize = max(DS.Subtitle.minFont, visible.height * look.heightFraction)
        let lift = subtitleLift
        let placement = cues.compactMap(\.placement).first
        let top = placement?.alignment.map { (7...9).contains($0) } ?? false
        return VStack(spacing: fontSize * DS.Subtitle.lineGap) {
            ForEach(cues) { cue in line(cue, size: fontSize) }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, fontSize)
        // El margen va por dentro del rectángulo del video (si no, en un video que llena el alto la línea se sale por abajo).
        // Nunca encima de los controles ni del nombre del título: baja (arriba) o sube (abajo) lo justo (`SubtitleClearance`).
        .padding(top ? .top : .bottom, margin(visible.height * (look.raised && !top ? DS.Subtitle.raisedMargin : DS.Subtitle.edgeMargin) + lift,
                                              top: top, visible: visible, clear: clear))
        .frame(width: visible.width, height: visible.height, alignment: top ? .top : .bottom)
        .offset(x: visible.minX, y: visible.minY)
    }

    private func margin(_ base: CGFloat, top: Bool, visible: CGRect, clear: SubtitleClearance) -> CGFloat {
        let gap = Double(DS.Subtitle.controlsGap)
        return CGFloat(top ? clear.topMargin(Double(base), edge: visible.minY, gap: gap) : clear.bottomMargin(Double(base), edge: visible.maxY, gap: gap))
    }

    private func line(_ cue: SubtitleCue, size: CGFloat) -> some View {
        styled(cue.body, size: size).subtitleLook(look, size: size)
    }

    private func styled(_ body: SubtitleCue.Body, size: CGFloat) -> Text {
        let base = Font.system(size: size, weight: .semibold)   // ds-exception: la letra se mide con el video, no con Dynamic Type
        switch body {
        case .text(let text):
            return Text(clean(text)).font(base).foregroundStyle(look.text)
        case .richText(let runs):
            var text = AttributedString()
            for run in runs {
                var piece = AttributedString(clean(run.text))
                var font = base
                if run.isBold { font = font.bold() }
                if run.isItalic { font = font.italic() }
                piece.font = font
                if run.isUnderlined { piece.underlineStyle = .single }
                if run.isStruckThrough { piece.strikethroughStyle = .single }
                piece.foregroundColor = run.color.map { Color(red: Double($0.r) / 255, green: Double($0.g) / 255, blue: Double($0.b) / 255) } ?? look.text   // ds-exception: el color lo trae el archivo de subtítulos
                text += piece
            }
            return Text(text)
        case .image:
            return Text("")
        }
    }

    /// Saltos de línea de ASS (`\N`, `\n`) y espacios sobrantes.
    private func clean(_ text: String) -> String {
        // `|` es el salto de línea de MicroDVD (algunos SRT convertidos lo traen tal cual).
        text.replacingOccurrences(of: "\\N", with: "\n").replacingOccurrences(of: "\\n", with: "\n").replacingOccurrences(of: "|", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Una imagen PGS/DVB: su lienzo se acomoda a lo ancho del video, centrado (como lo pide AetherEngine).
    private func bitmap(_ image: SubtitleImage, in video: CGRect, clear: SubtitleClearance) -> some View {
        var canvas = video
        if image.canvasSize.width > 0, image.canvasSize.height > 0 {
            let h = video.width * image.canvasSize.height / image.canvasSize.width
            canvas = CGRect(x: video.minX, y: video.midY - h / 2, width: video.width, height: h)
        }
        let frame = CGRect(x: canvas.minX + image.position.minX * canvas.width, y: canvas.minY + image.position.minY * canvas.height,
                           width: image.position.width * canvas.width, height: image.position.height * canvas.height)
        return Image(decorative: image.cgImage, scale: 1).resizable()
            .frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: CGFloat(clear.place(y: Double(frame.minY - subtitleLift), height: Double(frame.height), gap: Double(DS.Subtitle.controlsGap))))
    }

    /// Con los controles, un poco; con la píldora «2×», lo bastante para que la línea quede por encima de ella.
    private var subtitleLift: CGFloat {
        speedPill ? DS.Subtitle.liftWithSpeedPill : (lifted ? DS.Subtitle.liftWithControls : 0)
    }
}
#endif
