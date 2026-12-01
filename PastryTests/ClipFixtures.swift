import Foundation
@testable import Pastry

extension Clip {
    /// One builder for every suite, so a new `Clip` field is one edit.
    static func fixture(
        _ text: String,
        app: String? = "Safari",
        bundleURL: URL? = nil,
        at seconds: TimeInterval = 0
    ) -> Clip {
        Clip(
            text: text,
            source: SourceApp(name: app, bundleURL: bundleURL),
            date: Date(timeIntervalSince1970: seconds)
        )
    }
}
