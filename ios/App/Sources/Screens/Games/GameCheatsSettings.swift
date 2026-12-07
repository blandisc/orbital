import OrbitalCore
import OSLog
import SwiftUI

/// Los trucos de un juego que se juega dentro (DL-4, TP-A): se prenden y apagan, se escriben a mano (GB, GBC, GBA y DS) y en
/// el DS también se eligen del catálogo. Se abre desde la pausa; se guardan junto al ROM y no van a la TV.
@MainActor @Observable final class InsideCheatsModel {
    let folder: URL
    let rom: URL
    let console: String
    private let open: OrbitalJuegoAbierto
    private(set) var cheats: [InsideCheats.Cheat]
    private(set) var catalog: [InsideCheats.CatalogCheat] = []
    /// El truco que el juego no aceptó (se queda apagado).
    private(set) var rejected: UUID?

    init(session: InsideSession, open: OrbitalJuegoAbierto) {
        folder = session.rom.deletingLastPathComponent()
        rom = session.rom
        console = session.console
        self.open = open
        cheats = InsideCheats.load(folder: folder)
    }

    var formats: [InsideCheats.Format] { InsideCheats.formats(console: console) }
    var activeCount: Int { cheats.filter(\.on).count }

    /// ¿El motor sabe de trucos? (uno armado antes de DL-4 no; entonces no se ofrecen).
    static func supported(_ open: OrbitalJuegoAbierto) -> Bool {
        open.responds(to: #selector(OrbitalJuegoAbierto.activarTruco(_:formato:)))
    }

    /// Al abrir el juego: los que dejaste prendidos (el motor los pone en cuanto el juego arranca).
    static func applySaved(folder: URL, to open: OrbitalJuegoAbierto) {
        for cheat in InsideCheats.load(folder: folder) where cheat.on {
            _ = open.activarTruco?(cheat.code, formato: cheat.format)
        }
    }

    func set(_ id: UUID, on: Bool) {
        guard let i = cheats.firstIndex(where: { $0.id == id }) else { return }
        rejected = nil
        if on {
            guard open.activarTruco?(cheats[i].code, formato: cheats[i].format) == true else { rejected = id; return }
        } else {
            open.desactivarTruco?(cheats[i].code)
        }
        cheats[i].on = on
        persist()
    }

    /// Agrega y prende un truco. false si el juego no lo acepta (no se guarda).
    func add(name: String, code: String, format: String) -> Bool {
        guard open.activarTruco?(code, formato: format) == true else { return false }
        cheats.append(.init(name: name, code: code, format: format))
        persist()
        return true
    }

    func remove(_ offsets: IndexSet) {
        for i in offsets where cheats[i].on { open.desactivarTruco?(cheats[i].code) }
        cheats.remove(atOffsets: offsets)
        persist()
    }

    func has(_ code: String) -> Bool { cheats.contains { $0.code == code } }

    /// El catálogo del DS, por el SHA-1 del ROM (como Delta). Se lee aparte: un ROM de DS pesa cientos de MB.
    func loadCatalog() async {
        // El contrato del motor es del hilo principal; desde L2/R4 el motor abre el catálogo por partes (sin 23 MB en memoria)
        // y solo la primera vez por versión.
        guard console == "nds", let db = InsideEngines.delta?.catalogoDeTrucos ?? nil else { return }
        catalog = await Self.findCatalog(rom: rom, db: db)
    }

    /// Fuera del hilo principal (nonisolated async): leer un ROM de DS entero tarda.
    nonisolated private static func findCatalog(rom: URL, db: URL) async -> [InsideCheats.CatalogCheat] {
        guard let sha = InsideCheats.sha1(of: rom) else { return [] }
        return InsideCheats.catalog(sha1: sha, db: db)
    }

    private func persist() {
        do { try InsideCheats.save(cheats, folder: folder) } catch {
            Self.log.error("Trucos: no se guardaron (\(error.localizedDescription, privacy: .public))")
        }
    }

    private static let log = Logger(subsystem: "mx.iracheta.orbital", category: "juegos")
}

struct GameCheatsSettings: View {
    @Bindable var model: InsideCheatsModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if model.cheats.isEmpty {
                        Text("Todavía no tienes trucos en este juego.").foregroundStyle(DS.textMuted)
                    }
                    ForEach(model.cheats) { cheat in
                        Toggle(isOn: Binding(get: { cheat.on }, set: { model.set(cheat.id, on: $0) })) {
                            VStack(alignment: .leading, spacing: DS.Space.s1) {
                                Text(verbatim: cheat.name)
                                Text(verbatim: cheat.code).recipe(.data).foregroundStyle(DS.textMuted).lineLimit(2)
                                if model.rejected == cheat.id {
                                    Text("El juego no aceptó este código").recipe(.footnote).foregroundStyle(DS.danger)
                                }
                            }
                        }
                    }
                    .onDelete { model.remove($0) }
                } header: { Text("Tus trucos") } footer: {
                    Text("Se guardan en este iPhone, junto al juego; no van a la TV. Si un truco traba el juego, apágalo y vuelve a un momento guardado.")
                }
                Section {
                    NavigationLink { CheatWriteView(model: model) } label: { Label("Escribir un truco", systemImage: "keyboard") }
                    if !model.catalog.isEmpty {
                        NavigationLink { CheatCatalogView(model: model) } label: {
                            LabeledContent { Text(verbatim: "\(model.catalog.count)").recipe(.data).foregroundStyle(DS.textMuted) } label: {
                                Label("Elegir del catálogo", systemImage: "list.bullet.rectangle")
                            }
                        }
                    }
                }
            }
            .tint(DS.accent)
            .scrollContentBackground(.hidden).background(Backdrop())
            .dsInlineTitle("Trucos")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } } }
            .task { await model.loadCatalog() }
        }
    }
}

