import SwiftUI
import UIKit
import CoreImage
import OrbitalCore
import OrbitalModels

// Las piezas del catálogo de Orbital para iPhone. Una pantalla se arma con estas; si falta una, se agrega aquí.
// Equivalencias con la TV: Chip, Badge, Progress, SectionHead, Card (PosterCard), FeatureTile (HeroCard), Mosaic (`Design/Mosaic.swift` ↔ `foryou-mosaic`), Button, Sheet.


/// Imágenes de la red reducidas al tamaño en que se ven (`ImagePipeline`): reemplaza a `AsyncImage` en toda la app.
/// Una imagen remota (pósters, fondos, logos): la baja `ImagePipeline` reducida al tamaño en que se ve, con caché en
/// memoria y disco compartido por toda la app, y la decodifica fuera del hilo principal. Si ya estaba en memoria
/// aparece en el primer fotograma (sin parpadeo al reciclar la pieza). Mismo contrato que `AsyncImage`.
enum RemoteImagePhase { case loading, success(Image), failure }

struct RemoteImage<Content: View>: View {
    let url: URL
    let maxPoints: CGFloat
    /// La fase y, ya cargada, la imagen misma (su forma decide si se recorta o va completa, `ArtFit`; en ella se busca al sujeto).
    let content: (RemoteImagePhase, UIImage?) -> Content
    @State private var loaded: UIImage?
    @State private var didFail = false
    @Environment(\.perfTag) private var perfTag

    init(url: URL, maxPoints: CGFloat, @ViewBuilder content: @escaping (RemoteImagePhase) -> Content) {
        self.url = url; self.maxPoints = maxPoints; self.content = { phase, _ in content(phase) }
    }

    init(url: URL, maxPoints: CGFloat, @ViewBuilder sized: @escaping (RemoteImagePhase, UIImage?) -> Content) {
        self.url = url; self.maxPoints = maxPoints; self.content = sized
    }

    var body: some View {
        // La carga cuelga de un ancla que siempre existe, no del contenido: si quien llama no pinta nada mientras carga
        // (`if case .success…` sin `else`), el contenido es vacío, SwiftUI no lo monta y su `.task` nunca corría. Así el muro
        // de Explorar se quedaba en las sombras de los pósters (19 nov 2026). `RemoteImageTests` lo vigila.
        ZStack {
            content(phase, shown)
            Color.clear.frame(width: 0, height: 0).accessibilityHidden(true).task(id: url) { await load() }   // ds-exception: el ancla invisible de la carga (sin tamaño)
        }
    }

    private var shown: UIImage? {
        loaded ?? ImagePipeline.shared.cached(url, maxPixel: maxPoints * ImagePipeline.screenScale)
    }

    /// La caché se consulta al pintar, no al crear la vista: SwiftUI crea la vista cada vez que se pinta su padre (cada
    /// póster de cada estante), pero solo la vuelve a pintar si cambió algo suyo.
    private var phase: RemoteImagePhase {
        if let shown { return .success(Image(uiImage: shown)) }
        return didFail ? .failure : .loading
    }

    /// Si falla, se vuelve a pedir mientras siga en pantalla (V4, Fernando, 22 nov 2026: «algunas imágenes siguen sin
    /// cargarse»): con la red o la Mac ocupadas una descarga se pasaba de tiempo y el póster se quedaba en su sombra hasta
    /// salir y volver a entrar; y como el fallo se anota un minuto, las demás piezas con esa imagen ni lo intentaban.
    private func load() async {
        let pixels = maxPoints * ImagePipeline.screenScale
        if let hit = ImagePipeline.shared.cached(url, maxPixel: pixels) { if loaded !== hit { loaded = hit }; if let perfTag { Self.seen(perfTag) }; return }   // al volver a aparecer, la misma: no se repinta
        loaded = nil   // otra URL en la misma vista: no se queda la imagen de antes mientras llega (o si falla) la nueva
        #if DEBUG
        let asked = Perf.now()   // con `-perf`: cuánto esperó este póster en pantalla hasta verse (`Perf.imageWait`)
        defer { if loaded != nil { Perf.imageWait(url: url, ms: Perf.now() - asked) } }
        #endif
        var skip = ImagePipeline.shared.recentlyFailed(url, maxPixel: pixels)   // falló hace poco: primero espera, no la pide ya
        didFail = skip
        for wait in [0] + DS.Timing.imageRetries {
            if wait > 0 { _ = await Task.nap(for: .seconds(wait)) }
            if Task.isCancelled { return }
            if !skip { await attempt(pixels); if loaded != nil || Task.isCancelled { return } }
            skip = false
        }
    }

