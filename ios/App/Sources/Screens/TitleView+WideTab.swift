import SwiftUI
import OrbitalCore
import OrbitalModels

/// Las pestañas bajo el arte de la ficha en el iPad y la Mac (FE1/FE2-B, como la TV).
enum WideTab: Hashable {
    case episodes, cast, similar, details

    var title: Text {
        switch self {
        case .episodes: Text("Episodios")
        case .cast: Text("Reparto y equipo")   // PA7-A: el mismo nombre que el iPhone y la TV
        case .similar: Text("Más como esto")
        case .details: Text("Detalles")
        }
    }

    var symbol: String {
        switch self {
        case .episodes: "list.and.film"
        case .cast: "person.2"
        case .similar: "square.stack"
        case .details: "info.circle"
        }
    }

    /// Solo las que tienen algo: Episodios en las series, Reparto y equipo y Más como esto si TMDB los trae; Detalles siempre.
    static func available(series: Bool, extras: TitleExtras?) -> [WideTab] {
        var tabs: [WideTab] = series ? [.episodes] : []
        if let extras, !(extras.crew + extras.cast).isEmpty { tabs.append(.cast) }
        if let extras, extras.collection != nil || !extras.recommendations.isEmpty { tabs.append(.similar) }
        return tabs + [.details]
    }
}

extension VerticalAlignment {
    private enum BandAnchor: AlignmentID { static func defaultValue(in d: ViewDimensions) -> CGFloat { d[.top] } }
    /// M2: la sinopsis de la banda se alinea con la orilla de arriba de «Ver».
    static let bandAnchor = VerticalAlignment(BandAnchor.self)
}

extension TitleView {
    /// DU2-B: el iPhone Duo abierto y acostado (951 pt, más angosto que `bandFrom`) también lleva la banda, partida por el
    /// pliegue: lo que se hace a la izquierda (hasta antes del pliegue), la sinopsis a la derecha (desde después). Con letra
    /// de accesibilidad, la columna de siempre. Solo si la ficha ocupa todo el ancho: con el control de la TV en la mitad
    /// derecha (DU4-A), la ficha vive en la izquierda y lleva la columna de siempre.
    /// El Duo abierto de pie (y a medio abrir, sobre la mesa) lleva la ficha de una columna del iPhone, no la ancha del iPad (en la
    /// ancha, todo va encima del arte y «Continuar» caía en el pliegue): el arte llena la mitad de arriba y termina antes del pliegue; los
    /// datos, «Ver» y lo demás empiezan en la de abajo, después del pliegue (`duoFoldGap`). Antes «Continuar» caía en el pliegue.
    var duoStand: Bool { WindowMetrics.duoInner && !WindowMetrics.duoBook && !typeSize.isAccessibilitySize }
    /// Lo alto del arte en el Duo de pie: de donde empieza la ficha (`topInset`) hasta el aire antes del pliegue.
    var duoStandHero: CGFloat { WindowMetrics.duoFoldTop - DS.TitleAction.duoFoldAir - topInset }
    var duoBand: Bool { WindowMetrics.duoBook && !typeSize.isAccessibilitySize && viewport.width > WindowMetrics.duoHalf * 1.5 }
}
