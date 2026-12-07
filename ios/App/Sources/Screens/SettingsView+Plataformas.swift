import SwiftUI
import OrbitalCore
import OrbitalModels

/// Ajustes › Cuentas › Tus plataformas (FR-5 A, Fernando, 6 dic 2026; la TV en la rama `claude/tv-plataformas`): las que pagas,
/// con su logo; tocar una la marca o la desmarca, y «Quitar todas» al final. Para ti te sugiere primero lo que puedes ver en
/// ellas. Con TV, la TV manda (GET/PUT `/api/foryou/platforms`); sin TV, se guardan en el iPhone (las mismas de la guía).
extension SettingsView {
    /// El renglón de Cuentas, debajo de Trakt.
    @ViewBuilder var platformsSection: some View {
        let model = env.platforms.model
        let _ = model.track()   // el valor del renglón cambia al volver de la página
        Section {
            PaneLink(Text("Tus plataformas")) { PlatformsSettings() } label: {
                SettingsRow(title: "Tus plataformas", symbol: "play.tv", tint: DS.ListTint.trend, value: platformsValue(model))
            }
            .accessibilityIdentifier("settings-platforms")
        } footer: { Text("Para ti te sugiere primero lo que puedes ver en ellas; lo demás no desaparece. Sin ninguna marcada, todo sigue igual.") }
        .listRowBackground(DS.surface)
        .task { await model.load() }
    }

    /// «Netflix, HBO Max», «3 marcadas» o «Ninguna».
    private func platformsValue(_ model: PlatformsModel) -> Text {
        let names = model.choices.filter { model.chosen.contains($0.brand) }.map(\.name)
        if names.isEmpty { return Text("Ninguna") }
        return names.count <= 2 ? Text(verbatim: names.joined(separator: ", ")) : Text("\(names.count) marcadas")
    }
}

/// La página: una por renglón con su logo y su palomita.
struct PlatformsSettings: View {
    @Environment(AppEnvironment.self) private var env
    @State private var taps = 0

    var body: some View {
        let model = env.platforms.model
        let _ = model.track()
        Form {
            Section {
                // La palomita viaja en los datos del `ForEach` (marca + prendida), no se lee del modelo dentro de la fila: la
                // lista de un `Form` no vuelve a armar una fila si sus datos son los mismos, y la palomita salía un toque
                // atrasada (tocabas Paramount+ y se pintaba la anterior; 7 dic 2026). `DesignRulesTests.testMarkedListsUseOneCheck`.
                ForEach(model.choices.map { MarkedChoice(choice: $0, on: model.chosen.contains($0.brand)) }, id: \.choice.brand) { row in
                    let choice = row.choice, on = row.on
                    Button { taps += 1; change { await model.toggle(choice.brand) } } label: {
                        SettingsRow(title: LocalizedStringKey(choice.name), symbol: "play.tv", tint: DS.ListTint.trend,
                                    linked: false,
                                    logo: choice.logo, check: on)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("platform-\(choice.brand)")
                }
            } footer: { Text("Para ti te sugiere primero lo que puedes ver en ellas; lo demás no desaparece. Sin ninguna marcada, todo sigue igual.") }
            .listRowBackground(DS.surface)
            if model.problem {
                Section { DSNotice(text: "No pude guardarlas en tu Orbital. Quedan como estaban.", tone: .error) }
                    .listRowBackground(DS.surface)
            }
            if !model.chosen.isEmpty {
                Section {
                    Button("Quitar todas", role: .destructive) { change { await model.clear() } }
                        .accessibilityIdentifier("platforms-clear")
                }
                .listRowBackground(DS.surface)
            }
        }
        .scrollContentBackground(.hidden).background(Backdrop())
        .dsInlineTitle("Tus plataformas")
        .dsFeedback(.selection, trigger: taps)
        .task { await model.load() }
    }

    /// Una fila con su palomita: lo que la lista compara para saber si la vuelve a pintar.
    private struct MarkedChoice: Equatable { let choice: OrbitalRemote.Platforms.Choice; let on: Bool }

    /// Guarda y vuelve a acomodar Para ti con las nuevas (como `foryou-changed` en la TV).
    private func change(_ save: @escaping () async -> Void) {
        Task { await save(); await env.paraTi.model.load() }
    }
}
