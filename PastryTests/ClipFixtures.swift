import CryptoKit
import Foundation
@testable import Pastry

extension Clip {
    /// One builder for every suite, so a new `Clip` field is one edit.
    ///
    /// The same text gives the same id unless one is passed, so a suite can
    /// name a clip in the history by building it again.
    static func fixture(
        _ text: String,
        app: String? = "Safari",
        bundleURL: URL? = nil,
        at seconds: TimeInterval = 0,
        id: UUID? = nil
    ) -> Clip {
        Clip(
            id: id ?? UUID(derivedFrom: text),
            text: text,
            source: SourceApp(name: app, bundleURL: bundleURL),
            date: Date(timeIntervalSince1970: seconds)
        )
    }
}

private extension UUID {
    init(derivedFrom text: String) {
        self = Insecure.MD5.hash(data: Data(text.utf8)).withUnsafeBytes { $0.loadUnaligned(as: UUID.self) }
    }
}
