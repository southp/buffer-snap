import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Writes copies of one picture without its metadata, in the order they're worth trying: first one with the same
/// pixels, then JPEGs that get smaller. Whether a copy really has no location is for `PreparedMedia.checked` to say.
struct PictureWriter {
    enum Copy: Equatable {
        /// The same encoded picture, with nothing but its orientation as metadata.
        case sameEncoding
        /// The same pixels, encoded again as a PNG, which loses none of them.
        case png
        /// The same file. For WebP and AVIF, whose metadata ImageIO reads but can't change.
        case sameFile
        /// A JPEG, at most `maxPixels` on its longest side if that's set.
        case jpeg(quality: Double, maxPixels: Int? = nil)
    }

    let source: CGImageSource
    let type: UTType
    private let index: Int

    /// `nil` if the file at `url` isn't a picture.
    init?(_ url: URL) {
        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let identifier = CGImageSourceGetType(source) as String?,
            let type = UTType(identifier), type.conforms(to: .image),
            CGImageSourceGetCount(source) > 0
        else {
            return nil
        }
        self.source = source
        self.type = type
        index = CGImageSourceGetPrimaryImageIndex(source)
    }

    /// The last one is always well under 10 MB, however detailed the picture.
    private static let jpegs: [Copy] = [
        .jpeg(quality: 0.9), .jpeg(quality: 0.8), .jpeg(quality: 0.8, maxPixels: 4096),
        .jpeg(quality: 0.7, maxPixels: 2048),
    ]

    /// The copies to try. `fits` is whether the file is small enough as it is.
    func copies(fits: Bool) -> [Copy] {
        guard fits else {
            return Self.jpegs
        }
        switch type {
        case .jpeg, .heic, .heif:
            return [.sameEncoding] + Self.jpegs
        case .png:
            // `CGImageDestinationCopyImageSource` reports success for a PNG, and leaves its location in.
            return [.png] + Self.jpegs
        case .webP, UTType("public.avif"):
            return [.sameFile] + Self.jpegs
        default:
            // Buffer doesn't take it.
            return Self.jpegs
        }
    }

    func fileExtension(of copy: Copy) -> String? {
        switch copy {
        case .sameEncoding, .sameFile: type.preferredFilenameExtension
        case .png: UTType.png.preferredFilenameExtension
        case .jpeg: UTType.jpeg.preferredFilenameExtension
        }
    }

    /// Writes `copy` to `url`. Returns `false` if that can't be done.
    func write(_ copy: Copy, from original: URL, to url: URL) throws -> Bool {
        switch copy {
        case .sameEncoding:
            return copyEncoded(to: url)
        case .sameFile:
            try FileManager.default.copyItem(at: original, to: url)
            return true
        case .png:
            return encode(as: .png, to: url)
        case .jpeg(let quality, let maxPixels):
            return encode(as: .jpeg, quality: quality, maxPixels: maxPixels, to: url)
        }
    }

    /// Replaces the metadata rather than using `kCGImageMetadataShouldExcludeGPS`: that also drops a JPEG's
    /// orientation, and in a HEIC it does nothing, though the copy reports success.
    private func copyEncoded(to url: URL) -> Bool {
        let metadata = CGImageMetadataCreateMutable()
        guard
            CGImageMetadataSetValueWithPath(
                metadata, nil, "tiff:Orientation" as CFString, String(orientation) as CFString),
            let destination = CGImageDestinationCreateWithURL(
                url as CFURL, type.identifier as CFString, CGImageSourceGetCount(source), nil)
        else {
            return false
        }
        let options: [CFString: Any] = [
            kCGImageDestinationMetadata: metadata,
            kCGImageDestinationMergeMetadata: false,
        ]
        return CGImageDestinationCopyImageSource(destination, source, options as CFDictionary, nil)
    }

    /// Encodes the pixels on their own, so no metadata but the orientation can come along.
    private func encode(as type: UTType, quality: Double = 1, maxPixels: Int? = nil, to url: URL) -> Bool {
        guard
            let image = CGImageSourceCreateImageAtIndex(source, index, nil),
            let pixels = type == .jpeg ? image.onWhite() : image,
            let destination = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)
        else {
            return false
        }
        var properties: [CFString: Any] = [
            kCGImagePropertyOrientation: orientation,
            kCGImageDestinationLossyCompressionQuality: quality,
        ]
        if let maxPixels {
            properties[kCGImageDestinationImageMaxPixelSize] = maxPixels
        }
        CGImageDestinationAddImage(destination, pixels, properties as CFDictionary)
        return CGImageDestinationFinalize(destination)
    }

    private var orientation: Int {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        return properties?[kCGImagePropertyOrientation] as? Int ?? 1
    }
}

extension CGImage {
    /// Itself, or drawn on white if it can be transparent: a JPEG can't, and would turn those parts black.
    fileprivate func onWhite() -> CGImage? {
        guard ![.none, .noneSkipFirst, .noneSkipLast].contains(alphaInfo) else {
            return self
        }
        let ownSpace = colorSpace.flatMap { $0.model == .rgb && $0.supportsOutput ? $0 : nil }
        guard
            let space = ownSpace ?? CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else {
            return nil
        }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(bounds)
        context.draw(self, in: bounds)
        return context.makeImage()
    }
}
