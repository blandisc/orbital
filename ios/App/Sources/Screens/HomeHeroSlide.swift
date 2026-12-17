import SwiftUI
import OrbitalCore
import OrbitalModels

/// Una tarjeta de la portada de Inicio: el arte, su logo, sus datos y «Ver». Aparte de `HomeView` para
/// que Inicio no pase su tope de líneas (18 nov 2026, con el tablero). En el tablero (MI2) es una tarjeta con esquinas
/// (`tile`); si no, de orilla a orilla en oscuro.
struct HomeHeroSlide: View {
    @Environment(\.titleName) var titleName
    @Environment(AppEnvironment.self) private var env
    @Environment(\.colorScheme) private var scheme
    let s: Suggestion
    let aspect: CGFloat
    /// Lo que se encima «Seguir viendo» en su borde (0 en claro y en el tablero).
    let overlap: CGFloat
    var tile = false
    let open: (TitleRoute) -> Void

    var body: some View {
        // La portada abre la ficha con su propio toque; «Ver» va aparte (un botón dentro de un NavigationLink puede abrir la
        // ficha en vez de reproducir).
        // Sin el porqué en turquesa arriba del título («En tendencia esta semana»): en la portada sobraba (Fer, 13 dic 2026:
        // «podríamos quitar el letrerito… del carrusel principal»). El logo, sus datos y «Ver» bastan.
        BleedArt(url: s.wide, title: titleName(s.title, id: s.imdb, kind: s.kind), aspect: aspect, fallback: s.poster, tall: TallArtKey(imdb: s.imdb, kind: s.kind), tile: tile, footVeil: true, progressive: true, stretch: HomeView.pageTop) {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    TitleLogo(url: titleName.logo(s.logo, for: s.title, id: s.imdb, kind: s.kind), title: titleName(s.title, id: s.imdb, kind: s.kind), size: .hero)
                    DataLine(parts: Self.data(s, language: env.services.appSettings.uiLanguage), color: DS.onArtSecondary, trakt: TraktRatings.shown(s.imdb, fallback: s.traktRating))
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("home-hero-title")
                .accessibilityAction(named: Text("Ver ficha")) { open(s.route) }
                HeroActions { buttons }
            }
            // La portada es arte de alto fijo: con letra de accesibilidad su texto se salía por arriba de la tarjeta (bordes,
            // SE con letra grande). Crece hasta xxxLarge, como las piezas del mosaico; el visor de contenido grande lo amplía.
            .dsChromeType()
            .accessibilityShowsLargeContentViewer()
            .frame(maxWidth: HomeBoard.duo ? HomeBoard.duoHalfContent - (scheme == .light ? DS.Space.gutter : 0) : nil, alignment: .leading)   // IA1-A: el texto y «Ver», en la mitad izquierda del Duo (en claro, la tarjeta ya mete su orilla)
            // Los puntos (en ventana ancha van debajo) y, en oscuro, lo que se encima. En el tablero (Mac, iPad) «Ver» va más
            // cerca de la orilla de abajo: se veía flotando a media tarjeta (Fernando, 24 nov 2026).
            .padding(.bottom, overlap + (tile ? DS.Space.s2 : WindowMetrics.roomy ? DS.Space.s4 : DS.Space.s6))
        }
        .environment(\.artCentered, Double(aspect) >= ArtFit.tallBelow)   // marco ancho (el Duo): el carrusel, al centro
        .environment(\.artFromTop, Double(aspect) >= ArtFit.tallBelow)   // y desde arriba: abajo va el texto
        .contentShape(Rectangle())
        .onTapGesture { open(s.route) }
    }

    @ViewBuilder private var buttons: some View {
        Group {
            Button {
                if s.kind == "series" { open(s.route) } else { Task { await env.play(s) } }
            } label: {
                Label { s.kind == "series" ? Text("Ver la serie") : Text("Ver") } icon: { Image(systemName: "play.fill") }.lineLimit(1)
            }
            .dsPrimaryButton()
        }
        if env.services.orbital.isConfigured {
            // Un toque lo explica («¿Ver en la TV?»), el segundo lo manda: solo el ícono no decía qué hacía.
            ConfirmIconButton(symbol: "tv.and.mediabox", prompt: "¿Ver en la TV?", label: "Ver en la TV") {
                Task { await env.playOnTV(kind: s.kind, metaID: s.imdb, videoID: s.kind == "movie" ? s.imdb : nil, title: s.title) }
            }
        }
    }

    /// Arranca aunque el carrusel siga cubierto. Solo las portadas cercanas compiten por la red.
    static func warm(_ items: [Suggestion], logos: [String?], currentIndex: Int, ready: @MainActor () -> Void) async {
        guard items.indices.contains(currentIndex) else { return }
        await withTaskGroup(of: Bool.self) { group in
            for (index, item) in items.enumerated() {
                let isCurrent = index == currentIndex
                group.addTask(priority: isCurrent ? .userInitiated : .utility) {
                    async let backdrop: Void = warmBackdrop(item.wide, urgent: isCurrent)
                    async let logo: Void = warmLogo(logos[index])
                    _ = await (backdrop, logo)
                    return isCurrent
                }
            }
            for await isCurrent in group where isCurrent && !Task.isCancelled { ready() }
        }
    }

    private static func warmBackdrop(_ address: String, urgent: Bool) async {
        guard let preview = Artwork.preview(address), let url = URL(string: preview.url) else { return }
        _ = await ImagePipeline.shared.image(url, maxPixel: CGFloat(preview.pixels), urgent: urgent)
    }

    private static func warmLogo(_ address: String?) async {
        guard let address, let url = URL(string: address), await LogoTrim.load(url) != nil else { return }
        _ = await LogoTone.isDark(url)
    }

    /// Las primeras tarjetas de las filas a las que se baja desde Inicio.
    static func startupPosters(_ model: HomeModel) -> [String] {
        let kind = model.spotlightKind ?? "series"
        let chart = model.top(kind: kind).prefix(DS.Size.heroPrefetch).flatMap { [$0.poster, $0.posterFallback].compactMap { $0 } }
        let gaps = model.gaps(kind: kind).filter { $0.rank <= DS.Size.heroPrefetch }.compactMap(\.poster)
        return model.continueWatching.prefix(DS.Size.heroPrefetch).compactMap { $0.background ?? $0.poster } + chart + gaps
    }

    /// «Película · 2024 · Drama».
    static func data(_ s: Suggestion, language: String) -> [String] {
        [Strings.kind(s.kind, language: language), s.year.map(String.init), Vocabulary.genres(s.genres, language: language).first].compactMap { $0 }
    }
}
