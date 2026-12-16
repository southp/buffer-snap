import AVFoundation
import ImageIO
import UniformTypeIdentifiers

/// Generated files to upload, so nobody's own pictures leave the iPhone: Buffer keeps their location, at links anyone
/// can open (#158).
enum SpikeSample: String, CaseIterable, Sendable {
    case picture
    case video

    var name: String {
        self == .picture ? "sample.jpg" : "sample.mp4"
    }

    func url() throws -> URL {
        try SpikeFolder.folder("samples").appending(path: name)
    }

    /// Makes the files that aren't there yet.
    static func makeAll() async {
        do {
            if try !FileManager.default.fileExists(atPath: picture.url().path(percentEncoded: false)) {
                try makePicture(at: picture.url())
                SpikeLog.write("samples: picture of \(SpikeFolder.megabytes(try picture.url()).short) MB ready")
            }
            if try !FileManager.default.fileExists(atPath: video.url().path(percentEncoded: false)) {
                try await makeVideo(at: video.url())
                SpikeLog.write("samples: video of \(SpikeFolder.megabytes(try video.url()).short) MB ready")
            }
        } catch {
            SpikeLog.write("samples: FAILED: \(spikeDescription(of: error))")
        }
    }

    /// Noise doesn't compress, which makes a big file out of few pixels.
    private static func makePicture(at url: URL) throws {
        let (width, height) = (2400, 1800)
        var bytes = Data(count: width * height * 4)
        bytes.withUnsafeMutableBytes { buffer in
            arc4random_buf(buffer.baseAddress, buffer.count)
        }
        guard let provider = CGDataProvider(data: bytes as CFData),
            let image = CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
            let destination = CGImageDestinationCreateWithURL(
                url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(
            destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw CocoaError(.fileWriteUnknown)
        }
    }

    /// Two seconds of plain color, padded to 95 MB with a `free` box, which players skip.
    private static func makeVideo(at url: URL) async throws {
        let draft = url.deletingLastPathComponent().appending(path: "draft.mp4")
        try? FileManager.default.removeItem(at: draft)
        let writer = try AVAssetWriter(outputURL: draft, fileType: .mp4)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 1280, AVVideoHeightKey: 720,
            ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        guard writer.startWriting() else {
            throw writer.error ?? CocoaError(.fileWriteUnknown)
        }
        writer.startSession(atSourceTime: .zero)
        var frame: CVPixelBuffer?
        CVPixelBufferCreate(nil, 1280, 720, kCVPixelFormatType_32BGRA, nil, &frame)
        guard let frame else {
            throw CocoaError(.fileWriteUnknown)
        }
        for index in 0..<60 {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(5))
            }
            CVPixelBufferLockBaseAddress(frame, [])
            memset(
                CVPixelBufferGetBaseAddress(frame), Int32(index * 4),
                CVPixelBufferGetBytesPerRow(frame) * CVPixelBufferGetHeight(frame))
            CVPixelBufferUnlockBaseAddress(frame, [])
            adaptor.append(frame, withPresentationTime: CMTime(value: CMTimeValue(index), timescale: 30))
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw writer.error ?? CocoaError(.fileWriteUnknown)
        }
        try pad(draft, to: 95_000_000)
        try FileManager.default.moveItem(at: draft, to: url)
    }

    private static func pad(_ url: URL, to size: Int) throws {
        let file = try FileHandle(forWritingTo: url)
        let length = try file.seekToEnd()
        let box = size - Int(length)
        var bytes = Data(count: box)
        bytes.withUnsafeMutableBytes { buffer in
            arc4random_buf(buffer.baseAddress, buffer.count)
        }
        let header = withUnsafeBytes(of: UInt32(box).bigEndian) { Data($0) } + Data("free".utf8)
        bytes.replaceSubrange(0..<8, with: header)
        try file.write(contentsOf: bytes)
        try file.close()
    }
}

/// Domain and code only, as a description can hold a file's name or a URL.
func spikeDescription(of error: any Error) -> String {
    let error = error as NSError
    return "\(error.domain) \(error.code)"
}
