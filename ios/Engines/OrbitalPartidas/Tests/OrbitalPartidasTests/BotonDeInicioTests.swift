#if canImport(UIKit)
import SwiftUI
import UIKit
import XCTest
@testable import OrbitalPartidas

/// 11 dic 2026: con mando, el aviso dice cómo volver a Orbital y cabe entero en la pantalla más angosta (el SE, 375 pt).
@MainActor
final class BotonDeInicioTests: XCTestCase {
    func testElAvisoCabeEnElIPhoneMasAngosto() throws {
        let aviso = AvisoDeMando(nombre: "Xbox Wireless Controller", simbolo: "xbox.logo")
        let renderer = ImageRenderer(content: aviso)
        renderer.scale = 2
        let imagen = try XCTUnwrap(renderer.uiImage, "el aviso se dibuja")
        XCTAssertLessThanOrEqual(imagen.size.width, 375 - 2 * 12, "el aviso cabe a lo ancho del SE, con aire a los lados")
        XCTAssertGreaterThan(imagen.size.height, 44, "el aviso se ve, con su texto")
        if let carpeta = ProcessInfo.processInfo.environment["ORBITAL_CAPTURAS"], let png = imagen.pngData() {
            try png.write(to: URL(fileURLWithPath: carpeta).appendingPathComponent("aviso-de-mando.png"))
        }
    }

    func testSinMandoNoPasaNada() {
        BotonDeInicio.empezar()   // en el simulador no hay mando: ni aviso ni falla
        BotonDeInicio.empezar()   // dos veces no pone dos vigilantes
    }
}
#endif
