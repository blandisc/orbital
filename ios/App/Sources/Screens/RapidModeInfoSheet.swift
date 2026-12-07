import SwiftUI

/// La hoja de la ⓘ de Ajustes › Juegos › Modo rápido: qué es, qué necesita, qué dice cada estado y cómo comprobar que
/// funciona. Texto corto y sin jerga; un símbolo por renglón.
struct RapidModeInfoSheet: View {
    private struct Item: Identifiable {
        let symbol: String, heading: LocalizedStringKey, detail: LocalizedStringKey, tint: Color
        var id: String { symbol + "\(detail)" }
    }

    private static let needs: [Item] = [
        Item(symbol: "number.circle", heading: "Emparejar una vez con un PIN", detail: "Sin StikDebug. Solo la primera vez.", tint: DS.accent),
        Item(symbol: "lock.shield", heading: "Una VPN local que Orbital prende sola", detail: "Solo unos segundos al tocar «Jugar»; la primera vez iOS te pide permiso. Mientras, Tailscale se apaga.", tint: DS.accent),
        Item(symbol: "wifi", heading: "Estar en wifi", detail: "Sin wifi, los juegos se abren con StikDebug, como antes.", tint: DS.accent),
    ]

    private static let states: [Item] = [
        Item(symbol: "checkmark.circle", heading: "Listo", detail: "Todo está en orden: «Jugar» abre el juego directo.", tint: DS.accent),
        Item(symbol: "number.circle", heading: "Falta emparejar", detail: "Toca «Emparejar con PIN» y sigue los pasos.", tint: DS.warning),
        Item(symbol: "lock.shield", heading: "Falta la VPN", detail: "Préndela en StikDebug y regresa.", tint: DS.warning),
        Item(symbol: "wifi.slash", heading: "Falta wifi", detail: "Conéctate a una red wifi.", tint: DS.warning),
    ]

    var body: some View {
        ScrollView {
            DSSheet(title: Text("Modo rápido"), subtitle: Text("Qué hace y qué necesita"), spacing: DS.Layout.titleToContent) {
                intro
                group("Qué necesita", Self.needs)
                group("Qué dice cada estado", Self.states)
                group("Cómo saber que funciona", [Item(symbol: "play.circle", heading: "Abre un juego de Xbox o GameCube",
                                                         detail: "Desde Orbital: debe arrancar directo, sin abrir StikDebug.", tint: DS.accent)])
            }
            .padding(DS.Space.s6)
        }
        .background(DS.bg)
        .fittedSheet()
        .presentationDragIndicator(.visible)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rapid-mode-info")
    }

    private var intro: some View {
        HStack(alignment: .top, spacing: DS.Space.s2) {
            Image(systemName: "bolt.fill").font(DS.TextRecipe.cardTitle.font).foregroundStyle(DS.accent).frame(width: DS.Size.touchTarget)
            Text("Los juegos de Xbox, GameCube y PS4 abren más rápido y sin saltar a StikDebug, porque Orbital prende por sí mismo el «modo rápido» del iPhone.")
                .recipe(.body, color: DS.text)
        }
    }

    private func group(_ title: LocalizedStringKey, _ items: [Item]) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            Text(title).recipe(.label, color: DS.textMuted)
            ForEach(items) { item in
                HStack(alignment: .top, spacing: DS.Space.s2) {
                    Image(systemName: item.symbol).font(DS.TextRecipe.cardTitle.font).foregroundStyle(item.tint).frame(width: DS.Size.touchTarget)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(item.heading).recipe(.labelLarge, color: DS.text)
                        Text(item.detail).recipe(.footnote)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}
