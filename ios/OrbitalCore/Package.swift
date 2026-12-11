// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OrbitalCore",
    platforms: [.iOS(.v18), .macOS(.v14)],
    products: [
        .library(name: "OrbitalCore", targets: ["OrbitalCore"]),
        .library(name: "OrbitalModels", targets: ["OrbitalModels"]),
        .library(name: "OrbitalAddons", targets: ["OrbitalAddons"]),
        .library(name: "OrbitalPiel", targets: ["OrbitalPiel"]),
    ],
    targets: [
        // Tus complementos y tu servicio de descarga (Real-Debrid), sin saber de Stremio ni de Trakt: solo Foundation.
        .target(name: "OrbitalAddons"),
        .target(name: "OrbitalCore", dependencies: ["OrbitalAddons"]),
        .target(name: "OrbitalModels", dependencies: ["OrbitalCore", "OrbitalAddons"]),
        .testTarget(name: "OrbitalCoreTests", dependencies: ["OrbitalCore", "OrbitalAddons"]),
        .testTarget(name: "OrbitalModelsTests", dependencies: ["OrbitalModels", "OrbitalCore", "OrbitalAddons"]),
        .testTarget(name: "OrbitalAddonsTests", dependencies: ["OrbitalAddons"]),
        // JC2-A: el dibujo de la piel de los juegos (el mismo del script de la Mac, enlazado) y acomodar sus botones.
        // Modo Swift 5: el dibujo comparte con el script dos variables globales (la consola y la falla).
        .target(name: "OrbitalPiel", swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "OrbitalPielTests", dependencies: ["OrbitalPiel"]),
    ]
)
