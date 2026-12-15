import SwiftUI
import OrbitalCore
import OrbitalModels

/// «Esta semana» en Explorar (Fernando, 23 nov 2026, ED-B y ED-C): las listas de `listas/explorar.json` que tocan hoy. Primero
/// los especiales de temporada (los de Halloween y Navidad de Los Simpson, el terror en octubre), luego las listas famosas que
/// rotan cada lunes. Cada tarjeta es como las de Premios (abanico de pósters, nombre y de qué se trata debajo) y abre su
/// colección, la misma pantalla que Criterion o el Top 250. Sin tabla ni copia guardada, la sección no sale.
struct ExploreWeekly: View {
    @Environment(AppEnvironment.self) private var env
    /// OE-A (Fernando, 8 dic 2026): Explorar va Temporada, Para hoy, Descubre, el momento y Colecciones, como
    /// en la TV (que además lleva «Ver todas las listas»; el iPhone ya no, Fer, 14 dic 2026). Cada parte es una de estas: sus entradas de lista (`ListEntry`; la de Navidad en Springfield, su portada
    /// `SeasonCover`, NS-A), con sus películas sin repetir ninguna en la pantalla (`RepisaModel.exploreEntries`).
    let section: RepisaModel.ExploreSection

    var body: some View {
        let model = env.repisa
        let _ = model.track()
        let entries = model.exploreEntries.filter { $0.section == section }
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                switch section {
                // EX-1 (Fer, 15 dic 2026): con su rótulo, como las demás partes; sin él se leía como otra fila de «Lo que se ve hoy».
                case .season: DSChapterHead(label: Text("Esta temporada"), symbol: "calendar.badge.clock")   // no es «Temporadas» de abajo (otro nombre y otro ícono)
                // EX-2 (Fer, 15 dic 2026): «Para hoy» repetía el «hoy» de «Lo que se ve hoy»; sus listas son por ánimo. La salida
                // «Para hoy» del mazo (MazoMatch) no cambia.
                case .today: DSChapterHead(label: Text("Según tu ánimo"), symbol: CollectionSection.weekly.symbol)
                case .discover: DSChapterHead(label: CollectionSection.weekly.title, symbol: CollectionSection.weekly.symbol)
                }
                VStack(alignment: .leading, spacing: DS.Layout.betweenSubsections) {
                    ForEach(entries) { entry in
                        if entry.list.cover == true {
                            SeasonCover(entry: entry, language: env.services.appSettings.uiLanguage, opened: { env.repisa.noteListOpened($0) })
                        } else {
                            ListEntry(entry: entry, language: env.services.appSettings.uiLanguage, opened: { env.repisa.noteListOpened($0) })
                        }
                    }
                }
            }
            // Lo que estuvo en pantalla cansa para el siguiente turno si no lo abres (LR-A).
            .onAppear { model.noteListsShown(entries.map(\.id)) }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("explore-\(String(describing: section))")
        }
    }

    /// LN-A (7 dic 2026): el porqué en turquesa, qué es como título y la fuente como dato gris. Sin porqué (las de temporada),
    /// el nombre y de qué se trata, como antes. EX-5 (Fer, 15 dic 2026): el título lleva la flecha de «Ver todo» (todo el
    /// encabezado abre la lista) y cuántas tiene va en el dato gris; antes, un renglón «Ver la lista completa ›» al pie.
    static func header(_ words: ExploreList.Words?, list: ExploreList?, fallback: String, count: Text? = nil) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let eyebrow = words?.eyebrow, !eyebrow.isEmpty { Text(verbatim: eyebrow).recipe(.eyebrow, color: DS.eyebrow).lineLimit(1).minimumScaleFactor(DS.Size.titleShrink) }
            // Nunca se corta (con letra grande baja a otro renglón): la flecha va al final y sería lo primero que se pierde.
            Text(verbatim: words?.title ?? fallback).withTitleChevron().recipe(.cardTitle, color: DS.text).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
            if let source = list?.source, !source.isEmpty { detail(Text(verbatim: source), count, recipe: .data) }
            else if let about = words?.about, !about.isEmpty { detail(Text(verbatim: about), count, recipe: .footnote) }
            else if let count { count.recipe(.data, color: DS.textMuted).fixedSize(horizontal: false, vertical: true) }
        }
    }

    /// El dato gris y cuántas tiene: en un renglón si caben; si no, la cuenta baja entera a su propio renglón (nunca se corta).
    private static func detail(_ text: Text, _ count: Text?, recipe: DS.TextRecipe) -> some View {
        ViewThatFits(in: .horizontal) {
            Text("\(text)\(Text(verbatim: count == nil ? "" : " · "))\(count ?? Text(verbatim: ""))").recipe(recipe, color: DS.textMuted).lineLimit(1).fixedSize()
            VStack(alignment: .leading, spacing: 0) {
                text.recipe(recipe, color: DS.textMuted).lineLimit(1).minimumScaleFactor(DS.Size.titleShrink)
                if let count { count.recipe(recipe, color: DS.textMuted).fixedSize(horizontal: false, vertical: true) }
            }
        }
    }

    /// «20 películas», «14 capítulos».
    static func count(_ total: Int, episodes: Bool) -> Text {
        episodes ? Text("\(String(total)) capítulos") : Text("\(String(total)) películas")
    }

    /// La imagen de un capítulo («serie:temporada:episodio»), la misma fuente que el resto de los capítulos.
    static func still(_ item: CanonCollection.Item) -> String? {
        let parts = item.imdb.split(separator: ":")
        guard parts.count == 3 else { return nil }
        return "https://episodes.metahub.space/\(parts[0])/\(parts[1])/\(parts[2])/w780.jpg"
    }
}
