import SwiftUI
import VisionKit

/// El lector de códigos QR dentro de la app (VisionKit): la cámara a pantalla completa, el recuadro al centro y lo que se lee
/// sale por `found` (una vez por código). Si el aparato no puede (el simulador, sin cámara o sin permiso), lo dice y manda a
/// la cámara del iPhone (abre el mismo enlace). Sin «Conectar a mano» (TEC-35, 3 nov 2026).
struct QRScanner: View {
    let prompt: Text
    let found: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    private var cannotScan: some View {
        VStack(spacing: DS.Space.s4) {
            Image(systemName: "camera.metering.unknown").font(DS.TextRecipe.display.font).foregroundStyle(DS.textMuted)
            Text("Este aparato no puede leer el código.").font(DS.TextRecipe.cardTitle.font).foregroundStyle(DS.text)
            Text("Ábrelo con la cámara del iPhone: apúntale al código de tu TV.").recipe(.secondary).multilineTextAlignment(.center)
        }
        .padding(DS.Space.s6)
    }

    var body: some View {
        ZStack {
            #if !targetEnvironment(macCatalyst)   // la app de Mac de verdad no tiene VisionKit para la cámara: dice que no puede
            if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                ScannerView(found: found).ignoresSafeArea()
                RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous).strokeBorder(DS.paper, lineWidth: DS.Stroke.selected)
                    .frame(width: DS.Guide.scanFrame, height: DS.Guide.scanFrame)
                    .accessibilityHidden(true)
            } else { cannotScan }
            #else
            cannotScan
            #endif
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Backdrop())
        .safeAreaInset(edge: .top) {
            HStack {
                Button("Cancelar") { dismiss() }.dsGlassButton().shownKeyboardShortcut(.cancelAction)
                Spacer()
            }
            .padding(.horizontal, DS.Space.s4)
        }
        .safeAreaInset(edge: .bottom) {   // ds-exception: sobre la cámara, no sobre algo que se desliza (sin fundido)
            prompt.font(DS.TextRecipe.cardTitle.font).foregroundStyle(DS.paper)
                .padding(.horizontal, DS.Space.s4).padding(.vertical, DS.Space.s2)
                .background(DS.scrim, in: Capsule())
                .padding(.bottom, DS.Space.s6)
        }
    }
}

#if !targetEnvironment(macCatalyst)
/// La cámara de VisionKit, solo códigos QR; avisa cada código nuevo.
private struct ScannerView: UIViewControllerRepresentable {
    let found: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], qualityLevel: .balanced,
                                                isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) { controller.stopScanning() }

    func makeCoordinator() -> Coordinator { Coordinator(found: found) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let found: (String) -> Void
        private var seen: Set<String> = []
        init(found: @escaping (String) -> Void) { self.found = found }

        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let code) in items {
                guard let text = code.payloadStringValue, seen.insert(text).inserted else { continue }
                found(text)
            }
        }
    }
}
#endif
