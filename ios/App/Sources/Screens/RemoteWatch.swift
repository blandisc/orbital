import SwiftUI
import OrbitalCore
import OrbitalModels

// El control del iPhone se acomoda a lo que ves (Fernando, 26 nov 2026: IV-A, IV-B y CT-A de docs/producto/control-iphone/):
// - IV-A «Cómo lo ves»: idioma, subtítulos y versión en una hoja del iPhone, en palabras normales y sin el pad. La versión se
//   pone en la TV en el mismo minuto.
// - IV-B (quitada el 30 nov 2026, SB1-A): el toque que cambiaba de pista; ahora una tecla «Audio y subtítulos» abre la hoja.
// - SB2-B y SB3-A (30 nov 2026): los subtítulos de la TV con «Buscar más subtítulos», «Este no quedó» y «Ajustar tiempo».
// - CT-A (quitada el 29 nov 2026): la tarjeta de lo enfocado repetía lo que ya se ve en la TV; el control no la enseña.

/// IV-A: la hoja «Cómo lo ves», con el pulido de los ajustes de Apple: arriba lo que suena y cómo lo estás viendo en una línea
/// («Inglés 5.1 · Español · 4K HDR»); abajo tres grupos de renglones con palomita. Cada pista dice su idioma grande y lo demás
/// («5.1», «SDH») en gris debajo; cada versión, su calidad en palabras y sus insignias de disco (4K · HDR) a la derecha.
struct RemoteWatchSheet: View {
    let model: TVNowModel
    @Environment(\.dismiss) private var dismiss
    @Environment(AppEnvironment.self) private var env
    /// La lista de subtítulos de la TV (SB2-B); se arma al abrir la hoja.
    @State private var subs: RemoteSubtitlesModel?
    @State private var page: RemoteWatchPage = .main

    var body: some View {
        let _ = model.track()
        let _ = subs?.track()
        ScrollView {
            if page != .main, let subs {
                RemoteSubtitlesPage(subs: subs, tv: model, page: $page)
                    .dsSheetContent()
            } else {
                main.dsSheetContent()
            }
        }
        // A la medida de lo que trae: sin pistas ni versiones, la hoja no ocupa toda la pantalla con un hueco abajo.
        .fittedScrollSheet()
        // Por capítulo: si la TV pasa al siguiente con la hoja abierta, se piden las suyas (no se pone una del anterior).
        .task(id: model.now.map { $0.videoID ?? $0.metaID ?? $0.title }) {
                if subs == nil { subs = RemoteSubtitlesModel(env.services) } else { subs?.forget(); page = .main }
            let list = subs
            async let versions: Void = model.loadVersions()
            await list?.load()
            await versions
        }
        // Si en la TV se acaba lo que suena, la hoja ya no tiene de qué hablar.
        .onChange(of: model.now == nil) { _, gone in if gone { dismiss() } }
        .accessibilityIdentifier("remote-watch-sheet")
    }

    private var main: some View {
        DSSheet(title: Text("Cómo lo ves"), spacing: DS.Space.s4) {
            if let now = model.now {
                hero(now)
                if !now.audioTracks.isEmpty {
                    section("Idioma", symbol: "waveform")
                    VersionGroup(inset: DSListRow.textInset) {
                        ForEach(now.audioTracks) { t in
                            let p = Self.split(t.label)
                            DSListRow(lead: .symbol(t.selected ? "speaker.wave.2.fill" : "speaker.wave.2"), title: Text(verbatim: p.name),
                                        detail: p.rest.map { Text(verbatim: $0) }, mark: t.selected ? .check : .none,
                                        identifier: "watch-audio-\(t.id)", action: { Task { await model.control("audio", track: t.id) } }, selected: t.selected)
                        }
                    }
                }
                if let subs, subs.list != nil || subs.loading {
                    section("Subtítulos", symbol: "captions.bubble")
                    RemoteSubtitlesSection(subs: subs, tv: model, page: $page)
                } else if !now.subtitleTracks.isEmpty {
                    // Una TV de antes (sin la lista) o en vivo: las pistas que trae el video, como siempre.
                    section("Subtítulos", symbol: "captions.bubble")
                    VersionGroup(inset: DSListRow.textInset) {
                        let none = !now.subtitleTracks.contains(where: \.selected)
                        DSListRow(lead: .symbol("nosign"), title: Text("Sin subtítulos"), mark: none ? .check : .none,
                                    identifier: "watch-subs-no", action: { Task { await model.control("subtitles", track: "no") } }, selected: none)
                        ForEach(now.subtitleTracks) { t in
                            let p = Self.split(t.label)
                            DSListRow(lead: .symbol(t.selected ? "captions.bubble.fill" : "captions.bubble"), title: Text(verbatim: p.name),
                                        detail: p.rest.map { Text(verbatim: $0) }, mark: t.selected ? .check : .none,
                                        identifier: "watch-subs-\(t.id)", action: { Task { await model.control("subtitles", track: t.id) } }, selected: t.selected)
                        }
                    }
                }
                // En vivo o sin ficha (un juego, un archivo propio) no hay otras versiones: sin sección vacía.
                if !now.live, now.metaID != nil { versions }
            }
        }
    }

