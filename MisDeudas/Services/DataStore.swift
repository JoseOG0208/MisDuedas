import Foundation
import SwiftData

@MainActor
enum DataStore {
    static let schema = Schema([
        CreditCard.self,
        SpendCategory.self,
        Person.self,
        Purchase.self,
        PurchaseShare.self,
        BankProfile.self,
        SMSImport.self,
        MerchantRule.self,
    ])

    /// Contenedor único compartido por la app y el App Intent (mismo proceso, sin App Groups).
    static let container: ModelContainer = {
        do {
            let configuration = ModelConfiguration("MisDeudas", schema: schema)
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("No se pudo abrir la base de datos: \(error)")
        }
    }()

    static func makeInMemoryContainer() throws -> ModelContainer {
        try ModelContainer(for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
    }
}

extension ModelContext {
    /// Guarda y reprograma las notificaciones locales.
    @MainActor
    func saveAndRefresh() {
        do {
            try save()
        } catch {
            print("Error al guardar: \(error)")
        }
        let context = self
        Task { @MainActor in
            await NotificationScheduler.shared.reschedule(context: context)
        }
    }
}

@MainActor
enum Seeder {
    static func seedIfNeeded(_ context: ModelContext, defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: SettingsKeys.didSeed) else { return }

        if ((try? context.fetchCount(FetchDescriptor<SpendCategory>())) ?? 0) == 0 {
            let seed: [(String, String, String)] = [
                (String(localized: "Mercado"), "cart.fill", "#34C759"),
                (String(localized: "Restaurantes"), "fork.knife", "#FF9F0A"),
                (String(localized: "Transporte"), "car.fill", "#0A84FF"),
                (String(localized: "Salud"), "cross.case.fill", "#FF375F"),
                (String(localized: "Hogar"), "house.fill", "#AC8E68"),
                (String(localized: "Entretenimiento"), "tv.fill", "#BF5AF2"),
                (String(localized: "Compras en línea"), "bag.fill", "#5E5CE6"),
                (String(localized: "Otros"), "tag.fill", "#8E8E93"),
            ]
            for (index, item) in seed.enumerated() {
                context.insert(SpendCategory(name: item.0, symbol: item.1, colorHex: item.2, sortOrder: index))
            }
        }

        if ((try? context.fetchCount(FetchDescriptor<BankProfile>())) ?? 0) == 0 {
            for (index, preset) in BankPresets.all.enumerated() {
                context.insert(BankProfile(name: preset.name, presetKey: preset.key, pattern: preset.pattern, sortOrder: index))
            }
        }

        try? context.save()
        defaults.set(true, forKey: SettingsKeys.didSeed)
    }
}
