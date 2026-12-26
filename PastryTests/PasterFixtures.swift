import Foundation
@testable import Pastry

extension Paster {
    /// Records what a paster did to the system, in order.
    ///
    /// Shared by more than one suite, which is why it lives here rather than
    /// `private` inside one of them.
    @MainActor
    final class Recorder {
        var steps: [String] = []
        var written: [String] = []
        var trustRequests = 0
        var focusTargets: [pid_t?] = []
        /// What the write closure should run while it is inside the write.
        /// Settable after the paster is built, which is how a hook that needs
        /// the paster itself gets hold of it.
        var duringWrite: (@MainActor () async -> Void)?
    }

    /// One builder for every suite, so a new injected effect is one edit.
    ///
    /// `duringWrite` runs inside the write, which suspends because it reads
    /// the pasteboard first — the same idiom as `FakeClipboard.duringRead`.
    ///
    /// It is consumed on first use, which is not idle tidiness: correct code
    /// never reaches a second write from inside the first, because the paste
    /// a hook starts is refused before writing. A regression that let it
    /// through would run the hook again and start another paste, and so on —
    /// hanging the run instead of failing it, which is the opposite of what a
    /// mutation check is for.
    @MainActor
    static func fixture(
        isTrusted: @escaping () -> Bool = { true },
        pastesImmediately: @escaping () -> Bool = { true },
        recorder: Recorder,
        keystrokeSucceeds: Bool = true,
        delay: Duration = .zero,
        frontmostAppPID: @escaping () -> pid_t? = { nil },
        isWindowOpen: @escaping () -> Bool = { false },
        duringWrite: (@MainActor () async -> Void)? = nil
    ) -> Paster {
        recorder.duringWrite = duringWrite
        return Paster(
            write: { text in
                recorder.steps.append("write")
                recorder.written.append(text)
                guard let hook = recorder.duringWrite else { return }
                recorder.duringWrite = nil
                await hook()
            },
            pastesImmediately: pastesImmediately,
            frontmostAppPID: frontmostAppPID,
            isWindowOpen: isWindowOpen,
            yieldFocus: { target in
                recorder.steps.append("yieldFocus")
                recorder.focusTargets.append(target)
            },
            sendPaste: {
                recorder.steps.append("sendPaste")
                return keystrokeSucceeds
            },
            isTrusted: isTrusted,
            requestTrust: { recorder.trustRequests += 1 },
            delay: delay
        )
    }
}