    /// Lo que suena: el póster y el nombre (sin el resumen en turquesa: las palomitas de abajo ya lo dicen, 30 nov 2026).
    private func hero(_ now: OrbitalRemote.NowPlaying) -> some View {
        HStack(spacing: DS.Space.s4) {
            PosterView(url: now.art, title: now.title, fallback: now.artFallback)
                .frame(width: DS.Remote.watchPoster)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(verbatim: now.title).recipe(.sectionQuiet, color: DS.text).lineLimit(2)
                if !now.episodeLabel.isEmpty { Text(verbatim: now.episodeLabel).recipe(.footnote, color: DS.textMuted).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private func section(_ title: LocalizedStringKey, symbol: String) -> some View {
        VersionGroupHeader(title: Text("\(Image(systemName: symbol)) \(Text(title))"))
    }

    @ViewBuilder private var versions: some View {
        section("Versión", symbol: "square.stack")
        if model.versionsLoading {
            DSInlineProgress(text: Text("Buscando versiones en tu TV…"))
        } else if model.versionsFailed {
            if let problem = model.versionsProblem { DSNotice(text: LocalizedStringKey(problem), tone: .warn) }
            else { DSNotice(text: "No pude traer las versiones de tu TV. Revisa que esté prendida.", tone: .warn) }
        } else if let list = model.versions?.list, !list.isEmpty {
            if model.versionSwitchFailed {
                DSNotice(text: "Tu TV no cambió de versión. Revisa que esté prendida e intenta otra vez.", tone: .warn)
            }
            VersionGroup(inset: DSListRow.textInset) {
                ForEach(Array(list.prefix(DS.Remote.versionsShown).enumerated()), id: \.element.id) { i, v in
                    DSListRow(lead: .symbol(i == 0 ? DS.Symbol.recommended : "film"), title: Self.quality(v), detail: Self.detail(v, first: i == 0),
                                identifier: "watch-version-\(i)", action: {
                                    // Se cierra cuando la TV la puso; si no, se queda abierta y lo dice.
                                    Task { if await model.switchVersion(v) { dismiss() } }
                                }, trailing: AnyView(QualityBadges(items: Self.badges(v)).padding(.trailing, DS.Space.s2)))
                }
            }
            Text("Cambia en la TV en el mismo minuto; la imagen se corta unos segundos.").recipe(.footnote, color: DS.textMuted)
                .padding(.horizontal, DS.Space.s2)
        } else if model.versions != nil {
            DSNotice(text: "Tu TV no encontró otras versiones que arranquen al instante.")
        }
    }

    /// «Inglés 5.1 · 1080p» → («Inglés», «5.1 · 1080p»); «Español latino» queda entero.
    static func split(_ label: String) -> (name: String, rest: String?) {
        let parts = label.components(separatedBy: " · ")
        var head = parts[0].split(separator: " ").map(String.init)
        var extra = Array(parts.dropFirst())
        // Lo técnico del final del nombre («5.1», «Atmos», «SDH») baja a la segunda línea.
        while let last = head.last, head.count > 1, last.first?.isNumber == true || (last == last.uppercased() && last != last.lowercased()) || last == "Atmos" {
            extra.insert(head.removeLast(), at: 0)
        }
        return (head.joined(separator: " "), extra.isEmpty ? nil : extra.joined(separator: " · "))
    }

    /// La calidad en palabras: «Ultra HD 4K», «Full HD», «HD».
    static func quality(_ v: OrbitalRemote.Version) -> Text {
        switch v.resolution.lowercased() {
        case "4k", "2160p": Text("Ultra HD 4K")
        case "1080p": Text("Full HD")
        case "720p": Text("HD")
        case "": Text("Versión")
        default: Text(verbatim: v.resolution)
        }
    }

    /// Solo lo que el nombre no dice: «Ultra HD 4K» ya dice 4K (antes salía también la insignia «4K», repetida).
    static func badges(_ v: OrbitalRemote.Version) -> [String] {
        v.hdr ? ["HDR"] : []
    }


    /// «La que pondría tu TV · Español, Inglés · Atmos · 2.1 GB».
    static func detail(_ v: OrbitalRemote.Version, first: Bool) -> Text {
        let parts = [v.languages.prefix(2).joined(separator: ", "), v.audio, v.size].filter { !$0.isEmpty }.joined(separator: " · ")
        if first { return parts.isEmpty ? Text("La que pondría tu TV") : Text("La que pondría tu TV · \(parts)") }
        return Text(verbatim: parts)
    }
}

/// SB1-A (Fernando, 30 nov 2026): una sola tecla «Audio y subtítulos», como la pausa de la TV, y «Versión»; las dos abren «Cómo lo
/// ves». Ya no cambian de pista con un toque ni dicen el idioma (lo dice la TV). Una TV de antes que no manda sus pistas: la tecla
/// abre «Audio y subtítulos» allá, como siempre.
struct RemoteWatchKeys: View {
    let model: TVNowModel
    let now: OrbitalRemote.NowPlaying
    let open: () -> Void

    var body: some View {
        RemoteKey(symbol: "captions.bubble", title: Text("Audio y subtítulos")) {
            if now.audioTracks.isEmpty && now.subtitleTracks.isEmpty { Task { await model.press(.alt) } } else { open() }
        }
        .accessibilityIdentifier("remote-subtitles")
        RemoteKey(symbol: "square.stack", title: Text("Versión"), action: open)
            .accessibilityIdentifier("remote-version")
    }
}
