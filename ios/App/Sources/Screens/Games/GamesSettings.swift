import OrbitalCore
import OrbitalPartidas
import SwiftUI

/// Ajustes › Juegos (P30): tu mando, cómo viajan tus partidas y cuánto ocupan los juegos. AJ-A (Fernando, 3 dic 2026: «sus
/// ajustes deberían estar dentro de los ajustes»): se abre desde el renglón «Juegos» de Ajustes, no desde la pestaña.
/// PJ2-A (Fernando, 30 nov 2026: «Vamos con tus sugerencias»): solo se ve lo que ya hace algo (Mando y Espacio). Los
/// ajustes de partidas, «quitar en un mes» y los botones en pantalla vuelven cuando funcionen; en la demo se ven para diseñar.
struct GamesSettingsView: View {
    /// Lo que todavía no hace nada: solo en la demo.
    static var showsUnfinished: Bool { Demo.isOn }
    @Environment(GamesCatalog.self) private var catalog
    @State private var pads = GamePads()
    @State private var showsPlay = false   // `-demo-play-settings`: capturas de Ajustes para jugar
    @AppStorage("games.autoSync") private var autoSync = true
    @AppStorage("games.cellular") private var cellular = false
    @AppStorage("games.autoRemove") private var autoRemove = false

    var body: some View {
        Form {
            SwitchSigningSection()
            Section {
                LabeledContent {
                    (pads.connected ? Text(verbatim: pads.name ?? "") : Text("Ninguno")).foregroundStyle(DS.textMuted)
                } label: { Label("Mando", systemImage: "gamecontroller") }
                NavigationLink { GamePlaySettings() } label: { Label("Ajustes para jugar", systemImage: "circle.grid.cross") }
            } header: { Text("Cómo juegas") } footer: {
                Text("Botones, sonido e idioma valen para todas tus consolas.")
            }
            RapidModeSection()
            if Self.showsUnfinished { Section {
                Toggle("Llevar y traer tus partidas", isOn: $autoSync)
                Toggle("También con datos del celular", isOn: $cellular).disabled(!autoSync)
            } header: { Text("Tus partidas") } footer: {
                Text("Al abrir un juego se trae la de la TV y al salir se manda. Se guardan las últimas 10 de cada juego.")
            } }
            Section {
                NavigationLink { GamesOnPhoneView() } label: {
                    LabeledContent("En tu iPhone") { Text(totalText).foregroundStyle(DS.textMuted) }
                }
                if Self.showsUnfinished { Toggle("Quitar los que no juegas en un mes", isOn: $autoRemove) }
            } header: { Text("Espacio") } footer: {
                Text("Quitar un juego del iPhone no toca tus partidas: siguen en la TV.")
            }
        }
        .navigationDestination(isPresented: $showsPlay) { GamePlaySettings() }
        .task { if Demo.isOn, Demo.has("-demo-play-settings") { showsPlay = true } }
        .tint(DS.accent)
        .scrollContentBackground(.hidden).background(Backdrop())
        .dsInlineTitle("Juegos")
        .readableListWidth()
    }

    private var totalText: String { Self.total(catalog) }

    /// Lo que ocupan tus juegos en el iPhone (también es el dato del renglón «Juegos» de Ajustes).
    static func total(_ catalog: GamesCatalog) -> String {
        let bytes = Int64(catalog.onPhone.reduce(0) { $0 + $1.gigabytes } * 1_000_000_000)
        return bytes.formatted(.byteCount(style: .file))
    }
}

/// 2e (14 dic 2026): las apps de Switch que arma tu Mac van firmadas con un certificado que vence el 13 jun 2027. Un mes antes
/// se avisa aquí (`SwitchSigning`); `-demo-switch-signing` lo enseña en la muestra.
private struct SwitchSigningSection: View {
    /// La muestra solo en DEBUG: la app de verdad no lee banderas `-demo-*`.
    private static var demo: Bool {
        #if DEBUG
        Demo.has("-demo-switch-signing")
        #else
        false
        #endif
    }

    var body: some View {
        let demo = Self.demo
        let now = demo ? SwitchSigning.expires.addingTimeInterval(-7 * 86_400) : Date.now
        // Solo con algún juego que tu Mac te armó; si el último ya se armó después de que venciera, ya va firmado de nuevo.
        if let notice = SwitchSigning.notice(now: now, builtByMac: demo || !MacPrepared.ids.isEmpty,
                                             lastBuilt: demo ? nil : MacPrepared.lastBuilt) {
            let day = SwitchSigning.expires.formatted(.dateTime.day().month(.abbreviated).year())
            Section {
                Label {
                    switch notice {
                    case .soon: Text("Tus juegos de Switch dejarán de abrir el \(day): vuelve a firmarlos")
                    case .expired: Text("Tus juegos de Switch ya no abren: vuelve a firmarlos")
                    }
                } icon: { Image(systemName: "exclamationmark.triangle").foregroundStyle(DS.warning) }
                .accessibilityIdentifier("switch-signing")
            } footer: {
                Text("En tu Mac, renueva el certificado de Apple en Xcode y vuelve a pedirle cada juego.")
            }
        }
    }
}

