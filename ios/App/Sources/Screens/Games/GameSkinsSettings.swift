import OrbitalCore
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
        retireArranged(console: console)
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

    // MARK: Sin el editor de botones (Fer, 13 dic 2026: «quitar la pantalla de personalización de posición de los controles»)

    /// La piel que dejaba el editor que ya no existe: si quedó puesta, se quita una vez y vuelve la piel de la que salió (una
    /// importada, `InsideSkins.origin`) o, si salió de la de Orbital, los botones de Orbital acomodados como los de Delta.
    static let retiredArrangedFile = "orbital-tuya." + InsideSkins.fileExtension

    static func retireArranged(console: String) {
        guard let folder = folder(console) else { return }
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for leftover in InsideSkins.leftovers(in: all) { try? FileManager.default.removeItem(at: leftover) }
        let file = folder.appendingPathComponent(retiredArrangedFile)
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        let key = InsideSkins.choiceKey(console: console)
        if UserDefaults.standard.string(forKey: key) == retiredArrangedFile {
            if let origin = InsideSkins.origin(of: file, among: InsideSkins.skins(in: all)) {
                UserDefaults.standard.set(origin.lastPathComponent, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        do { try FileManager.default.removeItem(at: file) } catch {
            log.error("Pieles: no se quitó la acomodada (\(error.localizedDescription, privacy: .public))")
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
