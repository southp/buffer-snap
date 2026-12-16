import Foundation

/// Copies a GIF without its metadata, and with its frames, timing and looping byte for byte.
///
/// ImageIO can't do this: it can't copy a GIF without encoding the animation again.
enum GIFMetadata {
    /// The extensions that say how a GIF looks: how often it loops, under both names in use, and its colors. XMP is
    /// another, and the rest are the notes of whatever made it.
    private static let keptApplications = ["NETSCAPE2.0", "ANIMEXTS1.0", "ICCRGBG1012"].map { Data($0.utf8) }

    /// Writes the GIF at `source` to `destination`. Returns `false` if it isn't a GIF that can be read to its end.
    static func remove(from source: URL, to destination: URL) throws -> Bool {
        let bytes = try Data(contentsOf: source, options: .mappedIfSafe)
        guard let kept = keptParts(of: bytes) else {
            return false
        }
        try Data().write(to: destination)
        let file = try FileHandle(forWritingTo: destination)
        defer { try? file.close() }
        for part in kept {
            try file.write(contentsOf: bytes[part])
        }
        // The trailer, which ends the file. Whatever came after it is left out.
        try file.write(contentsOf: Data([0x3B]))
        return true
    }

    /// The header, frames and timing, in order and without the trailer, or `nil` if the blocks don't add up.
    private static func keptParts(of bytes: Data) -> [Range<Int>]? {
        guard bytes.count > 13, bytes.starts(with: Data("GIF8".utf8)) else {
            return nil
        }
        var position = 13 + colorTableSize(bytes[10])
        var kept = [0..<position]
        while position < bytes.count {
            let start = position
            switch bytes[start] {
            case 0x3B:
                return kept
            case 0x2C:
                // A frame: where it goes, its colors if it has its own, the code size, and the pixels.
                guard start + 10 < bytes.count else {
                    return nil
                }
                position = start + 10 + colorTableSize(bytes[start + 9]) + 1
            case 0x21:
                position = start + 2
            default:
                return nil
            }
            guard let end = endOfBlocks(bytes, from: position) else {
                return nil
            }
            if bytes[start] == 0x2C || isKept(extensionAt: start, in: bytes) {
                kept.append(start..<end)
            }
            position = end
        }
        // Without a trailer, which some files lack. Every block before it was whole.
        return kept
    }

    private static func colorTableSize(_ flags: UInt8) -> Int {
        flags & 0x80 == 0 ? 0 : 3 << (Int(flags & 0x07) + 1)
    }

    /// Where a run of blocks ends: each starts with its length, and an empty one is the last.
    private static func endOfBlocks(_ bytes: Data, from start: Int) -> Int? {
        var position = start
        while position < bytes.count {
            let length = Int(bytes[position])
            position += length + 1
            if length == 0 {
                return position
            }
        }
        return nil
    }

    private static func isKept(extensionAt start: Int, in bytes: Data) -> Bool {
        switch bytes[start + 1] {
        case 0xF9:
            // How long the next frame shows, and which color is transparent.
            return true
        case 0xFF:
            let name = (start + 3)..<(start + 14)
            return name.upperBound <= bytes.count && keptApplications.contains(bytes[name])
        default:
            return false
        }
    }
}
