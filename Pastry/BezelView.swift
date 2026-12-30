import AppKit
import SwiftUI

/// What the bezel shows: where the clip came from, when, its text, and how far
/// through the history it is.
struct BezelView: View {
    /// The panel is sized to this, so the two cannot drift apart.
    static let size = NSSize(width: 520, height: 280)

    let clip: Clip?
    let position: Int
    let count: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            text
            footer
        }
        .padding(20)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
    }

    @ViewBuilder
    private var header: some View {
        if let clip {
            HStack(spacing: 8) {
                if let bundle = clip.appBundleURL {
                    Image(nsImage: AppIcon.image(for: bundle))
                        .resizable()
                        .frame(width: 18, height: 18)
                }
                Text(clip.appName ?? Strings.bezelSourceUnknown.text)
                    .font(.headline)
                Spacer()
                Text(clip.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var text: some View {
        let text = clip?.previewText ?? Strings.bezelClipEmpty.text
        return ScrollView {
            // A line at a time, because a `Text` works out its line breaks
            // from end to end, and only a dozen lines are on screen.
            LazyVStack(alignment: .leading, spacing: 0) {
                let lines = Self.lines(of: text)
                ForEach(lines.indices, id: \.self) { index in
                    // Without a character it would have no height.
                    Text(lines[index].isEmpty ? " " : lines[index])
                }
            }
            .font(.system(.body, design: .monospaced))
            .foregroundStyle(clip == nil ? .secondary : .primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            // To VoiceOver it stays the one text it is.
            .accessibilityRepresentation { Text(text) }
        }
        .frame(maxHeight: .infinity)
    }

    /// Split wherever `Text` starts a new line by itself. Internal for the
    /// tests.
    static func lines(of text: String) -> [Substring] {
        text.split(omittingEmptySubsequences: false) { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }
    }

    @ViewBuilder
    private var footer: some View {
        if count > 0 {
            Text(Strings.bezelPosition.text(position + 1, count))
                .font(.caption)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(.quaternary, in: Capsule())
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}
