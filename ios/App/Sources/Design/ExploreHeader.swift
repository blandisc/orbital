import SwiftUI
import OrbitalCore

extension DS.ExploreCover {
    static let brandHeight: CGFloat = 168
    static let sceneHeight: CGFloat = 182
    static let dateHeight: CGFloat = 136
    static let sceneWidth: CGFloat = 0.76
    static let clearText: CGFloat = 0.28
    static let clearScene: CGFloat = 0.84
    static let edgeLight: Double = 0.76
    static let posterOffset: Double = 0.24
}

/// La marca manda en plataformas y estudios. El paisaje abre una época o una selección.
/// El tercer caso, género, reserva la escena para el primer puesto que pasa el filtro.
enum ExploreHeaderRecipe {
    case brand, landscape, year, ranking

    var height: CGFloat {
        switch self {
        case .brand: DS.ExploreCover.brandHeight
        case .landscape: DS.ExploreCover.sceneHeight
        case .year: DS.ExploreCover.dateHeight
        case .ranking: DS.ExploreCover.height
        }
    }
}

extension View {
    func exploreHeader(_ recipe: ExploreHeaderRecipe, film: Suggestion?) -> some View {
        modifier(ExploreHeaderArt(recipe: recipe, film: film))
    }
}

private struct ExploreHeaderArt: ViewModifier {
    let recipe: ExploreHeaderRecipe
    let film: Suggestion?
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.colorScheme) private var scheme
    typealias Style = DS.ExploreCover

    func body(content: Content) -> some View {
        content
            .padding(.vertical, DS.Space.s4)
            .frame(maxWidth: .infinity, minHeight: type.isAccessibilitySize ? nil : recipe.height, alignment: .bottomLeading)
            .background {
                if let film, recipe != .ranking, !type.isAccessibilitySize {
                    GeometryReader { box in
                        let width = box.size.width * Style.sceneWidth
                        PosterView(url: film.wide.isEmpty ? film.poster : film.wide, title: "", aspect: nil,
                                   bleed: true, maxPoints: DS.ListInside.artPoints, fallback: film.poster)
                            .frame(width: width, height: box.size.height)
                            .mask(side)
                            .mask(foot)
                            .opacity(scheme == .dark ? 1 : Style.edgeLight)
                            .frame(width: box.size.width, alignment: .trailing)
                            .id(film.imdb)
                            .transition(.opacity)
                    }
                    .animation(DS.Motion.tint(still), value: film.imdb)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
                }
            }
    }

    private var side: LinearGradient {
        LinearGradient(stops: [.init(color: .clear, location: 0),
                               .init(color: .black, location: recipe == .brand ? Style.clearScene : Style.posterFade)],
                       startPoint: .leading, endPoint: .trailing)
    }

    private var foot: LinearGradient {
        LinearGradient(stops: [.init(color: .clear, location: 0),
                               .init(color: .black, location: Style.clearText),
                               .init(color: .black, location: Style.posterFade),
                               .init(color: .clear, location: 1)],
                       startPoint: .top, endPoint: .bottom)
    }
}
