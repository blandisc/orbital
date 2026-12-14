import SwiftUI
import OrbitalCore
import OrbitalModels

/// Las rayas negras pintadas a los lados dentro del archivo (un 4:3 rellenado a 16:9). Se miran unos cuadros del video que suena;
/// si todos traen la misma raya pareja a los dos lados, en vertical el recuadro toma la forma de la imagen de verdad y el motor
/// la llena (las rayas quedan fuera), como un 4:3 de verdad (Los Simpson). Acostado, con «Completa», también: en el iPhone se ve
/// igual, pero en una pantalla más angosta que 16:9 (el Duo cerrado, el iPad) la imagen crece. (Parte de `PlayerScreen`.)
extension PlayerScreen {
    /// El tamaño del cuadro que se mira: chico basta para encontrar una orilla y no gasta memoria.
    private static let barsSample = CGSize(width: 192, height: 108)

    func watchPictureBars() async {
        pictureAspect = nil   // cada versión trae (o no) sus rayas
        framing.framedUndone = false
        // Apagado en Ajustes (AJ-A), o deshecho con ↺ en este video (DH-B): ni ajusta ni avisa.
        guard stripPaintedBars, framing.keepBarsFor != current.videoID else { return }
        #if DEBUG
        // Solo en pruebas: `-demo-framed` hace como si el video trajera franjas 4:3 pintadas, para tocar ↺ de verdad.
        if Demo.isOn, Demo.has("-demo-framed") {
            guard (await Task.nap(for: DS.Timing.pictureBarsGap)) != nil else { return }
            withAnimation(DS.Motion.spring(reduceMotion)) { pictureAspect = 4.0 / 3.0 }
            withAnimation(DS.Motion.noticeIn(reduceMotion)) { framing.framedToast = !landscape }   // el aviso, con su fundido
            if !landscape { hideFramedToastLater() }
            return
        }
        #endif
        var samples: [PictureBars.Sides] = []
        for _ in 0..<DS.Timing.pictureBarsTries {
            guard (await Task.nap(for: DS.Timing.pictureBarsGap)) != nil else { return }
            let engine = holder.engine
            guard appActive, holder.model.phase == .playing, holder.model.snapshot.state == .playing, engine.showsVideo,
                  let frameAspect = engine.videoAspect,
                  let image = await engine.stillFrame(maxSize: Self.barsSample),
                  let sides = Self.sides(of: image) else { continue }
            samples.append(sides)
            guard samples.count >= PictureBars.samplesNeeded else { continue }
            if let aspect = PictureBars.pictureAspect(frameAspect: frameAspect, samples: samples) {
                PlayerModel.note(String(format: "rayas pintadas a los lados (%.0f %% y %.0f %%): la imagen es %.2f, no %.2f",
                                        samples.map(\.left).min()! * 100, samples.map(\.right).min()! * 100, aspect, frameAspect))
                // El recuadro crece despacio hacia la forma de la imagen (no brinca) y el aviso dice que fue a propósito. Acostado no
                // se ve ningún cambio, así que no hay aviso.
                let visible = !landscape
                withAnimation(DS.Motion.spring(reduceMotion)) { pictureAspect = aspect }
                withAnimation(DS.Motion.noticeIn(reduceMotion)) { framing.framedToast = visible }
                guard visible else { return }
                UIAccessibility.post(notification: .announcement, argument: Strings.tr("Orbital ajustó la imagen", language: env.services.appSettings.uiLanguage))
                hideFramedToastLater()
            }
            return
        }
    }

    /// ↺ en «Orbital ajustó la imagen» (DH-B, 6 dic 2026): regresan las franjas con la misma animación, el aviso dice
    /// «Imagen original» y se va tras el tiempo normal. En esta reproducción ya no se ajusta sola.
    func undoPictureBars() {
        framing.keepBarsFor = current.videoID
        withAnimation(DS.Motion.spring(reduceMotion)) { pictureAspect = nil; framing.framedUndone = true }
        UIAccessibility.post(notification: .announcement, argument: Strings.tr("Imagen original", language: env.services.appSettings.uiLanguage))
        hideFramedToastLater()
    }

    /// El dedo o el puntero sobre el aviso de la imagen: mientras, no se va; al soltar, vuelve a contar su tiempo entero.
    func framedToastInUse(_ inUse: Bool) {
        guard !inUse else { framing.framedToastTask?.cancel(); return }
        guard framing.framedToast else { return }   // ya se fue: nada que contar
        hideFramedToastLater()
    }

    /// El aviso de la imagen se va solo tras el tiempo normal de un aviso (vuelve a contar al deshacer).
    func hideFramedToastLater() {
        framing.framedToastTask?.cancel()
        framing.framedToastTask = Task {
            do { try await Task.sleep(nanoseconds: DS.Timing.banner) } catch { return }
            withAnimation(DS.Motion.leave(reduceMotion)) { framing.framedToast = false; framing.framedUndone = false }
        }
    }

    /// El cuadro en grises, renglón por renglón, y lo negro de cada lado.
    private static func sides(of image: UIImage) -> PictureBars.Sides? {
        guard let cg = image.cgImage else { return nil }
        let width = cg.width, height = cg.height
        var luma = [UInt8](repeating: 0, count: width * height)
        let drawn = luma.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? PictureBars.sides(luma: luma, width: width, height: height) : nil
    }
}
