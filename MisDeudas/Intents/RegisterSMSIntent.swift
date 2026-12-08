import AppIntents
import SwiftData

/// Acción de Atajos: recibe el texto de un SMS del banco y lo deja en la bandeja "Por clasificar".
/// Vive dentro de la app (no en una extensión), así que comparte la base de datos sin App Groups.
struct RegisterPurchaseSMSIntent: AppIntent {
    static var title: LocalizedStringResource = "Registrar SMS de compra"
    static var description = IntentDescription(
        "Analiza el texto de un SMS del banco y deja la compra en la bandeja «Por clasificar» de Mis Deudas."
    )
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Texto del mensaje", inputOptions: String.IntentInputOptions(multiline: true))
    var messageText: String

    static var parameterSummary: some ParameterSummary {
        Summary("Registrar SMS \(\.$messageText)")
    }

    init() {}

    init(messageText: String) {
        self.messageText = messageText
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        SettingsKeys.registerDefaults()
        let context = DataStore.container.mainContext
        Seeder.seedIfNeeded(context)

        switch try SMSImporter.register(text: messageText, keepUnrecognized: false, context: context) {
        case .imported(let item):
            await NotificationScheduler.shared.notifyImported(item)
            let amount = Money.format(item.parsedAmount ?? 0)
            let merchant = item.parsedMerchant ?? String(localized: "Comercio desconocido")
            return .result(dialog: "Compra de \(amount) en \(merchant) lista para clasificar.")
        case .unrecognized(let item):
            await NotificationScheduler.shared.notifyImported(item)
            return .result(dialog: "No reconocí el monto. Revisa el SMS en la bandeja.")
        case .duplicate:
            return .result(dialog: "Este SMS ya estaba registrado.")
        case .ignored:
            return .result(dialog: "El mensaje no parece una compra de un banco configurado.")
        case .empty:
            return .result(dialog: "El mensaje está vacío.")
        }
    }
}

struct MisDeudasShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: RegisterPurchaseSMSIntent(),
            phrases: [
                "Registrar SMS de compra en \(.applicationName)",
                "Registrar compra en \(.applicationName)",
            ],
            shortTitle: "Registrar SMS",
            systemImageName: "message.badge.filled.fill"
        )
    }
}
