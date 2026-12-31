import AppIntents
import Foundation

struct DeleteClippingsIntent: AppIntent {
    static let title = LocalizedStringResource("intent.delete.title", defaultValue: "Delete Clippings")
    static let description = IntentDescription(
        LocalizedStringResource(
            "intent.delete.description", defaultValue: "Deletes clippings from Pastry’s history. Asks first."
        )
    )
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication

    @Parameter(
        title: LocalizedStringResource("intent.delete.clippings.title", defaultValue: "Clippings"),
        description: LocalizedStringResource(
            "intent.delete.clippings.description", defaultValue: "The clippings to delete"
        )
    )
    var clippings: [ClippingEntity]

    @Dependency private var actions: ClippingActions

    static var parameterSummary: some ParameterSummary {
        Summary("Delete \(\.$clippings)")
    }

    func perform() async throws -> some IntentResult {
        let ids = Set(clippings.map(\.id))
        // A search before this one may have found nothing.
        guard !ids.isEmpty else { return .result() }
        try await requestConfirmation(
            actionName: .custom(
                acceptLabel: LocalizedStringResource("intent.delete.confirm.button", defaultValue: "Delete"),
                acceptAlternatives: [],
                denyLabel: LocalizedStringResource("history.cancel.button", defaultValue: "Cancel"),
                denyAlternatives: [],
                destructive: true
            ),
            dialog: IntentDialog(LocalizedStringResource(
                "intent.delete.confirm.question", defaultValue: "Delete \(ids.count) clippings? This can’t be undone."
            ))
        )
        await actions.delete(ids)
        return .result()
    }
}
