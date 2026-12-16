import BufferSnapCore
import Foundation

extension MediaCounts {
    /// What there is, for the row's title and for VoiceOver: "3 pictures, 1 video". Empty if there's nothing.
    ///
    /// One of a kind has a sentence of its own, as everywhere in the app. A language with more plurals than that gets
    /// them from the other sentence, in its String Catalog (#100). The list's commas follow the language too.
    func text(locale: Locale) -> String {
        var parts: [String] = []
        if pictures > 0 {
            parts.append(
                pictures == 1
                    ? String(localized: "1 picture", locale: locale)
                    : String(localized: "\(pictures) pictures", locale: locale)
            )
        }
        if gifs > 0 {
            parts.append(
                gifs == 1
                    ? String(localized: "1 GIF", locale: locale)
                    : String(localized: "\(gifs) GIFs", locale: locale)
            )
        }
        if videos > 0 {
            parts.append(
                videos == 1
                    ? String(localized: "1 video", locale: locale)
                    : String(localized: "\(videos) videos", locale: locale)
            )
        }
        return parts.formatted(.list(type: .and, width: .narrow).locale(locale))
    }
}
