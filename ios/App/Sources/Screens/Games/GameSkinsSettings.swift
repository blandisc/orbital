import OrbitalCore
import OrbitalPiel
import OSLog
import SwiftUI
import UniformTypeIdentifiers

/// Las pieles de los juegos que se juegan dentro (DL-5, TP-A): la estándar del motor y las `.deltaskin` que importes (las
/// mismas de Delta). Se eligen desde la pausa y valen para todos los juegos de esa consola; se guardan en este iPhone.
@MainActor @Observable final class InsideSkinsModel {
    struct Skin: Identifiable, Equatable {
        let file: URL
        let name: String
        var id: URL { file }
    }

    let console: String
    private let open: OrbitalJuegoAbierto
    private(set) var skins: [Skin] = []
    /// El archivo elegido; nil, la estándar.
    private(set) var chosen: String?
    private(set) var problem: LocalizedStringResource?

    init(console: String, open: OrbitalJuegoAbierto) {
        self.console = console
        self.open = open
        chosen = UserDefaults.standard.string(forKey: InsideSkins.choiceKey(console: console))
        reload()
    }

    static func supported(_ open: OrbitalJuegoAbierto) -> Bool {
        open.responds(to: #selector(OrbitalJuegoAbierto.ponerPiel(_:)))
            && InsideEngines.delta?.responds(to: #selector(OrbitalMotorJuego.leerPiel(_:))) == true
    }

    static var base: URL? { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first }

    static func folder(_ console: String) -> URL? { base.map { InsideSkins.folder(base: $0, console: console) } }

    /// Al abrir el juego: la que elegiste para esta consola, si sigue ahí.
    static func applySaved(console: String, to open: OrbitalJuegoAbierto) {
        guard let name = UserDefaults.standard.string(forKey: InsideSkins.choiceKey(console: console)),
              let file = folder(console)?.appendingPathComponent(name),
              FileManager.default.fileExists(atPath: file.path) else { return }
        _ = open.ponerPiel?(file)
    }

    var chosenName: String? { skins.first { $0.file.lastPathComponent == chosen }?.name }

    func choose(_ skin: Skin?) {
        problem = nil
        guard open.ponerPiel?(skin?.file) == true else { problem = "Esta piel no se pudo poner"; return }
        chosen = skin?.file.lastPathComponent
        UserDefaults.standard.set(chosen, forKey: InsideSkins.choiceKey(console: console))
    }

    /// Copia la piel a la carpeta de esta consola (la misma otra vez la reemplaza) y la pone.
    func importSkin(from picked: URL) {
        problem = nil
        let scoped = picked.startAccessingSecurityScopedResource()
        defer { if scoped { picked.stopAccessingSecurityScopedResource() } }
        guard let info = InsideEngines.delta?.leerPiel?(picked), info.count == 3 else { problem = "Este archivo no es una piel de Delta"; return }
        guard InsideSkins.fits(skinConsoleOfFile: info[2], console: console) else { problem = "Esta piel es de otra consola"; return }
        guard let folder = Self.folder(console) else { return }
        let target = folder.appendingPathComponent(InsideSkins.fileName(identifier: info[1]))
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: target.path) { try FileManager.default.removeItem(at: target) }
            try FileManager.default.copyItem(at: picked, to: target)
        } catch {
            Self.log.error("Pieles: no se copió (\(error.localizedDescription, privacy: .public))")
            problem = "No se pudo guardar la piel"
            return
        }
        reload()
        choose(skins.first { $0.file == target })
    }

    func remove(_ skin: Skin) {
        if chosen == skin.file.lastPathComponent { choose(nil) }
        do { try FileManager.default.removeItem(at: skin.file) } catch {
            Self.log.error("Pieles: no se borró (\(error.localizedDescription, privacy: .public))")
        }
        reload()
    }

    // MARK: Acomodar botones (JC2-A)

    /// El archivo de los botones que acomodaste en esta consola (uno solo: acomodar otra vez lo reemplaza).
    static let arrangedFile = "orbital-tuya." + InsideSkins.fileExtension

    /// La piel de donde se acomoda: la que tienes puesta, o la de Orbital.
    var arrangeSource: URL? {
        if let chosen, let file = Self.folder(console)?.appendingPathComponent(chosen), FileManager.default.fileExists(atPath: file.path) { return file }
        return InsideEngines.standardSkin(console: console)
    }

    var hasArranged: Bool { chosen == Self.arrangedFile && skins.contains { $0.file.lastPathComponent == Self.arrangedFile } }

