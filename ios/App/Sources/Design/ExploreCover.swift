import SwiftUI
import OrbitalCore

extension DS {
    enum ExploreCover {
        static let height: CGFloat = 52
        static let vignette: Double = 0.16
        static let artSaturation: Double = 1
        static let feature: CGFloat = 112
        static let plaque: CGFloat = 128
    }
}

/// Arte contenido en el fondo de Orbital. Los rótulos van fuera de la imagen.
struct DiscoveryArt: View {
    let slug: String
    let size: CGFloat
    var body: some View {
        Image("Discovery/" + slug).resizable().scaledToFit()
            .frame(width: size, height: size)
            .saturation(DS.ExploreCover.artSaturation)
            .accessibilityHidden(true)
    }
}

struct ExploreCover<Art: View>: View {
    let label: Text
    let tint: Color
    var horizontal = false
    @ViewBuilder var art: Art

    var body: some View {
        let layout = horizontal ? AnyLayout(HStackLayout(spacing: DS.Space.s4)) : AnyLayout(VStackLayout(spacing: DS.Space.s4))
        layout {
            art.frame(height: DS.ExploreCover.height).accessibilityHidden(true)
            HStack(spacing: DS.Space.s1) {
                label.recipe(.cardTitle, color: DS.paper).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(DS.TextRecipe.caption.font).foregroundStyle(DS.onArtSecondary)
            }
        }
        .padding(DS.Space.s4)
        .frame(maxWidth: .infinity)
        .background(LinearGradient(colors: [tint.opacity(DS.ExploreCover.vignette), .clear],
                                   startPoint: .top, endPoint: .bottom))
        .background(DS.backdropDeep)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous).strokeBorder(DS.hairline, lineWidth: DS.Stroke.hairline))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .pointerHover(.lift)
    }
}

/// Cada temporada conserva su frase y la fecha que determina el orden.
struct ExploreSeason: View {
    let season: TmdbSeason
    let name: String
    let blurb: String
    let days: Int
    let featured: Bool
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Space.s4))
            : AnyLayout(HStackLayout(spacing: DS.Space.s4))
        layout {
            if !featured { DiscoveryArt(slug: season.slug, size: DS.ExploreCover.height) }
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                if featured { Eyebrow(text: when, reason: true) }
                Text(verbatim: name).recipe(featured ? .title : .cardTitle)
                Text(verbatim: blurb).recipe(.secondary, color: DS.textMuted)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if featured {
                DiscoveryArt(slug: season.slug, size: DS.ExploreCover.feature)
            } else if !type.isAccessibilitySize {
                Image(systemName: "chevron.forward").font(DS.TextRecipe.caption.font).foregroundStyle(DS.textMuted)
            }
        }
        .padding(.vertical, featured ? DS.Space.s6 : DS.Space.s4)
        .padding(.horizontal, featured ? DS.Space.s4 : 0)
        .background {
            if featured {
                let tint = DS.Collections.season(season.slug)
                RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous)
                    .fill(LinearGradient(colors: [DS.surface, tint.opacity(DS.ExploreCover.vignette)], startPoint: .leading, endPoint: .trailing))
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .pointerHover(.lift)
    }

    private var when: Text {
        switch days {
        case 0: Text("La temporada · ahora")
        case 1: Text("La temporada · mañana")
        default: Text("La temporada · en \(days) días")
        }
    }
}

struct ExploreYear: View {
    let year: Int
    let posters: [String]
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: DS.Space.s4) {
            Text(verbatim: String(year)).font(DS.TextRecipe.stat.font).fontDesign(.rounded).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(DS.Size.statScale)
            Spacer(minLength: 0)
            ForEach(Array(posters.prefix(type.isAccessibilitySize ? 1 : DS.Collections.coversPerCard)), id: \.self) { url in
                PosterView(url: url, title: "").frame(width: DS.Collections.stackPoster).accessibilityHidden(true)
            }
            Image(systemName: "chevron.forward").font(DS.TextRecipe.caption.font).foregroundStyle(DS.textMuted)
        }
        .frame(minHeight: DS.Collections.emblem)
        .padding(.vertical, DS.Space.s2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: String(year)))
        .pointerHover(.lift)
    }
}

struct ExploreGenre: View {
    let slug: String
    let name: String

    var body: some View {
        VStack(spacing: DS.Space.s4) {
            DiscoveryArt(slug: slug, size: DS.Collections.emblem)
            Text(verbatim: name).recipe(.cardTitle).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, DS.Space.s6)
        .padding(.horizontal, DS.Space.s2)
        .frame(maxWidth: .infinity)
        .dsCard(.card, translucent: true)
        .accessibilityElement(children: .combine)
        .pointerHover(.lift)
    }
}