/// Escribir un truco a mano: nombre, tipo de código (si la consola tiene varios) y el código, que se acomoda solo.
private struct CheatWriteView: View {
    let model: InsideCheatsModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var code = ""
    @State private var formatName = ""
    @State private var refused = false

    private var format: InsideCheats.Format? {
        model.formats.first { $0.name == formatName } ?? model.formats.first
    }
    private var normalized: String? { format.flatMap { InsideCheats.normalize(code, format: $0) } }

    var body: some View {
        Form {
            Section {
                TextField("Nombre", text: $name, prompt: Text("Vidas infinitas"))
                if model.formats.count > 1 {
                    Picker("Tipo de código", selection: $formatName) {
                        ForEach(model.formats) { Text(verbatim: $0.name).tag($0.name) }
                    }
                }
                TextField("Código", text: $code, axis: .vertical)
                    .font(DS.TextRecipe.data.font).textInputAutocapitalization(.characters).autocorrectionDisabled().lineLimit(3...8)
            } footer: {
                if refused {
                    Text("El juego no aceptó este código. Revisa que sea del tipo que elegiste.").foregroundStyle(DS.danger)
                } else if let format {
                    Text("Cada línea así: \(format.pattern). Puedes pegarlo con o sin espacios.")
                }
            }
        }
        .tint(DS.accent)
        .scrollContentBackground(.hidden).background(Backdrop())
        .dsInlineTitle("Escribir un truco")
        .onAppear { if formatName.isEmpty { formatName = model.formats.first?.name ?? "" } }
        .onChange(of: code) { refused = false }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Agregar") {
                    guard let normalized, let format else { return }
                    let title = name.trimmingCharacters(in: .whitespaces)
                    if model.add(name: title.isEmpty ? format.name : title, code: normalized, format: format.name) { dismiss() }
                    else { refused = true }
                }
                .disabled(normalized == nil)
            }
        }
    }
}

/// El catálogo del DS (CheatBase), por categoría. Tocar uno lo agrega y lo prende.
private struct CheatCatalogView: View {
    let model: InsideCheatsModel
    @State private var refused: Int?

    private var groups: [(String, [InsideCheats.CatalogCheat])] {
        Dictionary(grouping: model.catalog, by: \.category).sorted { $0.key < $1.key }
    }

    var body: some View {
        Form {
            ForEach(groups, id: \.0) { category, cheats in
                Section {
                    ForEach(cheats) { cheat in catalogRow(cheat) }
                } header: { Text(verbatim: category) }
            }
        }
        .tint(DS.accent)
        .scrollContentBackground(.hidden).background(Backdrop())
        .dsInlineTitle("Catálogo")
    }

    private func catalogRow(_ cheat: InsideCheats.CatalogCheat) -> some View {
        let added = model.has(cheat.code)
        return Button {
            let format = InsideCheats.formats(console: "nds")[0].name
            refused = model.add(name: cheat.name, code: cheat.code, format: format) ? nil : cheat.id
        } label: {
            HStack(spacing: DS.Space.s2) {
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Text(verbatim: cheat.name).foregroundStyle(DS.text)
                    if let hint = cheat.hint { Text(verbatim: hint).recipe(.footnote).foregroundStyle(DS.textMuted) }
                    if refused == cheat.id {
                        Text("El juego no aceptó este código").recipe(.footnote).foregroundStyle(DS.danger)
                    }
                }
                Spacer(minLength: 0)
                if added { Image(systemName: "checkmark").foregroundStyle(DS.accent) }
            }
        }
        .disabled(added)
    }
}
