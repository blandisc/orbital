import SwiftUI
import OrbitalCore
import OrbitalModels

// Lo que Inicio decide una vez por aparato o sistema (salió de `HomeView.swift` el 27 nov 2026, por su tope de líneas).
extension HomeView {
    /// En la Mac Inicio se arma entero (26 nov 2026): la baraja de pestañas ya lo tiene armado y escondido, y perezoso armaba
    /// cada fila al entrar deslizando (128 ms atrasados por segundo al bajar; entero, 27–48). En el iPhone y el iPad, perezoso.
    static var lazyPage: Bool {
        #if MAC_DRIVE
        if MacDrive.lazy { return true }
        #endif
        return !ThisDevice.isMac
    }

    /// La barra de pestañas trae su accesorio (lo que suena en la TV) desde iOS 26.1.
    static var hasTabAccessory: Bool { if #available(iOS 26.1, *) { true } else { false } }

    /// TV1-B (Fernando, 30 nov 2026): ya conectaste tu TV y hoy no contesta → Inicio lo dice con el aviso de «Sin internet» y
    /// «Reintentar». Quien nunca conectó una TV (la versión de la App Store) no ve nada; sin internet ya lo dice el otro aviso.
    var tvSilent: Bool {
        let tv = tvNow.model
        return tv.isConfigured && tv.unreachable && !tv.tokenProblem && env.isOnline
    }

    /// Cómo se ve Inicio (carrusel, avatar), en vivo: al cambiarlo en Ajustes, Inicio se vuelve a pintar.
    var look: AppSettings {
        var settings = env.services.appSettings
        #if DEBUG
        if Demo.isOn {   // `-demo-avatar comet`: para ver cada avatar en las capturas
            if let v = Demo.value(after: "-demo-avatar") { settings.avatar = v }
        }
        #endif
        return settings
    }
}