    private func attempt(_ pixels: CGFloat) async {
        #if DEBUG
        ImageWait.begin(); defer { ImageWait.end(loaded != nil) }
        #endif
        // Un fondo o un póster: primero su versión ligera (llega en una fracción) y encima la buena cuando esté.
        // (También si la buena ya está en el disco: decodificar 1920 px tarda; la ligera sale casi al instante.)
        if let preview = Artwork.preview(url.absoluteString), pixels > CGFloat(preview.pixels), let quickURL = URL(string: preview.url) {
            // La buena se pide hasta que llegó la ligera (11 dic 2026, «que carguen por lo menos el doble de rápido»): antes
            // salían juntas y las ~100 de un mosaico frío peleaban la red con sus 100 versiones buenas (21 MB contra 7 MB);
            // ahora la pantalla entera se ve primero y luego se enfoca.
            if let quick = await ImagePipeline.shared.image(quickURL, maxPixel: CGFloat(preview.pixels), urgent: true), !Task.isCancelled {
                if loaded == nil { arrive(quick); if let perfTag { Self.seen(perfTag) } }
            }
            if Task.isCancelled { return }
            let image = await ImagePipeline.shared.image(url, maxPixel: pixels)
            if Task.isCancelled { return }
            if let image { arrive(image); if let perfTag { Perf.mark(perfTag + ".sharp") } } else if loaded == nil { didFail = true }
            return
        }
        let image = await ImagePipeline.shared.image(url, maxPixel: pixels)
        if Task.isCancelled { return }
        if let image { arrive(image); if let perfTag { Self.seen(perfTag) } } else { didFail = true; Self.failed(url) }
    }

    /// Con `-perf`: la primera imagen de la vista («tag.image») y la sexta («tag.image6»: la primera pantalla de una
    /// cuadrícula, la medida de «los pósters cargan en…», Fer, 13 dic 2026).
    @MainActor private static func seen(_ tag: String) {
        Perf.mark(tag + ".image")
        guard Perf.isOn else { return }
        ImageTally.count[tag, default: 0] += 1
        if ImageTally.count[tag] == 6 { Perf.mark(tag + ".image6") }
    }

    /// Con `-perf`: cuál imagen no cargó (después de sus reintentos), para encontrar los pósters que no salen.
    @MainActor private static func failed(_ url: URL) {
        guard Perf.isOn else { return }
        Perf.record("image.failed " + url.absoluteString.replacingOccurrences(of: " ", with: "%20"), 0)
    }

    /// Lo que llega de la red entra con un fundido corto (sobre el tono de la pieza, y la versión buena sobre la ligera: se
    /// enfoca en vez de saltar). Lo que ya estaba en caché se pinta al instante, sin fundido: si no, la app se sentiría lenta.
    /// Solo opacidad: se vale también con «Reducir movimiento».
    private func arrive(_ image: UIImage) {
        withAnimation(DS.Motion.fade) { loaded = image }
    }
}

/// Cuántas imágenes llevan cargadas por etiqueta de `-perf` (en un tipo aparte: `RemoteImage` es genérico).
@MainActor private enum ImageTally { static var count: [String: Int] = [:] }
