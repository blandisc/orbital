// swift-tools-version:5.9
// Partidas con la TV para las apps de cada consola (iCube, XeniOS, Olympus, DukeX, nxnative, Delta).
// Cada app lo incluye y dice dónde guarda sus partidas; esto habla solo con la TV al abrir y al salir.
import PackageDescription

let package = Package(
    name: "OrbitalPartidas",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "OrbitalPartidas", targets: ["OrbitalPartidas"])],
    targets: [
        .target(name: "OrbitalPartidas", linkerSettings: [.linkedLibrary("z")]),
        .testTarget(name: "OrbitalPartidasTests", dependencies: ["OrbitalPartidas"]),
    ]
)
