import AppKit
import SwiftUI

/// A clipping's text, to read and select, and to edit once asked to.
///
/// An `NSTextView` because it lays out only what is on screen, which matters
/// for a clipping of several megabytes, and because every substitution can be
/// turned off: clippings are often code, and curly quotes would break it.
struct ClipTextView: NSViewRepresentable {
    let text: String
    let isEditing: Bool
    let onChange: (String) -> Void
    let onCancel: () -> Void

    func makeNSView(context: Context) -> NSScrollView {
        let textView = PlainTextView(usingTextLayoutManager: true)
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticTextCompletionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.smartInsertDeleteEnabled = false
        textView.inlinePredictionType = .no
        textView.writingToolsBehavior = .none
        textView.font = .monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        textView.textColor = .labelColor
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 11, height: 12)
        textView.isVerticallyResizable = true
        textView.autoresizingMask = .width
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.delegate = context.coordinator

        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? PlainTextView else { return }
        context.coordinator.onChange = onChange
        textView.onCancel = isEditing ? onCancel : nil

        // While editing, the text view is ahead of everything else.
        if !isEditing, context.coordinator.shown?.hasSameBytes(as: text) != true {
            // Only if it has to be: setting it scrolls back to the top.
            if !(textView.string as NSString).isEqual(to: text) { textView.string = text }
            context.coordinator.shown = text
            context.coordinator.undoManager.removeAllActions()
        }
        if textView.isEditable != isEditing {
            textView.isEditable = isEditing
            if isEditing { textView.window?.makeFirstResponder(textView) }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var onChange: ((String) -> Void)?
        /// The clipping's text, while the text view shows just that. Kept
        /// because comparing with the text view's own copies all of it.
        var shown: String?
        /// Of its own, so that nothing can be undone once editing has ended.
        let undoManager = UndoManager()

        func undoManager(for view: NSTextView) -> UndoManager? { undoManager }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            shown = nil
            onChange?(textView.string)
        }
    }

    final class PlainTextView: NSTextView {
        var onCancel: (() -> Void)?

        /// Escape, which would otherwise offer to complete the word.
        override func cancelOperation(_ sender: Any?) {
            onCancel?()
        }
    }
}
