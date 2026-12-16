import AVFoundation
import BufferSnapCore
import Foundation
import Testing

/// Where in a video's file a location can be.
enum VideoLocationPlace: CaseIterable {
    /// The QuickTime metadata of the whole file, where an iPhone writes it, or 3GPP's in an MP4.
    case file
    /// The older "©xyz" of the whole file, which other phones write.
    case userData
    /// The QuickTime metadata of the video's track.
    case track
    /// A track of its own, that says where each moment was filmed.
    case timedMetadata
}

extension MediaFixtures {
    /// What every located video says.
    static let coordinates = "+48.8584+002.2945+035.000/"

    /// A 640 × 480 video filmed in portrait, with a tone for sound, and a location in each of `places`. If
    /// `isDetailed`, it barely compresses, so it's large for its length.
    func cameraVideo(
        _ name: String = "IMG_0001.mov",
        places: [VideoLocationPlace] = VideoLocationPlace.allCases,
        seconds: Int = 2,
        isDetailed: Bool = false
    ) async throws -> URL {
        let url = folder.appending(path: name)
        let isMP4 = url.pathExtension == "mp4"
        let writer = try AVAssetWriter(outputURL: url, fileType: isMP4 ? .mp4 : .mov)
        writer.metadata = places.compactMap { place in
            switch place {
            case .file: Self.location(isMP4 ? .identifier3GPUserDataLocation : .quickTimeMetadataLocationISO6709)
            case .userData: Self.location(.quickTimeUserDataLocationISO6709)
            case .track, .timedMetadata: nil
            }
        }
        let frames = Self.frames(isHEVC: !isMP4, isDetailed: isDetailed)
        if places.contains(.track) {
            frames.metadata = [Self.location(.quickTimeMetadataLocationISO6709)]
        }
        let frameWriter = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: frames)
        let sound = AVAssetWriterInput(
            mediaType: .audio,
            outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1])
        writer.add(frames)
        writer.add(sound)
        let timed = places.contains(.timedMetadata) ? try Self.timedLocations() : nil
        if let timed {
            writer.add(timed.assetWriterInput)
        }
        try #require(writer.startWriting())
        writer.startSession(atSourceTime: .zero)

        let framesPerSecond = 10
        let count = seconds * framesPerSecond
        func time(_ index: Int) -> CMTime {
            CMTime(value: CMTimeValue(index), timescale: CMTimeScale(framesPerSecond))
        }
        var feeds = [
            Feed(input: frames, count: count) { index in
                frameWriter.append(try Self.frame(isDetailed: isDetailed), withPresentationTime: time(index))
            },
            Feed(input: sound, count: count) { index in
                sound.append(try Self.sound(at: time(index), samples: 44100 / framesPerSecond))
            },
        ]
        if let timed {
            let item = Self.location(.quickTimeMetadataLocationISO6709, isTimed: true)
            let group = AVTimedMetadataGroup(items: [item], timeRange: CMTimeRange(start: .zero, end: time(count)))
            feeds.append(Feed(input: timed.assetWriterInput, count: 1) { _ in timed.append(group) })
        }
        try await Self.write(feeds, to: writer)
        await writer.finishWriting()
        try #require(writer.status == .completed)
        return url
    }

    private static let timedLocationType = kCMMetadataDataType_QuickTimeMetadataLocation_ISO6709 as String

    private static func location(
        _ identifier: AVMetadataIdentifier,
        isTimed: Bool = false
    ) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.identifier = identifier
        item.value = coordinates as NSString
        item.dataType = isTimed ? timedLocationType : kCMMetadataBaseDataType_UTF8 as String
        // A timed one has to match its track's description, which has no language.
        item.extendedLanguageTag = isTimed ? nil : "und"
        return item
    }

    private static func frames(isHEVC: Bool, isDetailed: Bool) -> AVAssetWriterInput {
        var settings: [String: Any] = [
            AVVideoCodecKey: isHEVC ? AVVideoCodecType.hevc : .h264, AVVideoWidthKey: 640, AVVideoHeightKey: 480,
        ]
        if isDetailed {
            settings[AVVideoCompressionPropertiesKey] = [AVVideoAverageBitRateKey: 12_000_000]
        }
        let frames = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        frames.transform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 480, ty: 0)
        return frames
    }

    private static func timedLocations() throws -> AVAssetWriterInputMetadataAdaptor {
        let specification =
            [
                kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier: AVMetadataIdentifier
                    .quickTimeMetadataLocationISO6709.rawValue,
                kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType: timedLocationType,
            ] as [CFString: Any]
        var description: CMFormatDescription?
        CMMetadataFormatDescriptionCreateWithMetadataSpecifications(
            allocator: nil, metadataType: kCMMetadataFormatType_Boxed,
            metadataSpecifications: [specification] as CFArray, formatDescriptionOut: &description)
        let input = AVAssetWriterInput(
            mediaType: .metadata, outputSettings: nil, sourceFormatHint: description)
        return AVAssetWriterInputMetadataAdaptor(assetWriterInput: input)
    }

    /// What goes into one track, in `count` parts.
    private struct Feed {
        let input: AVAssetWriterInput
        let count: Int
        let append: (Int) throws -> Bool
        var next = 0
    }

    /// Gives each track its next part as soon as it takes one. In a fixed order, the writer can hold one track back to
    /// wait for another, and never finish.
    private static func write(_ feeds: [Feed], to writer: AVAssetWriter) async throws {
        var feeds = feeds
        while !feeds.isEmpty {
            // If it failed, no track is ever ready again.
            try #require(writer.status == .writing)
            for index in feeds.indices where feeds[index].input.isReadyForMoreMediaData {
                try #require(try feeds[index].append(feeds[index].next))
                feeds[index].next += 1
                if feeds[index].next == feeds[index].count {
                    feeds[index].input.markAsFinished()
                }
            }
            feeds.removeAll { $0.next == $0.count }
            try await Task.sleep(for: .milliseconds(1))
        }
    }

    private static func frame(isDetailed: Bool) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 640, 480, kCVPixelFormatType_32BGRA, nil, &buffer)
        let frame = try #require(buffer)
        CVPixelBufferLockBaseAddress(frame, [])
        defer { CVPixelBufferUnlockBaseAddress(frame, []) }
        let (bytes, count) = (CVPixelBufferGetBaseAddress(frame), CVPixelBufferGetDataSize(frame))
        if isDetailed {
            arc4random_buf(bytes, count)
        } else if let bytes {
            memset(bytes, 128, count)
        }
        return frame
    }

    private static func sound(at time: CMTime, samples: Int) throws -> CMSampleBuffer {
        let format = try #require(
            AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 44100, channels: 1, interleaved: true))
        let tone = (0..<samples).map { Int16(8000 * sin(Double($0) * 440 * 2 * .pi / 44100)) }
        var block: CMBlockBuffer?
        let size = samples * MemoryLayout<Int16>.size
        CMBlockBufferCreateWithMemoryBlock(
            allocator: nil, memoryBlock: nil, blockLength: size, blockAllocator: nil, customBlockSource: nil,
            offsetToData: 0, dataLength: size, flags: 0, blockBufferOut: &block)
        let data = try #require(block)
        CMBlockBufferReplaceDataBytes(with: tone, blockBuffer: data, offsetIntoDestination: 0, dataLength: size)
        var buffer: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: nil, dataBuffer: data, formatDescription: format.formatDescription, sampleCount: samples,
            presentationTimeStamp: time, packetDescriptions: nil, sampleBufferOut: &buffer)
        return try #require(buffer)
    }
}

