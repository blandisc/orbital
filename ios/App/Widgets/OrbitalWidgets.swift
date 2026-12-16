import ActivityKit
import SwiftUI
import ImageIO
import WidgetKit
import OrbitalCore

@main
struct OrbitalWidgets: WidgetBundle {
    var body: some Widget {
        // Lo de la consola y lo solo de Fernando: solo en Ultra (D1-B). Plus y Orbital no tienen TV ni «Un Simpson al azar», así
        // que esos widgets no aparecen en la galería (`EDITION_<versión>` en `project.yml`). El orden de Ultra es el de siempre.
        NextUpWidget()
        ReleasesWidget()   // «Lo nuevo de lo tuyo»: lo que ya salió de tus series y lo que viene
        #if !(EDITION_plus || EDITION_orbital)
        SimpsonsWidget()   // «Los Simpson en la tele»
        #endif
        ListMosaicWidget()   // «Mosaico de una lista»: la lista de Explorar que elijas
        DownloadLiveActivity()
        #if !(EDITION_plus || EDITION_orbital)
        TVLiveActivity()   // «Viendo en la TV»: lo que pone tu Orbital, con pausa y ±10 s
        RemoteControlButton()   // el control de tu Orbital en el Centro de control (mismo kind de antes: el que ya estaba puesto revive)
        SimpsonsControlButton()   // «Un Simpson al azar» en el Centro de control
        #endif
    }
}

