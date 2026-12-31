import AppIntents
import CoreTransferable
import Foundation

// The names of the types and their properties are stored in people's shortcuts: once released, they must stay.
// Xcode reads the texts from the source, so they are literals here and not in `Strings`.

/// A clipping in Shortcuts. Given to an action that takes text, it is its text.
struct ClippingEntity: AppEntity, Transferable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("intent.clipping.name", defaultValue: "Clipping")
    )
    static let defaultQuery = ClippingQuery()
    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: \.text)
    }

    let id: UUID

    @Property(title: LocalizedStringResource("intent.clipping.text", defaultValue: "Text"))
    var text: String

    @Property(title: LocalizedStringResource("intent.clipping.app", defaultValue: "App"))
    var app: String?

    @Property(title: LocalizedStringResource("intent.clipping.date", defaultValue: "Date Copied"))
    var date: Date

    private let title: String

    init(_ clip: Clip) {
        id = clip.id
        title = clip.singleLine(limit: 80)
        text = clip.text
        app = clip.appName
        date = clip.date
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: app.map { "\($0)" })
    }
}

/// Makes the action that finds clippings, with its filters.
struct ClippingQuery: EnumerableEntityQuery {
    static let findIntentDescription: IntentDescription? = IntentDescription(
        LocalizedStringResource(
            "intent.find.description",
            defaultValue: "Finds clippings in Pastry’s history, by their text, the app they were copied from, or the date."
        )
    )

    @Dependency private var actions: ClippingActions

    func allEntities() async -> [ClippingEntity] {
        await actions.clips().map(ClippingEntity.init)
    }

    func entities(for identifiers: [UUID]) async -> [ClippingEntity] {
        let wanted = Set(identifiers)
        return await actions.clips().filter { wanted.contains($0.id) }.map(ClippingEntity.init)
    }
}
