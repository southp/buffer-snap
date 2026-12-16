import Foundation

/// What came with one share: the pictures and videos, in the order they were selected, and whether there's more.
@MainActor
public struct SharedContents {
    public let items: [any SharedItem]
    /// Something is neither a picture nor a video, such as the link or the text that some apps share along.
    public let leavesSomethingOut: Bool

    public init(_ providers: [NSItemProvider], encodeImage: @escaping SharedFile.ImageEncoder) {
        items = providers.compactMap { ProvidedItem($0, encodeImage: encodeImage) }
        leavesSomethingOut = items.count < providers.count
    }
}