/// Las descargas en la pantalla bloqueada y en la Dynamic Island: qué baja, cuánto lleva y cuántas faltan.
struct DownloadLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DownloadActivityAttributes.self) { context in
            lockCard(context.state)
            .environment(\.locale, Locale(identifier: context.state.language))   // el idioma de la app, no el del sistema
            .environment(\.colorScheme, .dark)   // el fondo es el velo oscuro en los dos modos: letra clara siempre
            .activityBackgroundTint(DS.scrimStrong)
            .activitySystemActionForegroundColor(DS.paper)
            .widgetURL(link(context.state))   // tocarla abre Descargas (las de Juegos si baja un juego)
        } dynamicIsland: { context in
            DynamicIsland {
                // Abierta: el póster a la izquierda, el porcentaje a la derecha y, abajo, nombre, episodio y avance (con aire:
                // nada se corta contra la orilla de la isla).
                DynamicIslandExpandedRegion(.leading) {
                    ActivityPoster(file: context.state.poster, width: DS.Widget.islandPoster, game: context.state).padding(.leading, DS.Space.s1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    counter(context.state).font(DS.font(.lg, weight: .semibold)).padding(.trailing, DS.Space.s1)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 0) {
                        batchTitle(context.state).font(DS.font(.md, weight: .semibold)).lineLimit(1)
                        nowLine(context.state).font(DS.font(.sm)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .environment(\.locale, Locale(identifier: context.state.language))
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: DS.Space.s1) {
                        BatchBar(state: context.state)
                        subtitleText(context.state).font(DS.font(.sm)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .padding(.horizontal, DS.Space.s1)
                    .environment(\.locale, Locale(identifier: context.state.language))
                }
            } compactLeading: {
                ActivityPoster(file: context.state.poster, width: DS.Space.s6, game: context.state)
            } compactTrailing: {
                // Un anillo chico y blanco que se llena (con la app en segundo plano, solo hasta la hora estimada); al terminar,
                // la palomita. Antes: el porcentaje, que en segundo plano se volvía una cuenta regresiva que estiraba la isla.
                compactProgress(context.state)
            } minimal: {
                Image(systemName: context.state.done ? "checkmark" : context.state.game ? "gamecontroller.fill" : "arrow.down").font(DS.font(.sm, weight: .bold))
                    .foregroundStyle(context.state.done ? DS.good : DS.paper)
            }
            .widgetURL(link(context.state))
        }
    }

    private func link(_ s: DownloadActivityAttributes.ContentState) -> URL { s.game ? WidgetLink.gameDownloadsURL : WidgetLink.downloadsURL }

    func lockCard(_ state: DownloadActivityAttributes.ContentState) -> some View {
        HStack(spacing: DS.Space.s4) {
            ActivityPoster(file: state.poster, width: DS.Widget.activityPoster, game: state)
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                HStack(spacing: DS.Space.s1) {
                    Image("orbital.mark").foregroundStyle(state.waiting ? DS.onArtSecondary : DS.brandMoon)
                    Text(state.game ? "Juegos" : "Descargas")
                    Spacer(minLength: DS.Space.s1)
                    counter(state).monospacedDigit().foregroundStyle(state.done ? DS.good : DS.paper)
                }
                .font(DS.font(.sm, weight: .semibold)).foregroundStyle(state.waiting ? DS.onArtSecondary : DS.accent)
                batchTitle(state).font(DS.font(.lg, weight: .semibold)).foregroundStyle(DS.paper)
                if state.total > 1 || (!state.detail.isEmpty && state.detail != state.title) || (state.game && state.expected > 0) {
                    nowLine(state).font(DS.font(.sm)).foregroundStyle(DS.onArtSecondary)
                }
                if !state.done { BatchBar(state: state) }
                subtitleText(state).font(DS.font(.sm)).foregroundStyle(state.waiting ? DS.warning : DS.onArtSecondary)
            }.lineLimit(1)
        }
        .padding(.horizontal, DS.Space.s4)
        .padding(.vertical, DS.Space.s2 + DS.Space.s1)
    }


    /// «The Office y 2 más» (o solo el nombre); terminado, «3 listas para ver» («3 listos para jugar» si son juegos).
    private func batchTitle(_ s: DownloadActivityAttributes.ContentState) -> Text {
        if s.done, s.total > 1 { return s.game ? Text("\(s.total) listos para jugar") : Text("\(s.total) listas para ver") }
        if s.otherTitles > 0 { return Text("\(Text(verbatim: s.title)) y \(s.otherTitles) más") }
        return Text(verbatim: s.title)
    }

    /// «2 de 5» con varias; con una sola, el porcentaje de siempre.
    @ViewBuilder private func counter(_ s: DownloadActivityAttributes.ContentState) -> some View {
        if s.total > 1 && !s.done { Text("\(min(s.total, s.finished + 1)) de \(s.total)").monospacedDigit() }
        else { percent(s) }
    }

    /// Qué baja ahora: «ahora: T2 · E5 · 40 %» con varias; con una, su episodio.
    private func nowLine(_ s: DownloadActivityAttributes.ContentState) -> Text {
        let detail = s.detail.isEmpty ? s.title : s.detail
        // Un juego: su consola y cuánto lleva de cuánto, en GB (pesan mucho más que un episodio: se dice).
        if s.game, !s.done, s.total <= 1, s.expected > 0 {
            return Text("\(Text(verbatim: detail)) · \(gigabytes(s.written, s.language)) de \(gigabytes(s.expected, s.language))\u{00A0}GB")
        }
        if s.total > 1 && !s.done { return Text("ahora: \(Text(verbatim: detail)) · \(Text(verbatim: "\(Int((s.current * 100).rounded())) %"))") }
        return Text(verbatim: detail)
    }

    /// La barra: con la app en segundo plano avanza sola hasta la hora estimada; si no, la fracción que mandó la app.
    @ViewBuilder private func bar(_ state: DownloadActivityAttributes.ContentState) -> some View {
        if !state.done, let start = state.estimateStart, let end = state.estimateEnd, end > start {
            ProgressView(timerInterval: start...end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
        } else {
            ProgressView(value: state.fraction)
        }
    }

    /// «Fin estimado · 10:42» mientras avanza sola; si no, lo de siempre.
    private func subtitleText(_ state: DownloadActivityAttributes.ContentState) -> Text {
        if !state.done, !state.waiting, let end = state.estimateEnd {
            return Text("Fin estimado · \(end.formatted(Date.FormatStyle(locale: Locale(identifier: state.language)).hour().minute()))")
        }
        return Text(subtitle(state))
    }

    private func percent(_ state: DownloadActivityAttributes.ContentState) -> some View {
        Group {
            if state.done { Image(systemName: "checkmark.circle.fill").foregroundStyle(DS.good) }
            // En segundo plano, lo que falta en cuenta regresiva (el porcentaje se quedaría congelado), con ancho fijo.
            else if let end = state.estimateEnd, end > .now {
                Text(timerInterval: Date.now...end, countsDown: true).monospacedDigit().multilineTextAlignment(.trailing)
                    .frame(width: DS.Widget.timerWidth, alignment: .trailing)
            }
            else { Text(state.fraction, format: .percent.precision(.fractionLength(0))).monospacedDigit() }
        }
    }

    @ViewBuilder private func compactProgress(_ state: DownloadActivityAttributes.ContentState) -> some View {
        if state.done {
            Image(systemName: "checkmark.circle.fill").font(DS.font(.sm, weight: .bold)).foregroundStyle(DS.good)
        } else {
            Group {
                if let start = state.estimateStart, let end = state.estimateEnd, end > start {
                    ProgressView(timerInterval: start...end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                } else {
                    ProgressView(value: state.fraction)
                }
            }
            .progressViewStyle(.circular)
            .tint(DS.paper)
            .frame(width: DS.Widget.compactRing, height: DS.Widget.compactRing)
        }
    }

    private func gigabytes(_ bytes: Int64, _ language: String) -> String {
        (Double(bytes) / 1_000_000_000).formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: language)))
    }

    private func subtitle(_ state: DownloadActivityAttributes.ContentState) -> LocalizedStringKey {
        if state.done, state.game { return "Listo para jugar sin la TV" }
        if state.done { return "Disponible sin conexión" }
        if state.waiting { return "En espera" }   // en pausa o esperando red
        if state.total > 1 { return "\(state.finished) de \(state.total) listas" }
        return state.remaining > 1 ? "Faltan \(state.remaining)" : "Descargando…"
    }
}

