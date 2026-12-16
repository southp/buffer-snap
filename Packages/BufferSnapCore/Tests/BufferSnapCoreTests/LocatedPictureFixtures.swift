import CoreVideo
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

/// Pictures with a location in each of the places one can hide, and what's needed to tell that a copy kept the rest.
extension MediaFixtures {
    static let city = "Trouville"

    /// A picture whose metadata names the place in words, as photo editors write it, besides the coordinates.
    func pictureNamingThePlace(_ name: String, type: UTType) throws -> URL {
        let metadata = CGImageMetadataCreateMutable()
        for (path, value) in [
            ("exif:GPSLatitude", "48,51.504N"), ("exif:GPSLongitude", "2,17.67E"), ("photoshop:City", Self.city),
        ] {
            try #require(CGImageMetadataSetValueWithPath(metadata, nil, path as CFString, value as CFString))
        }
        return try write(name, type: type) { destination in
            CGImageDestinationAddImageAndMetadata(destination, try halves(), metadata, nil)
        }
    }

    /// A picture with a second image inside it, which makes it brighter on an HDR screen. If `isLocated`, its location
    /// is only in the metadata of that one.
    func pictureWithGainMap(_ name: String, type: UTType, isLocated: Bool) throws -> URL {
        let metadata = CGImageMetadataCreateMutable()
        let (path, value) = isLocated ? ("exif:GPSLatitude", "48,51.504N") : ("xmp:CreatorTool", "A camera")
        try #require(CGImageMetadataSetValueWithPath(metadata, nil, path as CFString, value as CFString))
        let description: [String: Any] = [
            "Width": 320, "Height": 240, "BytesPerRow": 320, "PixelFormat": Int(kCVPixelFormatType_OneComponent8),
        ]
        let gainMap: [CFString: Any] = [
            kCGImageAuxiliaryDataInfoData: Data(repeating: 80, count: 320 * 240),
            kCGImageAuxiliaryDataInfoDataDescription: description,
            kCGImageAuxiliaryDataInfoMetadata: metadata,
        ]
        return try write(name, type: type) { destination in
            CGImageDestinationAddImage(destination, try halves(), nil)
            CGImageDestinationAddAuxiliaryDataInfo(
                destination, kCGImageAuxiliaryDataTypeHDRGainMap, gainMap as CFDictionary)
        }
    }

    /// A picture that barely compresses, so it's large for its pixels.
    func detailedPicture(
        _ name: String,
        type: UTType,
        width: Int = 640,
        height: Int = 480,
        orientation: CGImagePropertyOrientation = .up
    ) throws -> URL {
        var noise = Data(count: width * height * 4)
        noise.withUnsafeMutableBytes { arc4random_buf($0.baseAddress, $0.count) }
        let image = try image(width, height, pixels: noise)
        let properties: [CFString: Any] = [
            kCGImagePropertyOrientation: orientation.rawValue,
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 48.8584, kCGImagePropertyGPSLatitudeRef: "N"],
        ]
        return try write(name, type: type) { destination in
            CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        }
    }

    /// The left half is red, and the right half is clear.
    func halfClearPicture(_ name: String, type: UTType) throws -> URL {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(
            CGContext(
                data: nil, width: 640, height: 480, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 320, height: 480))
        let image = try #require(context.makeImage())
        return try write(name, type: type) { CGImageDestinationAddImage($0, image, nil) }
    }

    /// A GIF of three frames, 0.2 seconds each, that loops four times.
    func animation(_ name: String = "animation.gif") throws -> URL {
        let url = folder.appending(path: name)
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, 3, nil))
        let loop = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 4]]
        CGImageDestinationSetProperties(destination, loop as CFDictionary)
        for _ in 0..<3 {
            let delay = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.2]]
            CGImageDestinationAddImage(destination, try halves(), delay as CFDictionary)
        }
        try #require(CGImageDestinationFinalize(destination))
        return url
    }

    /// A WebP of one pixel, with a GPS directory in its EXIF if `isLocated`. ImageIO can't write one.
    func webP(_ name: String = "picture.webp", isLocated: Bool) throws -> URL {
        let pixel = try #require(Data(base64Encoded: "UklGRhoAAABXRUJQVlA4TA0AAAAvAAAAEAcQERGIiP4HAA=="))
        var chunks = Data("WEBP".utf8)
        if isLocated {
            chunks += Data("VP8X".utf8) + [10, 0, 0, 0, 0x08, 0, 0, 0] + [0, 0, 0, 0, 0, 0]
        }
        chunks += pixel.dropFirst(12)
        if isLocated {
            chunks += Data("EXIF".utf8) + [UInt8(Self.gpsDirectory.count), 0, 0, 0] + Self.gpsDirectory
        }
        let size = withUnsafeBytes(of: UInt32(chunks.count).littleEndian) { Data($0) }
        let url = folder.appending(path: name)
        try (Data("RIFF".utf8) + size + chunks).write(to: url)
        return url
    }

    /// EXIF that only says the latitude is north.
    private static let gpsDirectory = Data(
        [0x49, 0x49, 0x2A, 0, 8, 0, 0, 0]
            + [1, 0, 0x25, 0x88, 4, 0, 1, 0, 0, 0, 26, 0, 0, 0, 0, 0, 0, 0]
            + [1, 0, 1, 0, 2, 0, 2, 0, 0, 0, 0x4E, 0, 0, 0, 0, 0, 0, 0])

    /// Red on the left and blue on the right, in Display P3 as an iPhone takes pictures.
    private func halves() throws -> CGImage {
        let space = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let context = try #require(
            CGContext(
                data: nil, width: 640, height: 480, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        for (color, left) in [([1, 0, 0, 1], 0), ([0, 0, 1, 1], 320)] as [([CGFloat], Int)] {
            let fill = try #require(CGColor(colorSpace: space, components: color))
            context.setFillColor(fill)
            context.fill(CGRect(x: left, y: 0, width: 320, height: 480))
        }
        return try #require(context.makeImage())
    }

    /// The red and blue picture, on its side, with a location as a camera writes it.
    func cameraPicture(_ name: String, type: UTType) throws -> URL {
        let properties: [CFString: Any] = [
            kCGImagePropertyOrientation: CGImagePropertyOrientation.right.rawValue,
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFModel: "iPhone"],
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 48.8584, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 2.2945, kCGImagePropertyGPSLongitudeRef: "E",
            ] as [CFString: Any],
        ]
        return try write(name, type: type) { destination in
            CGImageDestinationAddImage(destination, try halves(), properties as CFDictionary)
        }
    }

    private func image(_ width: Int, _ height: Int, pixels: Data) throws -> CGImage {
        let provider = try #require(CGDataProvider(data: pixels as CFData))
        return try #require(
            CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider,
                decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    }

    private func write(_ name: String, type: UTType, add: (CGImageDestination) throws -> Void) throws -> URL {
        let url = folder.appending(path: name)
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil))
        try add(destination)
        try #require(CGImageDestinationFinalize(destination))
        return url
    }
}

