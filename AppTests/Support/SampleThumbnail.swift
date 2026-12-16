import BufferSnapCore
import UIKit

/// Made-up pictures for snapshots, drawn here so the repo holds no photos: a pale sun over hills, in colors that follow
/// from the file's name, so the same file always looks the same and ten of them can be told apart.
@MainActor
enum SampleThumbnail {
    static func thumbnail(for media: CaptureMedia) -> ThumbnailLoader.Thumbnail {
        // Not `hashValue`, which changes on every run.
        let seed = media.fileName.unicodeScalars.reduce(0) { ($0 * 31 + Int($1.value)) % 997 }
        guard let image = image(seed: seed).cgImage else {
            return .missing
        }
        return .image(image)
    }

    private static func image(seed: Int) -> UIImage {
        let hue = CGFloat(seed % 10) / 10
        // Landscape or portrait, as the tiles have to crop either.
        let size = seed.isMultiple(of: 2) ? CGSize(width: 320, height: 240) : CGSize(width: 240, height: 320)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        // Nothing wider than sRGB, so the bytes don't depend on the screen.
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(hue: hue, saturation: 0.35, brightness: 0.95, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(white: 0.98, alpha: 1).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: size.width * 0.55, y: size.height * 0.2, width: 60, height: 60))
            UIColor(hue: (hue + 0.4).truncatingRemainder(dividingBy: 1), saturation: 0.5, brightness: 0.6, alpha: 1)
                .setFill()
            context.cgContext.fillEllipse(
                in: CGRect(x: -80, y: size.height * 0.6, width: size.width * 1.1, height: size.height)
            )
            UIColor(hue: (hue + 0.45).truncatingRemainder(dividingBy: 1), saturation: 0.55, brightness: 0.42, alpha: 1)
                .setFill()
            context.cgContext.fillEllipse(
                in: CGRect(x: size.width * 0.35, y: size.height * 0.7, width: size.width, height: size.height)
            )
        }
    }
}