/// El póster de lo que baja (lo dejó la app en el App Group); sin él, la flecha de descarga.
struct ActivityPoster: View {
    let file: String?
    let width: CGFloat
    /// Lo que va mientras no hay póster: la descarga, su flecha; la tele, el ícono de la tele (no una flecha de descarga).
    var placeholder = "arrow.down.circle.fill"
    /// Un juego: su caja con la forma de su consola (no la de un póster) y, sin portada, un control.
    var aspect: CGFloat = DS.Poster.aspect

    init(file: String?, width: CGFloat, placeholder: String = "arrow.down.circle.fill") {
        self.file = file; self.width = width; self.placeholder = placeholder
    }

    init(file: String?, width: CGFloat, game state: DownloadActivityAttributes.ContentState) {
        self.init(file: file, width: width, placeholder: state.game ? "gamecontroller.fill" : "arrow.down.circle.fill")
        if state.game, state.boxAspect > 0 { aspect = state.boxAspect }
    }

    @Environment(\.displayScale) private var scale

    var body: some View {
        // Reducida al tamaño exacto de donde va: una imagen más grande que su lugar (la de 240 px en la isla compacta, de
        // 20 pt) hace que iOS no dibuje la actividad y enseñe solo bloques grises.
        if let file, let url = WidgetStore.imageURL(file), let image = Self.thumbnail(url, maxPixel: width / min(aspect, DS.Poster.aspect) * scale) {
            Image(uiImage: image).resizable().scaledToFill()
                .frame(width: width, height: width / aspect)
                .clipShape(RoundedRectangle(cornerRadius: DS.Widget.posterRadius, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: DS.Widget.posterRadius, style: .continuous).strokeBorder(DS.hairline, lineWidth: DS.Size.hairline) }
                .accessibilityHidden(true)
        } else {
            Image(systemName: placeholder).font(DS.font(.lg)).foregroundStyle(DS.onArtSecondary)
                .frame(width: width, height: width / aspect)
                .background(DS.fill, in: RoundedRectangle(cornerRadius: DS.Widget.posterRadius, style: .continuous))
                .accessibilityHidden(true)
        }
    }

    static func thumbnail(_ url: URL, maxPixel: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: max(1, Int(maxPixel.rounded(.up)))]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }
}


/// D3: la tanda en tramos, uno por descarga (verde lo listo, blanco lo que baja, gris lo que falta). Con una sola descarga o más
/// de `DS.Widget.batchSegmentsMax`, una barra seguida con el avance de todo.
struct BatchBar: View {
    let state: DownloadActivityAttributes.ContentState

    var body: some View {
        if state.total > 1 && state.total <= DS.Widget.batchSegmentsMax {
            HStack(spacing: DS.Widget.batchGap) {
                ForEach(0..<state.total, id: \.self) { i in
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(i < state.finished || state.done ? DS.good : DS.fillStrong)
                            if i == state.finished && !state.done {
                                Capsule().fill(state.waiting ? DS.warning : DS.brandMoon).frame(width: geo.size.width * state.current)
                            }
                        }
                    }
                }
            }
            .frame(height: DS.Widget.batchHeight)
            .accessibilityLabel(Text("\(state.finished) de \(state.total) listas"))
        } else {
            ProgressView(value: state.done ? 1 : state.fraction).tint(state.done ? DS.good : (state.waiting ? DS.warning : DS.brandMoon))
        }
    }
}
