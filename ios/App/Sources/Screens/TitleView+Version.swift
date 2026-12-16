import SwiftUI
import OrbitalCore
import OrbitalModels

/// La versión que va a sonar, para la zona derecha del botón principal (`SplitPlayButton`, L3, Fernando, 11 nov 2026). Es el
/// único lugar de la ficha que arma la versión elegible: no hay renglón aparte (`DesignRulesTests.testVersionLivesInThePlayButton`).
extension TitleView {
    /// nil: el botón va entero. Sin versiones o sin red (el aviso de abajo lo dice), o en una versión de la app que no deja
    /// elegir versión (Orbital, sin `instantStreams`). Mientras se busca, la zona en gris con su ancho (nada brinca).
    func playVersion(_ model: TitleModel, languageName: String?, pending: Bool) -> VersionSummary? {
        guard env.services.capabilities.instantStreams else { return nil }
        if pending || model.continueVideoID == nil { return .searchingPlaceholder }
        guard model.sourceCheck != .none, model.sourceCheck != .offline, let video = model.continueVideoID,
              let source = model.recommendedSource else { return nil }
        let guessed = source.audio.first { $0.code == model.recommendedLanguage }?.evidence == .unknown
        let code = guessed ? nil : model.recommendedLanguage
        let languageName = guessed ? nil : languageName
        let quality = source.qualitySummary
        let mark = LanguageFlags.flag(code) ?? languageName ?? quality.first ?? ""
        let shown = [LanguageFlags.flag(code) ?? languageName, quality.first].compactMap { $0 }
        return VersionSummary(compact: Text.withFlagImages(shown.joined(separator: " ")),
                              mark: Text.withFlagImages(mark),
                              spoken: ([languageName].compactMap { $0 } + quality).joined(separator: ", "),
                              open: { openVersions(video) })
    }
}
