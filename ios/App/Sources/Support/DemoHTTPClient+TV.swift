import Foundation
import OrbitalCore

extension DemoHTTPClient {
    /// `-demo-tv-address 127.0.0.1:8800`: lo que va a la TV de mentira (`tv.demo.invalid`) se manda tal cual, por http, a ese
    /// servidor de la Mac (`scripts/demo_server.py` y su puerto público): el simulador comparte la red de la Mac. Así se prueba
    /// de punta a punta (GET/PUT de verdad) sin tocar la TV ni aflojar la regla de https de `OrbitalRemote.normalize`.
    static func toRealTV(_ request: HTTPRequest) -> HTTPRequest? {
        guard let address = Demo.tvAddress, request.url.host == "tv.demo.invalid",
              var parts = URLComponents(url: request.url, resolvingAgainstBaseURL: false) else { return nil }
        let hostPort = address.split(separator: ":")
        parts.scheme = "http"; parts.host = String(hostPort[0]); parts.port = hostPort.count > 1 ? Int(hostPort[1]) : nil
        guard let url = parts.url else { return nil }
        var out = request; out.url = url
        return out
    }
}
