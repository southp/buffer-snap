import Foundation
import Testing

extension Bundle {
    /// One of the app's extensions, as it's embedded in the test host.
    static func appExtension(_ name: String) throws -> Bundle {
        let url = try #require(Bundle.main.builtInPlugInsURL?.appendingPathComponent("\(name).appex"))
        return try #require(Bundle(url: url))
    }
}
