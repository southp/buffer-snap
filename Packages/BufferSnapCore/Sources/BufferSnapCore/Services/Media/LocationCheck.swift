import AVFoundation
import Foundation
import ImageIO

/// Reads a finished file back, and says whether it's shown to have no location. Anything it can't read doesn't pass.
///
/// It looks twice, as each way misses something. Apple's frameworks read every kind of metadata, but only in the places
/// they know. The bytes also show what's in a picture's second image, or after its end.
enum LocationCheck {
    static func passes(pictureAt url: URL) -> Bool {
        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            CGImageSourceGetStatus(source) == .statusComplete,
            CGImageSourceGetCount(source) > 0,
            let bytes = try? Data(contentsOf: url, options: .mappedIfSafe)
        else {
            return false
        }
        for index in 0..<CGImageSourceGetCount(source) {
            guard
                let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
                properties[kCGImagePropertyGPSDictionary] == nil
            else {
                return false
            }
            if let metadata = CGImageSourceCopyMetadataAtIndex(source, index, nil), namesAPlace(metadata) {
                return false
            }
        }
        return !pictureMarkers.contains { bytes.range(of: $0) != nil } && !hasGPSDirectory(bytes)
    }

    static func passes(videoAt url: URL) async -> Bool {
        let asset = AVURLAsset(url: url)
        do {
            let tracks = try await asset.load(.tracks)
            // A track of anything else, such as timed metadata or subtitles, can say where each moment was filmed.
            guard
                tracks.contains(where: { $0.mediaType == .video }),
                tracks.allSatisfy({ $0.mediaType == .video || $0.mediaType == .audio })
            else {
                return false
            }
            var items: [AVMetadataItem] = []
            for format in try await asset.load(.availableMetadataFormats) {
                items += try await asset.loadMetadata(for: format)
            }
            for track in tracks {
                for format in try await track.load(.availableMetadataFormats) {
                    items += try await track.loadMetadata(for: format)
                }
            }
            guard !items.contains(where: namesAPlace) else {
                return false
            }
            let bytes = try Data(contentsOf: url, options: .mappedIfSafe)
            guard let described = partsOutsideMediaData(of: bytes) else {
                return false
            }
            return !described.contains { part in
                videoMarkers.contains { bytes.range(of: $0, in: part) != nil }
            }
        } catch {
            return false
        }
    }
}

// MARK: - Names

extension LocationCheck {
    /// In XMP, EXIF and IPTC, besides any name with "gps", "location", "latitude" or "longitude" in it.
    private static let placeTags: Set<String> = [
        "city", "state", "country", "countrycode", "countryname", "provincestate", "sublocation", "worldregion",
    ]

    private static func namesAPlace(_ tag: String) -> Bool {
        let tag = tag.lowercased()
        return placeTags.contains(tag)
            || ["gps", "location", "latitude", "longitude"].contains { tag.contains($0) }
    }

    private static func namesAPlace(_ metadata: CGImageMetadata) -> Bool {
        var found = false
        let options = [kCGImageMetadataEnumerateRecursively: true] as CFDictionary
        CGImageMetadataEnumerateTagsUsingBlock(metadata, nil, options) { _, tag in
            if let name = CGImageMetadataTagCopyName(tag) as String?, namesAPlace(name) {
                found = true
            }
            return !found
        }
        return found
    }

    private static func namesAPlace(_ item: AVMetadataItem) -> Bool {
        let name = (item.identifier?.rawValue ?? "").lowercased()
        // "©xyz" and "loci" are how QuickTime and 3GPP name a location.
        return item.commonKey == .commonKeyLocation
            || ["location", "gps", "xyz", "loci"].contains { name.contains($0) }
    }
}

// MARK: - Bytes

extension LocationCheck {
    private static let pictureMarkers = [
        "GPSLatitude", "GPSLongitude", "GPSPosition", "LocationCreated", "LocationShown", "photoshop:City",
        "com.apple.quicktime.location",
    ].map { Data($0.utf8) }

    private static let videoMarkers =
        ["location", "Location", "GPSLatitude", "GPSLongitude", "loci"].map { Data($0.utf8) }
        + [Data([0xA9]) + Data("xyz".utf8)]

    /// Everything in a QuickTime or MP4 file but its frames and sound, or `nil` if it isn't laid out like one. The
    /// media data is left out because in a long video, its bytes spell a short marker by chance.
    private static func partsOutsideMediaData(of bytes: Data) -> [Range<Int>]? {
        var parts: [Range<Int>] = []
        var start = 0
        while start < bytes.count {
            guard let shortSize = bytes.integer(at: start, length: 4), start + 8 <= bytes.count else {
                return nil
            }
            let size: Int
            switch shortSize {
            case 0:
                // It goes on until the end of the file.
                size = bytes.count - start
            case 1:
                guard let longSize = bytes.integer(at: start + 8, length: 8) else {
                    return nil
                }
                size = longSize
            default:
                size = shortSize
            }
            guard size >= 8, size <= bytes.count - start else {
                return nil
            }
            if bytes[(start + 4)..<(start + 8)] != Data("mdat".utf8) {
                parts.append(start..<(start + size))
            }
            start += size
        }
        return parts
    }

    /// Whether there's EXIF anywhere that points to a GPS directory, including in an image within the image. EXIF is a
    /// small TIFF file, so this looks for the start of one, and reads the list of tags it points to.
    private static func hasGPSDirectory(_ bytes: Data) -> Bool {
        let littleEndian = Data([0x49, 0x49, 0x2A, 0x00])
        let bigEndian = Data([0x4D, 0x4D, 0x00, 0x2A])
        for (header, isLittleEndian) in [(littleEndian, true), (bigEndian, false)] {
            var searched = 0
            while let match = bytes.range(of: header, in: searched..<bytes.count) {
                if hasGPSDirectory(bytes, tiffAt: match.lowerBound, isLittleEndian: isLittleEndian) {
                    return true
                }
                searched = match.upperBound
            }
        }
        return false
    }

    private static func hasGPSDirectory(_ bytes: Data, tiffAt start: Int, isLittleEndian: Bool) -> Bool {
        let gpsTag = 0x8825
        func integer(_ offset: Int, _ length: Int) -> Int? {
            bytes.integer(at: start + offset, length: length, isLittleEndian: isLittleEndian)
        }
        var directory = integer(4, 4)
        // The picture, then its thumbnail. More than a few means it isn't really EXIF.
        for _ in 0..<4 {
            guard let offset = directory, offset >= 8, let count = integer(offset, 2) else {
                return false
            }
            for entry in 0..<count where integer(offset + 2 + entry * 12, 2) == gpsTag {
                return true
            }
            directory = integer(offset + 2 + count * 12, 4)
        }
        return false
    }
}

extension Data {
    /// The unsigned integer of `length` bytes at `offset`, or `nil` if that's past the end, or too large for an `Int`.
    fileprivate func integer(at offset: Int, length: Int, isLittleEndian: Bool = false) -> Int? {
        guard offset >= 0, offset <= count - length else {
            return nil
        }
        let field = self[offset..<(offset + length)]
        let bigEndian = isLittleEndian ? Array(field.reversed()) : Array(field)
        return Int(exactly: bigEndian.reduce(UInt64(0)) { $0 << 8 | UInt64($1) })
    }
}
