#if DEBUG
import Foundation
import SwiftData

/// Datos de demostración para el simulador. Solo en compilaciones DEBUG y con el argumento `-demoData`.
@MainActor
enum DemoData {
    static func loadIfRequested(_ context: ModelContext) {
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "-tab"), index + 1 < args.count {
            switch args[index + 1] {
            case "purchases": Router.shared.selectedTab = .purchases
            case "people": Router.shared.selectedTab = .people
            case "cards": Router.shared.selectedTab = .cards
            case "settings": Router.shared.selectedTab = .settings
            case "inbox": Router.shared.handle(route: "inbox")
            default: break
            }
        }
        guard args.contains("-demoData"),
              ((try? context.fetchCount(FetchDescriptor<Purchase>())) ?? 0) == 0
        else { return }

        let categories = (try? context.fetch(FetchDescriptor<SpendCategory>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
        let visa = CreditCard(name: "Visa AV Villas", lastFour: "9062", cutoffDay: 25, paymentDay: 10, colorHex: "#0A84FF")
        let master = CreditCard(name: "Mastercard Falabella", lastFour: "4410", cutoffDay: 15, paymentDay: 31, colorHex: "#34C759")
        context.insert(visa)
        context.insert(master)
        let ana = Person(name: "Ana María")
        let juan = Person(name: "Juan Pablo")
        context.insert(ana)
        context.insert(juan)

        let calendar = Calendar.current
        func date(_ monthsAgo: Int, _ day: Int) -> Date {
            let base = calendar.date(byAdding: .month, value: -monthsAgo, to: DateHelpers.startOfMonth(.now)) ?? .now
            return calendar.date(byAdding: .day, value: day - 1, to: base) ?? base
        }

        let items: [(String, Int, Int, CreditCard, Int, Int, Person?, Int)] = [
            ("Éxito", 0, 3, visa, 285_400, 1, nil, 0),
            ("Farmatodo", 0, 5, visa, 47_880, 1, ana, 47_880),
            ("Amazon", 1, 7, master, 1_143_350, 6, juan, 600_000),
            ("Crepes & Waffles", 1, 12, visa, 186_000, 1, ana, 93_000),
            ("Uber", 2, 9, master, 32_500, 1, nil, 0),
            ("Cine Colombia", 2, 20, visa, 96_000, 1, juan, 48_000),
            ("Falabella", 3, 2, master, 520_000, 3, nil, 0),
            ("Rappi", 4, 15, visa, 64_900, 1, nil, 0),
            ("Coomeva", 5, 8, visa, 146_000, 1, ana, 146_000),
        ]
        for (index, item) in items.enumerated() {
            let purchase = Purchase(date: date(item.1, item.2), detail: item.0, totalAmount: item.4, installments: item.5)
            context.insert(purchase)
            purchase.card = item.3
            if item.7 < item.4 { purchase.category = categories.isEmpty ? nil : categories[index % categories.count] }
            if let person = item.6 {
                let share = PurchaseShare(amount: item.7, isPaid: index == 8)
                context.insert(share)
                share.person = person
                share.purchase = purchase
            }
        }

        _ = try? SMSImporter.register(
            text: "AVVillas. 08/12/26 11:55 COMPRA CON TU TARJETA CREDITO 9062 POR $ 40,000 EN COOMEVA",
            keepUnrecognized: false,
            context: context
        )
        _ = try? SMSImporter.register(
            text: "AVVillas. 07/12/26 05:33 COMPRA CON TU TARJETA CREDITO 9062 POR $ 143,350 EN AMAZON COM",
            keepUnrecognized: false,
            context: context
        )
        try? context.save()
    }
}
#endif
