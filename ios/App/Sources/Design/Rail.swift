import SwiftUI
import OrbitalCore
import OrbitalModels

/// La fila horizontal de portadas (`Rail`) y la portada que lleva a la ficha (`TitleLink`). Sin reflejos: se quitaron de toda
/// la app (Fernando, 2 nov 2026, C1/F3/G4/H1: un efecto de moda que no decía nada del título).
extension EnvironmentValues {
    /// El nombre bajo cada póster: sí en cuadrículas, no en las tiras de una sección (el póster ya lo dice).
    @Entry var posterCaptions = true
    /// LI-A: dentro de una lista (`listInside`), el pie bajo el póster va en letra de dato, legible y sin partirse.
    @Entry var posterCaptionData = false
}


/// Una fila horizontal de portadas con su título; con `route`, el encabezado dice cuántos hay y abre la lista completa.
struct Rail<Content: View>: View {
    let title: LocalizedStringKey
    var trailing: LocalizedStringKey?
    var count: Int?
    var route: HomeListRoute?
    /// El porqué arriba del título y de dónde viene (su sello).
    var eyebrow: Text?
    var source: ListSource?
    /// Una fila de descubrir junto a lo tuyo (Inicio): el título un paso más chico (`DSSectionHead(quiet:)`).
    var quiet = false
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            Group {
                if let route {
                    NavigationLink(value: route) { DSSectionHead(title: Text(title), trailing: trailing.map { Text($0) }, count: count, chevron: true, source: source, eyebrow: eyebrow, quiet: quiet) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("row-head")   // el enlace se queda con el id del encabezado de adentro
                } else {
                    DSSectionHead(title: Text(title), trailing: trailing.map { Text($0) }, count: count, source: source, eyebrow: eyebrow, quiet: quiet)
                }
            }
            .padding(.horizontal, DS.Space.gutter)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: DS.Space.s2) { content }.scrollTargetLayout().environment(\.posterCaptions, false)
            }
            .rowEdge(.bleeds)   // lo que crece al picarlo (o al dejarlo apretado) no se corta en la orilla del listón
            .contentMargins(.horizontal, DS.Space.gutter, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .pagingArrows()   // C4: ‹ › con el puntero
            .edgeBump()   // al final de la fila, un golpe suave en la mano
            .accessibilityElement(children: .contain).accessibilityIdentifier("row-body")   // B3/B7: lo primero de la fila (RitmoUITests)
        }
    }
}

/// Una portada que lleva a la ficha, con su nombre debajo.
struct TitleLink: View {
    @Environment(\.titleName) var titleName
    let route: TitleRoute
    var badge: LocalizedStringKey?
    /// El ícono de la placa (el calendario de cuándo sale).
    var badgeSymbol: String?
    /// Su puesto en una plataforma: la píldora con su logo (`PlatformBadge`).
    var platformRank: (rank: Int, platform: String)?
    /// Está en tu watchlist: un marcador en la esquina (sin texto que se corte en un póster angosto).
    var bookmarked = false
    /// Quitar de Mi lista con un toque en el marcador (`DSBookmarkToggle`, con «Deshacer»); sin esto, la placa es solo un dato.
    var unbookmark: (() -> Void)? = nil
    /// El puesto en un Top 10 (chart de Netflix, JustWatch…), si la lista lo trae.
    var rank: Int?
    var progress: Double?
    var width: CGFloat = DS.Poster.railWidth
    /// Un renglón más debajo del nombre («2021 · Película»): distingue títulos que se llaman igual.
    var detail: Text?
    /// Cuántos renglones puede ocupar `detail` (2 con letra de accesibilidad en Buscar).
    var detailLines = 1
    var titleLines = 1
    /// Otro póster si el primero no carga (Buscar: el de TMDB).
    var fallbackPoster: String? = nil
    @Environment(\.posterCaptions) private var captions
    @Environment(\.posterCaptionData) private var captionData

    /// El marcador va como botón encima del enlace (dentro del enlace, el toque abriría la ficha).
    private var bookmarkIsControl: Bool { bookmarked && unbookmark != nil && badge == nil && rank == nil && platformRank == nil }

    var body: some View {
        link.overlay(alignment: .topLeading) {
            if bookmarkIsControl, let unbookmark { DSBookmarkToggle(listName: Text("Mi lista"), action: unbookmark) }
        }
    }

    private var link: some View {
        TitleNavigationLink(route: route) {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                PosterCard(title: titleName(route.title, id: route.metaID, kind: route.kind), poster: route.poster, badge: badge, badgeSymbol: badgeSymbol, platformRank: platformRank, bookmarked: bookmarked && !bookmarkIsControl, rank: rank, progress: progress, width: width, fallback: fallbackPoster)
                    .titleZoomSource(route)
                // En una tira (Editorial) el póster habla solo; en una cuadrícula (resultados, géneros) el nombre ayuda a distinguir.
                if captions {
                    Group {
                        if captionData {
                            // LI-A (como la TV): el nombre y el año en letra de dato; el dato no se parte (se achica) y siempre
                            // ocupa su renglón, así el año queda a la misma altura en toda la fila.
                            Text(verbatim: titleName(route.title, id: route.metaID, kind: route.kind)).recipe(.data, color: DS.text)
                                .lineLimit(titleLines, reservesSpace: true)
                                .minimumScaleFactor(titleLines > 1 ? DS.ListInside.titleMinScale : 1)
                                .multilineTextAlignment(.leading)
                            (detail ?? Text(verbatim: " ")).recipe(.data, color: DS.textMuted).lineLimit(1).minimumScaleFactor(DS.ListInside.titleMinScale)
                                .accessibilityHidden(detail == nil)
                        } else {
                            Text(verbatim: titleName(route.title, id: route.metaID, kind: route.kind)).recipe(.footnote).lineLimit(1)
                            if let detail { detail.recipe(.footnote).lineLimit(detailLines) }
                        }
                    }
                    .clearsFold()   // FD1-B: el nombre no queda en el pliegue del Duo
                    .frame(width: width, alignment: .leading)
                }
            }
        }
        .buttonStyle(.plain)
        .dragsToTV(route)   // DX2: con el control abierto a la derecha del Duo, se arrastra hasta él
        .accessibilityIdentifier("title-link")   // para las pruebas de interfaz
    }
}
