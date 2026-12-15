import OrbitalCore
import SwiftUI

// MO-B · DL-3: tus momentos de un juego (sale de GamePause.swift con la revisión de PV-A, 14 dic 2026): la foto de cada uno,
// el botón que vuelve a él y «Todos», la colección. La pausa (`GameMomentStrip`) los usa; «Todos» es una hoja aparte.

/// Un momento guardado (DL-3, MO-B): su foto y cuándo se tomó.
struct GameMoment: Identifiable {
    let id: URL
    let photo: Image?
    let date: Date
}

/// «Todos»: la colección de un juego (hasta 12), la más nueva primero, con su fecha; «Guardar ahora» al final si cabe.
struct GameMomentsGallery: View {
    let title: String
    let moments: [GameMoment]
    let open: (GameMoment) -> Void
    let delete: (GameMoment) -> Void
    let save: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            DSSheet(title: Text("Tus momentos"),
                    subtitle: Text("\(title) · \(moments.count) de \(InsideStates.keep)")) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: DS.Games.momentMin), spacing: DS.Space.s2, alignment: .top)],
                          alignment: .leading, spacing: DS.Space.s4) {
                    ForEach(moments) { moment in GameMomentButton(moment: moment, open: open, delete: delete) }
                    Button(action: save) {
                        VStack(alignment: .leading, spacing: DS.Space.s1) {
                            GameMomentPhoto(photo: nil, saveSlot: true)
                            Text("Guardar ahora").recipe(.caption, color: DS.textMuted).momentCaption(big: typeSize.isAccessibilitySize)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .dsSheetContent(bottom: false)   // el aire de abajo lo pone fittedScrollSheet
        }
        .scrollBounceBehavior(.basedOnSize)
        .fittedScrollSheet()
        .preferredColorScheme(.dark)   // vidrio oscuro siempre, como la pausa de la que sale (MO-B)
    }
}

/// Una foto de un momento que se toca (volver) o se mantiene (volver o borrar).
struct GameMomentButton: View {
    let moment: GameMoment
    let open: (GameMoment) -> Void
    let delete: (GameMoment) -> Void
    /// Con cuándo fue debajo; sin él cuando quien lo usa lo pone al lado de otra cosa (acostado, junto a «Todos»).
    var caption = true
    @State private var confirming = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button { open(moment) } label: {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                GameMomentPhoto(photo: moment.photo)
                if caption {
                    Text(moment.date, format: .relative(presentation: .named, unitsStyle: .abbreviated))
                        .recipe(.caption, color: DS.textMuted).momentCaption(big: typeSize.isAccessibilitySize)   // acostado, la celda es angosta
                }
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .contextMenu {
            Button("Volver aquí", systemImage: "arrow.uturn.backward") { open(moment) }
            Button("Borrar", systemImage: "trash", role: .destructive) { confirming = true }
        }
        // Aquí y no en la pantalla: desde «Todos» (una hoja encima) el aviso de la pantalla no salía.
        .confirmationDialog("¿Borrar este momento?", isPresented: $confirming, titleVisibility: .visible) { // ds-exception: sí/no corto y destructivo
            Button("Borrar", role: .destructive) { delete(moment) }
            Button("Conservarlo", role: .cancel) {}
        }
        .accessibilityLabel(Text("Momento de \(moment.date.formatted(.relative(presentation: .named)))"))
        .accessibilityHint(Text("Vuelve a este momento"))
        .accessibilityAction(named: Text("Borrar")) { confirming = true }
    }
}

/// La foto (3:2) o, sin foto, el hueco punteado de «guarda uno». Con su orilla fina (`DS.hairline`): con un juego oscuro la
/// foto no se pierde en el fondo (revisión de PV-A, 14 dic 2026).
struct GameMomentPhoto: View {
    let photo: Image?
    /// El lugar para guardar uno nuevo (solo en «Todos»): punteado y con el ícono de guardar. Un momento sin foto no lo es:
    /// se ve quieto, con el ícono del juego (revisión del 14 dic 2026: el punteado se leía como «agrega aquí»).
    var saveSlot = false
    /// Dentro de la cápsula de la pausa: redonda como ella (concéntrica).
    var round = false

    var body: some View {
        let card = RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
        let shape = round ? AnyShape(Capsule()) : AnyShape(card)
        Group {
            if let photo {
                photo.resizable().scaledToFill()
            } else if saveSlot {
                Image(systemName: DS.Symbol.saveState).font(DS.TextRecipe.cardTitle.font).foregroundStyle(DS.text)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(card.strokeBorder(DS.textFaint, style: StrokeStyle(lineWidth: DS.Stroke.selected, dash: [DS.Space.s1])))
            } else {
                Image(systemName: DS.Symbol.missingGame).font(DS.TextRecipe.cardTitle.font).foregroundStyle(DS.textMuted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(DS.fill)
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(DS.Games.momentAspect, contentMode: .fit)
        .clipShape(shape)
        .overlay {
            if round { Capsule().strokeBorder(DS.hairline, lineWidth: DS.Stroke.hairline) }
            else if !saveSlot { card.strokeBorder(DS.hairline, lineWidth: DS.Stroke.hairline) }
        }
        .accessibilityHidden(true)
    }
}

private extension View {
    /// Lo que va debajo de una foto de momento (cuándo fue, «Guardar ahora»): en su celda angosta, un renglón que se achica;
    /// con letra muy grande, hasta dos y más achicado, nunca más chico que con la letra normal (en «Tus momentos» quedaba
    /// «hace…» y «Guard…», 15 dic 2026).
    func momentCaption(big: Bool) -> some View {
        lineLimit(big ? 2 : 1).minimumScaleFactor(big ? DS.Games.pauseNameShrink : DS.Size.statScale).fixedSize(horizontal: false, vertical: true)
    }
}
