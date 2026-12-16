import AVFoundation
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

/// Small real pictures and videos, made as a test needs them, in a folder of their own.
struct MediaFixtures {
    let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "media-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func remove() {
        try? FileManager.default.removeItem(at: folder)
    }

    /// A picture of `width` × `height`, with a location in its metadata, as a camera writes one.
    func picture(
        _ name: String = "picture.jpg",
        type: UTType = .jpeg,
        width: Int = 640,
        height: Int = 480,
        orientation: CGImagePropertyOrientation = .up,
        frames: Int = 1
    ) throws -> URL {
        let url = folder.appending(path: name)
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, frames, nil))
        let properties: [CFString: Any] = [
            kCGImagePropertyOrientation: orientation.rawValue,
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 48.8584, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 2.2945, kCGImagePropertyGPSLongitudeRef: "E",
            ] as [CFString: Any],
        ]
        for _ in 0..<frames {
            CGImageDestinationAddImage(destination, try image(width, height), properties as CFDictionary)
        }
        try #require(CGImageDestinationFinalize(destination))
        return url
    }

    /// A video of one color that lasts `seconds`.
    func video(_ name: String = "video.mov", seconds: Int = 2) async throws -> URL {
        let url = folder.appending(path: name)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 640, AVVideoHeightKey: 480,
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input)
        writer.add(input)
        try #require(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 640, 480, kCVPixelFormatType_32BGRA, nil, &buffer)
        let frame = try #require(buffer)
        for second in 0..<seconds {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(1))
            }
            try #require(adaptor.append(frame, withPresentationTime: CMTime(value: CMTimeValue(second), timescale: 1)))
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(seconds), timescale: 1))
        await writer.finishWriting()
        try #require(writer.status == .completed)
        return url
    }

    /// A file that isn't what its name says.
    func broken(_ name: String) throws -> URL {
        let url = folder.appending(path: name)
        try Data("not a picture".utf8).write(to: url)
        return url
    }

    private func image(_ width: Int, _ height: Int) throws -> CGImage {
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(red: 0.9, green: 0.4, blue: 0.2, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try #require(context.makeImage())
    }
}

/// What ImageIO reads from a picture's data.
struct PictureProperties {
    let width: Int
    let height: Int
    let hasLocation: Bool

    init(_ data: Data) throws {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        width = try #require(properties[kCGImagePropertyPixelWidth] as? Int)
        height = try #require(properties[kCGImagePropertyPixelHeight] as? Int)
        hasLocation = properties[kCGImagePropertyGPSDictionary] != nil
    }
}
