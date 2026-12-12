import SwiftUI
import OrbitalCore
import OrbitalModels

extension HomeView {
    /// «T2 E5 · quedan 20 min»; «Nuevo · T38 E5» si ibas al día y ya salió el episodio que sigue.
    static func continueData(env: AppEnvironment, _ item: HomeItem) -> [String] {
        let facts = progressFact(season: item.season, episode: item.episode, leftMinutes: item.leftMinutes, language: env.language).components(separatedBy: " · ")
        // R3 y PT11 (4 nov 2026): lo que pediste a Real-Debrid y todavía baja: «Bajando en la nube · 42 % · T1 E2», como en
        // todos lados (nunca «Bajando · 42 %» suelto).
        let requests = env.services.debridRequests
        requests.track()
        if let request = requests.request(metaID: item.metaID, videoID: item.videoID), request.state.isActive {
            // El estado primero: si no cabe todo, `DataLine` suelta el episodio, no el avance.
            return [DebridRequestWords.title(request) { Strings.tr($0, language: env.services.appSettings.uiLanguage) }, facts.first].compactMap { $0 }
        }
        guard item.isNew == true else { return facts }
        return [Strings.tr("Nuevo", language: env.services.appSettings.uiLanguage)] + facts
    }

    /// «No me interesa» en una sugerencia: se quita ya y deja de sugerirse en el iPhone y en tu Orbital.
    func dismissPick(_ s: Suggestion) {
        dismissedPicks.insert(s.imdb)
        let services = env.services
        Task {
            await services.forYou.dismiss(s.imdb)
            if services.orbital.isConfigured { await services.forYouRemote.dismiss(s.imdb) }
        }
    }

    func route(_ item: HomeItem) -> TitleRoute { TitleRoute(kind: item.kind, metaID: item.metaID, title: item.title, poster: item.poster) }
}
