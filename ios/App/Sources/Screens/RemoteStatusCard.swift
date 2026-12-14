import SwiftUI
import OrbitalCore
import OrbitalModels

/// El control de la TV cuando tu Orbital ya no reconoce este iPhone: hay que volver a conectarlos (reintentar no sirve).
/// Lo demás («Conectando…», no contesta, en reposo) lo dice la línea de arriba del control (`RemoteLinkLine`, CT-C, 14 dic
/// 2026): antes esta tarjeta repetía con otras palabras lo que ahora dice esa línea.
struct RemoteStatusCard: View {
    /// Por el observador (no el modelo suelto): así esta tarjeta se vuelve a pintar cuando la TV cambia.
    var tvNow: ModelObserver<TVNowModel>

    var body: some View {
        if tvNow.model.tokenProblem {
            // La TV ya no reconoce este iPhone (cambió su token): sin esto el control quedaba muerto sin decir por qué.
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                Label("Tu Orbital ya no reconoce este iPhone", systemImage: "lock.trianglebadge.exclamationmark").recipe(.cardTitle)
                Text("Vuelve a conectarlos: en tu TV abre Ajustes › Cuentas › Conectar un aparato y escanea el código.").recipe(.footnote)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