/// What's in a picture's file, read back on its own rather than through the code under test.
struct PictureReading {
    let type: UTType
    let width: Int
    let height: Int
    let frames: Int
    let orientation: Int
    let colorProfile: String?
    let hasCoordinates: Bool
    let hasGainMap: Bool
    /// The name of every piece of metadata, including in the gain map.
    let tags: Set<String>
    /// The color of a pixel near the left edge, and of one near the right, before the orientation turns them.
    let left: [UInt8]
    let right: [UInt8]
    let pixels: Data

    init(_ url: URL) throws {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let identifier = try #require(CGImageSourceGetType(source))
        type = try #require(UTType(identifier as String))
        frames = CGImageSourceGetCount(source)
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        width = try #require(properties[kCGImagePropertyPixelWidth] as? Int)
        height = try #require(properties[kCGImagePropertyPixelHeight] as? Int)
        orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        colorProfile = properties[kCGImagePropertyProfileName] as? String
        hasCoordinates = properties[kCGImagePropertyGPSDictionary] != nil

        var tags: Set<String> = []
        let gainMap =
            CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kCGImageAuxiliaryDataTypeHDRGainMap)
            as? [CFString: Any]
        hasGainMap = gainMap != nil
        let gainMapMetadata = gainMap?[kCGImageAuxiliaryDataInfoMetadata].map { $0 as CFTypeRef }
        for metadata in [CGImageSourceCopyMetadataAtIndex(source, 0, nil), gainMapMetadata] {
            guard let metadata, CFGetTypeID(metadata) == CGImageMetadataGetTypeID() else {
                continue
            }
            let typed = unsafeDowncast(metadata, to: CGImageMetadata.self)
            CGImageMetadataEnumerateTagsUsingBlock(typed, nil, nil) { path, _ in
                tags.insert(path as String)
                return true
            }
        }
        self.tags = tags

        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var bitmap = Data(count: width * height * 4)
        let (width, height) = (width, height)
        let space = try #require(image.colorSpace)
        try bitmap.withUnsafeMutableBytes { buffer in
            let context = try #require(
                CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: width * 4, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        pixels = bitmap
        let row = width * 4 * (height / 2)
        let (first, last) = (row + width / 8 * 4, row + width * 7 / 8 * 4)
        left = Array(bitmap[first..<(first + 3)])
        right = Array(bitmap[last..<(last + 3)])
    }
}