    /// Guarda la postura acomodada como tu piel y la pone. El texto de vuelta, si no se pudo.
    func saveArranged(_ postura: PielAcomodada.Postura) async -> LocalizedStringResource? {
        guard let source = arrangeSource, let folder = Self.folder(console) else { return "No encontré la piel de esta consola" }
        let target = folder.appendingPathComponent(Self.arrangedFile)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            // Solo la piel de Orbital (o la tuya, que sale de ella) se dibuja desde la estándar; una importada, desde sí misma.
            let fromOrbital = chosen == nil || hasArranged
            let dibujo = fromOrbital ? InsideEngines.drawingSkin(console: console) : nil
            let console = console
            // Descomprimir, redibujar y volver a comprimir tarda: fuera de la pantalla, que mientras muestra «Guardando» (antes
            // se congelaba sin decir nada; 11 dic 2026).
            try await Self.guardarFuera(origen: source, dibujo: dibujo, postura: postura, en: target, consola: console)
        } catch let falla as PielAcomodada.Falla {
            return Self.text(falla)
        } catch {
            Self.log.error("Acomodar: no se guardó (\(error.localizedDescription, privacy: .public))")
            return "No se pudo guardar"
        }
        reload()
        choose(skins.first { $0.file == target })
        return problem
    }

    /// Fuera del hilo principal (`@concurrent`: sin tarea suelta que nadie cancela).
    @concurrent nonisolated private static func guardarFuera(origen: URL, dibujo: URL?, postura: PielAcomodada.Postura, en salida: URL,
                                                             consola: String) async throws {
        try PielAcomodada.guardar(origen: origen, dibujo: dibujo, postura: postura, en: salida, nombre: "Tuya",
                                  identificador: "mx.iracheta.orbital.piel.tuya.\(consola)")
    }

    /// Regresa los botones a como venían: quita tu piel acomodada y pone la de Orbital.
    func resetArranged() {
        if let mine = skins.first(where: { $0.file.lastPathComponent == Self.arrangedFile }) { remove(mine) }
    }

    static func text(_ falla: PielAcomodada.Falla) -> LocalizedStringResource {
        switch falla {
        case .encima(let nombres): "\(nombres) quedaron encimados"
        case .fuera(let nombre): "\(nombre) quedó fuera de la pantalla"
        case .sobreJuego(let nombre): "\(nombre) tapa el juego"
        case .noCabe: "Ahí no cabe: el botón Orbital no tendría lugar"
        case .noEsPiel, .sinPostura: "Esta piel no se puede acomodar"
        }
    }

    private func reload() {
        guard let folder = Self.folder(console) else { return }
        let files: [URL]
        do { files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) } catch { files = [] }  // sin carpeta: ninguna importada
        skins = InsideSkins.skins(in: files).map { file in
            Skin(file: file, name: InsideEngines.delta?.leerPiel?(file)?.first ?? file.deletingPathExtension().lastPathComponent)
        }
    }

    private static let log = Logger(subsystem: "mx.iracheta.orbital", category: "juegos")
}

struct GameSkinsSettings: View {
    @Bindable var model: InsideSkinsModel
    @Environment(\.dismiss) private var dismiss
    @State private var importing = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    row(Text(verbatim: "Orbital"), selected: model.chosen == nil) { model.choose(nil) }
                    ForEach(model.skins) { skin in
                        row(Text(verbatim: skin.name), selected: model.chosen == skin.file.lastPathComponent) { model.choose(skin) }
                            .swipeActions { Button("Quitar", role: .destructive) { model.remove(skin) }.tint(DS.danger) }
                    }
                } footer: {
                    if let problem = model.problem { Text(problem).foregroundStyle(DS.danger) } else {
                        Text("Vale para todos los juegos de esta consola. Si una piel no trae acomodo para acostado o el Duo abierto, ahí se ve la estándar.")
                    }
                }
                Section {
                    Button { importing = true } label: { Label("Importar una piel", systemImage: "square.and.arrow.down") }
                } footer: {
                    Text("Las pieles .deltaskin son las mismas de Delta: bájalas a Archivos y elígelas aquí.")
                }
            }
            .tint(DS.accent)
            .scrollContentBackground(.hidden).background(Backdrop())
            .dsInlineTitle("Piel")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } } }
            .fileImporter(isPresented: $importing, allowedContentTypes: Self.types) { result in
                if case .success(let url) = result { model.importSkin(from: url) }
            }
        }
    }

    /// `.deltaskin` no está registrado en el sistema: se aceptan también los zip y cualquier archivo, y el motor decide.
    private static let types: [UTType] = [UTType(filenameExtension: InsideSkins.fileExtension), .zip, .data].compactMap { $0 }

    private func row(_ title: Text, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                title.foregroundStyle(DS.text)
                Spacer(minLength: 0)
                if selected { Image(systemName: "checkmark").foregroundStyle(DS.accent) }
            }
        }
    }
}
