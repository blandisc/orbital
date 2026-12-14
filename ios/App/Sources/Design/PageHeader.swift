import SwiftUI

/// El encabezado de una página de colección (PP-A, Fernando, 3 dic 2026: «Vamos con PPA»; «puros componentes reutilizables»):
/// un emblema, un título, una línea de datos y, si hace falta, un botón. Lo usan una consola de Juegos, un premio, una temporada
/// o un género de Colecciones, una lista de la repisa y los rankings de una plataforma. Lo que cambia es una opción: el emblema
/// (la foto de la consola, la estatuilla, el logo, las portadas encimadas), los datos y el botón.
///
/// - `row`: el emblema a la izquierda y el texto a su lado (Colecciones, la repisa, los rankings).
/// - `showcase`: la vitrina de una consola (PC-A): el emblema grande a la derecha sobre el color de la consola, que se desvanece
///   en el fondo; el texto abajo. En un lugar ancho (el Duo abierto y acostado) se vuelve franja: el texto a la izquierda y la
///   foto a la derecha, nada sobre el pliegue.
struct DSPageHeader<Emblem: View, Action: View>: View {
    /// `inside`: una lista por dentro (LI-A, `listInside`): el emblema grande arriba, el nombre en letra de título (un nombre
    /// largo, un paso abajo) y el dato legible, en el margen de la pantalla.
    enum Style: Equatable { case row, showcase(Color), inside(long: Bool) }

    var style: Style = .row
    /// Lo que va arriba del título, en chico («Top 10 de Netflix»).
    var eyebrow: Text? = nil
    let title: Text
    /// La línea de datos: «5 juegos · 3 en tu iPhone · 21 h», «10 películas · 4 vistas».
    var detail: Text? = nil
    @ViewBuilder var emblem: Emblem
    @ViewBuilder var action: Action

    var body: some View {
        switch style {
        case .row:
            HStack(alignment: .center, spacing: DS.Space.s4) {
                emblem
                words(titleRecipe: .title)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .inside(let long):
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                if Emblem.self != EmptyView.self {
                    emblem.frame(height: DS.ListInside.emblem, alignment: .bottomLeading).accessibilityHidden(true)
                }
                title.recipe(long ? .title : .display).lineLimit(2).minimumScaleFactor(DS.ListInside.titleMinScale)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("list-inside-title")
                if let detail { detail.recipe(.secondary, color: DS.text).lineLimit(2).fixedSize(horizontal: false, vertical: true) }
                action
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DS.Space.gutter)
            .padding(.top, DS.Space.s2)
        case .showcase(let tint):
            Group {
                if WindowMetrics.column.width > WindowMetrics.column.height {
                    HStack(alignment: .center, spacing: DS.Space.s6) {   // franja: texto a la izquierda, foto a la derecha
                        words(titleRecipe: .display).frame(maxWidth: .infinity, alignment: .leading)
                        emblem.frame(height: DS.PageHeader.showcaseEmblem)
                    }
                } else {
                    VStack(alignment: .leading, spacing: DS.Space.s2) {
                        emblem.frame(maxWidth: .infinity, alignment: .trailing).frame(height: DS.PageHeader.showcaseEmblem)
                        words(titleRecipe: .display)
                    }
                }
            }
            .padding(DS.Space.s4)
            .background {
                LinearGradient(colors: [tint.opacity(DS.PageHeader.showcaseTint), .clear], startPoint: .top, endPoint: .bottom)
                    .clipShape(.rect(cornerRadius: DS.Radius.xl, style: .continuous))
                    .accessibilityHidden(true)
            }
        }
    }

    private func words(titleRecipe: DS.TextRecipe) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            if let eyebrow { eyebrow.recipe(.footnote, color: DS.textMuted).lineLimit(1) }
            title.recipe(titleRecipe).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let detail { detail.recipe(.footnote, color: DS.textMuted).lineLimit(2).fixedSize(horizontal: false, vertical: true) }
            action
        }
    }
}

extension DSPageHeader where Action == EmptyView {
    init(style: Style = .row, eyebrow: Text? = nil, title: Text, detail: Text? = nil, @ViewBuilder emblem: () -> Emblem) {
        self.init(style: style, eyebrow: eyebrow, title: title, detail: detail, emblem: emblem, action: { EmptyView() })
    }
}