/// What's in a video's file, read back on its own rather than through the code under test.
struct VideoReading {
    let seconds: Double
    let tracks: [AVMediaType]
    let codec: FourCharCode
    let transform: CGAffineTransform
    /// The frames as they're encoded, one after the other.
    let frames: Data
    /// The name of every piece of metadata, of the file and of its tracks.
    let metadata: [String]

    init(_ url: URL) async throws {
        let asset = AVURLAsset(url: url)
        seconds = try await asset.load(.duration).seconds
        let tracks = try await asset.load(.tracks)
        self.tracks = tracks.map(\.mediaType)
        var items = try await asset.load(.metadata)
        for track in tracks {
            items += try await track.load(.metadata)
        }
        metadata = items.compactMap { $0.identifier?.rawValue }

        let video = try #require(tracks.first { $0.mediaType == .video })
        transform = try await video.load(.preferredTransform)
        codec = try #require(try await video.load(.formatDescriptions).first).mediaSubType.rawValue
        frames = try await Self.frames(of: video, in: asset)
    }

    /// Reads them on a thread of its own. `copyNextSampleBuffer()` blocks until AVFoundation has read ahead, and that
    /// never happens while every thread that Swift's tasks share is waiting here, which takes only three readers on a
    /// machine with three cores.
    private static func frames(of track: AVAssetTrack, in asset: AVURLAsset) async throws -> Data {
        // Safe, as only the new thread uses it from here on.
        nonisolated(unsafe) let track = track
        return try await withCheckedThrowingContinuation { continuation in
            Thread.detachNewThread {
                continuation.resume(
                    with: Result {
                        let reader = try AVAssetReader(asset: asset)
                        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
                        reader.add(output)
                        guard reader.startReading() else {
                            throw reader.error ?? AVError(.unknown)
                        }
                        var frames = Data()
                        while let sample = output.copyNextSampleBuffer() {
                            if let block = sample.dataBuffer {
                                frames += try block.dataBytes()
                            }
                        }
                        guard reader.status == .completed else {
                            throw reader.error ?? AVError(.unknown)
                        }
                        return frames
                    })
            }
        }
    }
}

/// Copies the file as it is and calls it done, location included: what an export must never be trusted not to do.
struct KeepingVideoExporter: VideoExporter {
    func export(_ source: URL, to destination: URL, as export: VideoExport) throws {
        try FileManager.default.copyItem(at: source, to: destination)
    }
}

/// Gives back `video`, whatever it's asked to export.
struct FixedVideoExporter: VideoExporter {
    let video: URL

    func export(_ source: URL, to destination: URL, as export: VideoExport) throws {
        try FileManager.default.copyItem(at: video, to: destination)
    }
}

/// Fails like iOS does when it stops an export.
struct StoppedVideoExporter: VideoExporter {
    let error: NSError

    func export(_ source: URL, to destination: URL, as export: VideoExport) throws {
        try Data("half a video".utf8).write(to: destination)
        throw error
    }
}
