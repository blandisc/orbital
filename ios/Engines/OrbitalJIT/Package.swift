// swift-tools-version: 6.0
import PackageDescription

// Solo la parte del modo rápido que se puede probar sin iPhone: el guion de StikDebug contra un depurador falso. La CI corre
// `swift test --package-path ios/Engines/OrbitalJIT`. El motor completo (con la librería idevice) se arma con
// ios/scripts/motor-jit.sh y no pasa por aquí.
let package = Package(
    name: "OrbitalJIT",
    platforms: [.iOS(.v18), .macOS(.v14)],
    products: [.library(name: "Guion", targets: ["Guion"])],
    targets: [
        .target(name: "Guion", path: "Guion"),
        .testTarget(name: "GuionTests", dependencies: ["Guion"], path: "Tests/GuionTests"),
    ]
)