/// En tu iPhone (P31): cada juego que bajaste, cuánto ocupa y cuándo lo jugaste; deslizar para quitarlo.
struct GamesOnPhoneView: View {
    @Environment(GamesCatalog.self) private var catalog
    @State private var removing: GameItem?

    var body: some View {
        List {
            Section {
                ForEach(catalog.onPhone.sorted { $0.gigabytes > $1.gigabytes }) { game in
                    LabeledContent {
                        Text(game.sizeText).foregroundStyle(DS.textMuted)
                    } label: {
                        VStack(alignment: .leading, spacing: DS.Space.s1) {
                            Text(game.title).foregroundStyle(DS.text)
                            Text("\(Text(game.console.dataName)) · \(game.lastPlayedText)").recipe(.caption, color: DS.textMuted)
                        }
                    }
                    .swipeActions {
                        if catalog.removable(game) {   // lo copiado a mano no lo quita Orbital: la misma condición que la ficha
                            Button("Quitar", systemImage: "trash", role: .destructive) { removing = game }.tint(DS.danger)   // pregunta antes, como la ficha
                        }
                    }
                }
            } footer: { Text("Tus partidas se quedan en la TV aunque quites el juego.") }
        }
        .dsConfirm(Text(verbatim: removing.map { "¿Quitar \($0.title) del iPhone?" } ?? ""), item: $removing) { game in
            Button("Quitar del iPhone", role: .destructive) { catalog.perform(.quitar, game.id) }
            Button("Dejarlo", role: .cancel) {}
        } message: { game in
            Text("Liberas \(game.sizeText). Tu partida se queda en la TV; para volver a jugar aquí hay que bajarlo otra vez.")
        }
        .tint(DS.accent)
        .scrollContentBackground(.hidden).background(Backdrop())
        .dsInlineTitle("En tu iPhone")
        .readableListWidth()
    }
}

/// Ajustes para jugar (UJ-3, Fernando, 3 dic 2026; antes «Al jugar»): botones en pantalla, vibración, sonido e idioma, una sola vez para todas tus consolas.
/// Se guardan en la carpeta que Orbital comparte con las apps de consola (`AjustesDeJuego`): las de cada consola los leen al
/// abrir un juego y los juegos dentro de Orbital, al empezar.
struct GamePlaySettings: View {
    @State private var settings = AjustesDeJuego.leer()
    @State private var saveFailed = false

    var body: some View {
        Form {
            Section {
                DSGamePadPreview(opacity: settings.opacidad, visible: settings.botones, vibrates: settings.vibracion)
                    .listRowInsets(EdgeInsets(top: DS.Space.s2, leading: DS.Space.s2, bottom: DS.Space.s4, trailing: DS.Space.s2))
                    .listRowBackground(Color.clear)
                Toggle("Botones en pantalla", isOn: $settings.botones)
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    Text("Qué tanto se ven")
                    Slider(value: $settings.opacidad, in: DS.Games.padOpacityRange) {
                        Text("Qué tanto se ven")
                    } minimumValueLabel: { Image(systemName: "circle.dotted") } maximumValueLabel: { Image(systemName: "circle.fill") }
                }
                .disabled(!settings.botones)
                Toggle("Vibrar al tocarlos", isOn: $settings.vibracion).disabled(!settings.botones)
            } header: { Text("Botones") } footer: {
                Text("Con un mando conectado se esconden solos. «Qué tanto se ven» cuenta acostado, sobre el juego: de pie van enteros sobre el color de la consola.")
            }
            Section {
                Toggle("Sonido del juego", isOn: $settings.sonido)
                Picker("Idioma de los juegos", selection: $settings.idioma) {
                    Text(verbatim: "Español").tag("es")
                    Text(verbatim: "English").tag("en")
                }
            } footer: {
                Text("El idioma cambia en los juegos que dejan elegirlo en su consola.")
            }
            if saveFailed {
                Section { Label("No se pudo guardar. Vuelve a intentarlo.", systemImage: "exclamationmark.triangle") }
            }
        }
        .tint(DS.accent)
        .scrollContentBackground(.hidden).background(Backdrop())
        .dsInlineTitle("Ajustes para jugar")
        .readableListWidth()
        .onChange(of: settings) { _, new in
            do { try new.guardar(); saveFailed = false } catch { saveFailed = true }
        }
    }
}
