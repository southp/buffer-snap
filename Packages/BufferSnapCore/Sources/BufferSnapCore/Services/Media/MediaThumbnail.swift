import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Makes the small picture that stands in for a file in the list, also once the file itself is gone. It's drawn again
/// from the pixels, so none of the file's metadata, such as where a picture was taken, comes along.
enum MediaThumbnail {
    /// The longest side, in pixels: sharp enough for a row in the list, and a few kilobytes.
    static let maxPixels = 320

    /// Image data for the file at `url`, or `nil` if it can't be read. A video gives its first frame, and a GIF too.
    static func data(for url: URL, kind: CaptureMedia.Kind) async -> Data? {
        let image: CGImage? =
            switch kind {
            case .picture, .gif:
                picture(at: url)
            case .video:
                await firstFrame(ofVideoAt: url)
            }
        return image.flatMap(encoded)
    }

    /// The picture in a saved thumbnail, or `nil` if the data isn't one. Decoded here rather than when it's first
    /// drawn, which would be on the main thread.
    static func decoded(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// Scaled down while decoding, so a large picture never sits in memory whole, and turned the right way up.
    private static func picture(at url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private static func firstFrame(ofVideoAt url: URL) async -> CGImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maxPixels, height: maxPixels)
        return try? await generator.image(at: .zero).image
    }

    /// JPEG, or PNG for a picture with transparency, which JPEG would fill in.
    private static func encoded(_ image: CGImage) -> Data? {
        let isOpaque = [.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo)
        let type = isOpaque ? UTType.jpeg : .png
        let data = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)
        else {
            return nil
        }
        let options = [kCGImageDestinationLossyCompressionQuality: 0.8]
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
