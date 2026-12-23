import Foundation

extension LocalizedStringResource {
    /// The text in `locale`, for where a `String` is needed. `String(localized:)` alone goes by the iPhone's language,
    /// and a view goes by its environment's locale, which a snapshot sets.
    func text(in locale: Locale) -> String {
        var resource = self
        resource.locale = locale
        return String(localized: resource)
    }
}
