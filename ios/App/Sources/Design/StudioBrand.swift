import SwiftUI
import OrbitalCore

/// Rutas de TMDB para la primera carga y la demo. Verificadas el 16 dic 2026 en
/// https://www.themoviedb.org/company/{id}/movie. El logo que devuelva la API tiene prioridad.
enum StudioLogoPaths {
    static let byID = [
        41077: "/1ZXsGaFPgrgS6ZZGS37AqD5uU12.png", // A24
        3: "/1TjvGVDMYsj6JBxOAkUHpPEwLf7.png", // Pixar
        10342: "/uFuxPEZRUcBTEiYIxjHJq62Vr77.png", // Studio Ghibli
        420: "/mIkZDuulwMPzESbzF9lg3rD8CcO.png", // Marvel Studios
        1: "/tlVSws0RvvtPBwViUyOFAO0vcQS.png", // Lucasfilm
        3172: "/rzKluDcRkIwHZK2pHsiT667A2Kw.png", // Blumhouse
        521: "/3BPX5VGBov8SDqTV7wC1L1xShAS.png", // DreamWorks Animation
        90733: "/3K9wCZTyDgop3ITK1rDi6T2PckE.png", // NEON
    ]
}

/// El mismo PNG transparente que en los filtros, sobre arte oscuro. La tarjeta da el tamaño y la etiqueta.
struct StudioBrand: View {
    let id: Int
    let name: String
    let logo: String?
    var showsNameFallback = true

    private var address: URL? {
        if let logo, let url = URL(string: logo), url.scheme == "https" { return url }
        guard let path = StudioLogoPaths.byID[id] else { return nil }
        return URL(string: Tmdb.images + "/w300" + path)
    }

    var body: some View {
        Group {
            if let url = address {
                RemoteImage(url: url, maxPoints: DS.Collections.studioLogoWidth) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().renderingMode(.template).scaledToFit().foregroundStyle(DS.paper)
                    default: fallback
                    }
                }
            } else {
                fallback
            }
        }
        .shadow(DS.Elevation.high.drop(0))
        .accessibilityHidden(true)
    }

    @ViewBuilder private var fallback: some View {
        if showsNameFallback {
            Text(verbatim: name).recipe(.cardTitle, color: DS.paper).multilineTextAlignment(.center)
                .lineLimit(2).minimumScaleFactor(DS.Size.statScale)
        } else {
            Image(systemName: "film.stack").font(DS.TextRecipe.section.font).foregroundStyle(DS.paper)
        }
    }
}
