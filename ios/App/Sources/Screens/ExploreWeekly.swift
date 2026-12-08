import SwiftUI
import OrbitalCore
import OrbitalModels

/// «Esta semana» en Explorar (Fernando, 23 nov 2026, ED-B y ED-C): las listas de `listas/explorar.json` que tocan hoy. Primero
/// los especiales de temporada (los de Halloween y Navidad de Los Simpson, el terror en octubre), luego las listas famosas que
/// rotan cada lunes. Cada tarjeta es como las de Premios (abanico de pósters, nombre y de qué se trata debajo) y abre su
/// colección, la misma pantalla que Criterion o el Top 250. Sin tabla ni copia guardada, la sección no sale.
struct ExploreWeekly: View {
    @Environment(AppEnvironment.self) private var env

    /// DS-A · DS-B (Fernando, 4 dic 2026): «Descubre» son tiras de ~10 pósters que se deslizan; tocar el encabezado abre la
    /// colección entera. Cada tira entra con su emblema y su nombre (DS-A); las de temporada y de premios llevan además un
    /// fondo de ambiente de orilla a orilla con su color (DS-B). Ya no hay tarjetas con palomitas en blanco y negro.
    var body: some View {
        let model = env.repisa
        let _ = model.track()
        let ready = model.weekly.filter { !$0.items.isEmpty }   // nunca una tira vacía mientras llegan sus pósters
        // Del rótulo a la primera tira, `titleToContent`; entre tiras, siempre `betweenSubsections`, con fondo o sin él.
        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            DSChapterHead(label: CollectionSection.weekly.title, symbol: CollectionSection.weekly.symbol)
            VStack(alignment: .leading, spacing: DS.Layout.betweenSubsections) {
                ForEach(ready, id: \.id) { collection in strip(collection) }
            }
        }
    }

    /// Temporadas (Navidad, Halloween…) y premios: con ambiente (DS-B). Lo demás, solo con su emblema (DS-A).
    static func hasAmbient(art: String, id: String) -> Bool {
        DS.Collections.season(art) != DS.Collections.studio || DS.Collections.awardWords.contains { id.lowercased().contains($0) }
    }

    /// La imagen de un capítulo («serie:temporada:episodio»), la misma fuente que el resto de los capítulos.
    static func still(_ item: CanonCollection.Item) -> String? {
        let parts = item.imdb.split(separator: ":")
        guard parts.count == 3 else { return nil }
        return "https://episodes.metahub.space/\(parts[0])/\(parts[1])/\(parts[2])/w780.jpg"
    }

    private func strip(_ collection: CanonCollection) -> some View {
        let list = env.repisa.weeklyList(collection.id)
        let words = list?.words(env.services.appSettings.uiLanguage)
        let name = words?.title ?? collection.id
        let art = DS.Collections.art(list?.art, id: collection.id)
        let award = DS.Collections.awardWords.contains { collection.id.lowercased().contains($0) }
        let tint = award ? DS.Collections.gold : DS.Collections.artTint(art)
        let ambient = Self.hasAmbient(art: art, id: collection.id)
        return VStack(alignment: .leading, spacing: DS.Space.s2) {
            NavigationLink(value: WeeklyListRoute(id: collection.id)) {
                HStack(spacing: DS.Space.s2) {
                    CollectionIconEmblem(slug: art, name: name, size: DS.Collections.stripEmblem, glow: tint)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: name).recipe(.cardTitle, color: DS.text).lineLimit(2)
                        if let about = words?.about, !about.isEmpty { Text(verbatim: about).recipe(.footnote, color: DS.textMuted).lineLimit(1) }
                    }
                    Spacer(minLength: DS.Space.s2)
                    Text("Ver las \(String(collection.total))").recipe(.label, color: DS.accent).fixedSize()
                }
                .padding(.horizontal, DS.Space.gutter)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: DS.Space.s2) {
                    ForEach(collection.items.prefix(DS.Collections.stripShown)) { item in
                        if let still = Self.still(item) {
                            // Un capítulo (los especiales de Los Simpson): su imagen y su nombre, no el póster de la serie repetido.
                            TitleNavigationLink(route: RepisaCollectionView.titleRoute(item)) {
                                StillCard(title: item.title, art: still, data: item.year.map { [String($0)] } ?? [], fallback: item.poster)   // no-es-título: el nombre de un capítulo de la colección, no el de la serie
                            }
                            .buttonStyle(.plain)
                        } else {
                            TitleLink(route: RepisaCollectionView.titleRoute(item), detail: item.year.map { Text(verbatim: String($0)) })
                        }
                    }
                }
                .scrollTargetLayout()
                .environment(\.posterCaptions, false)
            }
            .rowEdge(.bleeds)
            .contentMargins(.horizontal, DS.Space.gutter, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .pagingArrows()
            .edgeBump()
        }
        .background {
            if ambient {
                // DS-B: el color de la temporada o el dorado del premio, de arriba hacia el fondo, de orilla a orilla. El fondo
                // sale por fuera de la tira sin moverla: el hueco entre tiras es el mismo con fondo o sin él.
                LinearGradient(colors: [tint.opacity(DS.Collections.ambientTop), tint.opacity(DS.Collections.ambientBottom)],
                               startPoint: .top, endPoint: .bottom)
                    .padding(.vertical, -DS.Collections.ambientBleed)
            }
        }
        .accessibilityIdentifier("weekly-strip-\(collection.id)")
    }
}
