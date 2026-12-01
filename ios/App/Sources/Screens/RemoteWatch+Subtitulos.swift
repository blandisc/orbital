import SwiftUI
import OrbitalCore
import OrbitalModels

// Subtítulos desde el control del iPhone (Fernando, 30 nov 2026: SB1-A · SB2-B · SB3-A; propuesta en
// docs/producto/subtitulos-control-iphone-2026-11-30/). La lista la arma la TV (`/api/companion/subtitles`): en la hoja «Cómo lo
// ves», los tres mejores de tu idioma (y siempre el puesto); «Buscar más subtítulos» abre la lista completa y, desde ahí, «Más
// opciones» (para sordos, forzados, los que no quedaron y otros idiomas). Tocar uno lo pone en la TV y la hoja se queda
// abierta para probar otro. «Este no quedó» y «Ajustar tiempo» van en su propio grupo. Mismos nombres que la TV.

/// Qué enseña la hoja: «Cómo lo ves», la lista completa o «Más opciones». Las páginas cambian dentro de la misma hoja, que
/// crece a lo que trae cada una (`fittedScrollSheet`).
enum RemoteWatchPage: Equatable { case main, all, more }

/// La sección «Subtítulos» de «Cómo lo ves», con la lista de la TV.
struct RemoteSubtitlesSection: View {
    let subs: RemoteSubtitlesModel
    let tv: TVNowModel   // solo-pasa: solo para refrescar después de tocar
    @Binding var page: RemoteWatchPage
    static let shown = 3

    var body: some View {
        let _ = subs.track()
        if let list = subs.list {
            RemoteSubtitlesNotices(subs: subs, list: list)
            VersionGroup(inset: DSListRow.textInset) {
                RemoteSubtitleNone(subs: subs, tv: tv, list: list)
                ForEach(list.top(Self.shown)) { RemoteSubtitleChoice(subs: subs, tv: tv, list: list, candidate: $0) }
                DSListRow(lead: .symbol("magnifyingglass"), title: Text("Buscar más subtítulos"), mark: .opens,
                          identifier: "watch-subs-more", action: { page = .all })
            }
            if list.selected != "no" {
                VersionGroup(inset: DSListRow.textInset) {
                    DSListRow(lead: .symbol("arrow.uturn.forward"), title: Text("Este no quedó"), detail: Text("Pone el siguiente y no vuelve a salir primero"),
                              mark: subs.working ? .loading : .none, identifier: "watch-subs-reject",
                              action: subs.busy ? nil : { Task { await subs.reject(); await tv.refreshNow() } })
                    RemoteSubtitleTiming(subs: subs, list: list)
                }
            }
        } else if subs.loading {
            DSInlineProgress(text: Text("Buscando subtítulos en tu TV…"))
        }
    }
}

/// El aviso de la TV («No hay en español; hay en inglés»), lo que pasó con la última acción («No hay más en español») y lo que
/// no salió, tal cual lo dice la TV.
struct RemoteSubtitlesNotices: View {
    let subs: RemoteSubtitlesModel
    let list: OrbitalRemote.SubtitleChoices

    var body: some View {
        let _ = subs.track()
        if let problem = subs.problem { DSNotice(verbatim: problem, tone: .warn) }
        if let message = list.message { DSNotice(verbatim: message, tone: .warn) }
        if let notice = list.notice { DSNotice(verbatim: notice) }
    }
}

/// «Sin subtítulos».
struct RemoteSubtitleNone: View {
    let subs: RemoteSubtitlesModel
    let tv: TVNowModel   // solo-pasa: solo para refrescar después de tocar
    let list: OrbitalRemote.SubtitleChoices

    var body: some View {
        let _ = subs.track()
        let none = list.selected == "no"
        DSListRow(lead: .symbol("nosign"), title: Text("Sin subtítulos"), mark: subs.applying == "no" ? .loading : none ? .check : .none,
                  dimmed: subs.busy && subs.applying != "no", identifier: "watch-subs-no",
                  action: { Task { await subs.apply("no"); await tv.refreshNow() } }, selected: none)
    }
}

/// Un subtítulo de la lista (con la pieza `SubtitleVersionRow`, no una nueva): su idioma, si es para sordos o forzado, la etiqueta de la TV, las descargas y la copia para la que
/// se hizo (o «Del video»). Mientras se pone, «Poniendo…» con la rueda; los demás esperan.
struct RemoteSubtitleChoice: View {
    let subs: RemoteSubtitlesModel
    let tv: TVNowModel   // solo-pasa: solo para refrescar después de tocar
    let list: OrbitalRemote.SubtitleChoices
    let candidate: OrbitalRemote.SubtitleChoices.Candidate
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let _ = subs.track()
        let language = env.services.appSettings.uiLanguage
        let tr = { (k: String) in Strings.tr(k, language: language) }
        let putting = subs.applying == candidate.id
        let kind: (symbol: String, word: String)? = candidate.sdh ? (DS.Symbol.hearingImpaired, tr("Para sordos"))
            : candidate.forced ? (DS.Symbol.forcedSubtitles, tr("Forzados")) : nil
        let detail = [putting ? tr("Poniendo…") : nil, candidate.bad ? tr("No quedó") : nil,
                      candidate.fromVideo ? tr("Del video") : candidate.release].compactMap { $0 }.joined(separator: " · ")
        SubtitleVersionRow(title: candidate.title,   // no-es-título: el idioma del subtítulo
                           selected: candidate.id == list.selected, downloads: candidate.downloads, loading: putting,
                           detail: detail, kind: kind, language: language, badge: candidate.badge,
                           identifier: "watch-sub-\(candidate.id)") {
            guard !subs.busy, candidate.id != list.selected else { return }
            Task { await subs.apply(candidate.id); await tv.refreshNow() }
        }
        .opacity(subs.busy && !putting ? DS.Opacity.dimmed : 1)
    }
}

/// «Ajustar tiempo»: medio segundo antes o después, con el tiempo en palabras de la TV en medio; «A tiempo» lo regresa.
struct RemoteSubtitleTiming: View {
    let subs: RemoteSubtitlesModel
    let list: OrbitalRemote.SubtitleChoices

    var body: some View {
        let _ = subs.track()
        DSListRow(lead: .symbol("timer"), title: Text("Ajustar tiempo"),
                  trailing: AnyView(SubtitleSteps(back: "minus", forward: "plus", backLabel: "Antes −0,5 s", forwardLabel: "Después +0,5 s",
                                                  canBack: !subs.busy, canForward: !subs.busy, value: Text(verbatim: list.delayLabel),
                                                  backID: "watch-subs-earlier", forwardID: "watch-subs-later") { step in
                      Task { await subs.delay(Double(step) * 0.5) }
                  }),
                  below: list.delay == 0 ? nil : AnyView(Button { Task { await subs.delay(0) } } label: { Text("A tiempo").recipe(.label, color: DS.accent) }
                      .buttonStyle(.plain).disabled(subs.busy)
                      .accessibilityIdentifier("watch-subs-ontime")))
    }
}

/// Las páginas de la hoja: la lista completa («Buscar más subtítulos») y «Más opciones».
struct RemoteSubtitlesPage: View {
    let subs: RemoteSubtitlesModel
    let tv: TVNowModel   // solo-pasa: solo para refrescar después de tocar
    @Binding var page: RemoteWatchPage

    var body: some View {
        let _ = subs.track()
        DSSheet(title: page == .more ? Text("Más opciones") : Text("Buscar más subtítulos"), spacing: DS.Space.s4) {
            Button { page = page == .more ? .all : .main } label: {
                Label(page == .more ? LocalizedStringKey("Buscar más subtítulos") : LocalizedStringKey("Cómo lo ves"), systemImage: "chevron.backward")
                    .recipe(.label, color: DS.accent)
                    .frame(minHeight: DS.Size.touchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("watch-subs-back")
            if let list = subs.list {
                RemoteSubtitlesNotices(subs: subs, list: list)
                if page == .more { more(list) } else { all(list) }
            }
        }
    }

    @ViewBuilder private func all(_ list: OrbitalRemote.SubtitleChoices) -> some View {
        if !list.languageName.isEmpty { VersionGroupHeader(title: Text(verbatim: list.languageName)) }
        VersionGroup(inset: DSListRow.textInset) {
            RemoteSubtitleNone(subs: subs, tv: tv, list: list)
            ForEach(list.mine) { RemoteSubtitleChoice(subs: subs, tv: tv, list: list, candidate: $0) }
        }
        if !list.others.isEmpty {
            VersionGroup(inset: DSListRow.textInset) {
                DSListRow(lead: .symbol("ellipsis"), title: Text("Más opciones"),
                          detail: Text("Para sordos, forzados y otros idiomas · \(list.others.count)"), mark: .opens,
                          identifier: "watch-subs-options", action: { page = .more })
            }
        }
        if list.offline {
            VersionGroup(inset: DSListRow.textInset) {
                DSListRow(lead: .symbol("arrow.clockwise"), title: Text("Buscar otra vez"), mark: subs.working ? .loading : .none,
                          identifier: "watch-subs-search", action: subs.busy ? nil : { Task { await subs.search() } })
            }
        }
        Text("Tocar uno lo pone en la TV.").recipe(.footnote, color: DS.textMuted).padding(.horizontal, DS.Space.s2)
    }

    @ViewBuilder private func more(_ list: OrbitalRemote.SubtitleChoices) -> some View {
        ForEach(list.othersByLanguage, id: \.language) { group in
            VersionGroupHeader(title: Text(verbatim: group.language))
            VersionGroup(inset: DSListRow.textInset) {
                ForEach(group.items) { RemoteSubtitleChoice(subs: subs, tv: tv, list: list, candidate: $0) }
            }
        }
    }
}
