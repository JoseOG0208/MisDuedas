import Foundation
import SwiftData
import Testing
@testable import MisDeudas

struct SMSParserTests {
    let pattern = BankPresets.avVillas.pattern

    struct Sample: Sendable {
        let text: String
        let amount: Int
        let merchant: String
        let day: Int, month: Int, hour: Int, minute: Int
    }

    static let samples: [Sample] = [
        .init(text: "AVVillas. 06/12/26 14:56 COMPRA CON TU TARJETA CREDITO 9062 POR $ 419,700 EN BOLD SA EL SECRE",
              amount: 419_700, merchant: "Bold Sa El Secre", day: 6, month: 12, hour: 14, minute: 56),
        .init(text: "AVVillas. 06/12/26 15:26 COMPRA CON TU TARJETA CREDITO 9062 POR $ 47,880 EN FARMATODO LIBERTADORES",
              amount: 47_880, merchant: "Farmatodo Libertadores", day: 6, month: 12, hour: 15, minute: 26),
        .init(text: "AVVillas. 07/12/26 05:33 COMPRA CON TU TARJETA CREDITO 9062 POR $ 143,350 EN AMAZON COM",
              amount: 143_350, merchant: "Amazon Com", day: 7, month: 12, hour: 5, minute: 33),
        .init(text: "AVVillas. 08/12/26 11:55 COMPRA CON TU TARJETA CREDITO 9062 POR $ 40,000 EN COOMEVA",
              amount: 40_000, merchant: "Coomeva", day: 8, month: 12, hour: 11, minute: 55),
        .init(text: "AVVillas. 08/12/26 12:12 COMPRA CON TU TARJETA CREDITO 9062 POR $ 106,000 EN COOMEVA",
              amount: 106_000, merchant: "Coomeva", day: 8, month: 12, hour: 12, minute: 12),
    ]

    @Test("SMS reales de AV Villas", arguments: samples)
    func parsesAVVillas(sample: Sample) throws {
        #expect(SMSParser.matchesKeywords(sample.text, pattern: pattern))
        let parsed = SMSParser.parse(sample.text, pattern: pattern)
        #expect(parsed.amount == sample.amount)
        #expect(parsed.merchant == sample.merchant)
        #expect(parsed.lastFour == "9062")
        let date = try #require(parsed.date)
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        #expect(c.year == 2026)
        #expect(c.month == sample.month)
        #expect(c.day == sample.day)
        #expect(c.hour == sample.hour)
        #expect(c.minute == sample.minute)
    }

    @Test func ignoresNonPurchaseMessages() {
        #expect(!SMSParser.matchesKeywords("AVVillas: Tu codigo de seguridad es 123456", pattern: pattern))
        #expect(!SMSParser.matchesKeywords("Bancolombia: Compraste $10.000 en Exito", pattern: pattern))
    }

    @Test(arguments: [
        ("$ 419,700", 419_700),
        ("1.250.000", 1_250_000),
        ("1,250,000.00", 1_250_000),
        ("125.000,50", 125_001),
        ("$47.880,00", 47_880),
        ("40000", 40_000),
        ("419,700.", 419_700),
    ])
    func parsesAmounts(raw: String, expected: Int) {
        #expect(SMSParser.parseAmount(raw) == expected)
    }

    @Test func fingerprintIgnoresWhitespaceAndCase() {
        let a = "AVVillas. 08/12/26 11:55 COMPRA  CON TU TARJETA\nCREDITO 9062 POR $ 40,000 EN COOMEVA "
        let b = "avvillas. 08/12/26 11:55 compra con tu tarjeta credito 9062 por $ 40,000 en coomeva"
        #expect(SMSParser.fingerprint(a) == SMSParser.fingerprint(b))
    }

    @Test func installmentsRoundToPesos() {
        #expect(Installments.amount(total: 100_000, count: 3) == 33_333)
        #expect(Installments.lastAmount(total: 100_000, count: 3) == 33_334)
        #expect(Installments.amount(total: 50_000, count: 1) == 50_000)
    }

    @Test func clampsDayToEndOfMonth() throws {
        let feb = try #require(Calendar.current.date(from: DateComponents(year: 2027, month: 2, day: 10)))
        let date = DateHelpers.date(day: 31, inMonthOf: feb)
        #expect(Calendar.current.component(.day, from: date) == 28)
    }
}

@MainActor
struct SMSImporterTests {
    @Test func importsAssignsCardAndRejectsDuplicates() throws {
        let container = try DataStore.makeInMemoryContainer()
        let context = container.mainContext
        let preset = BankPresets.avVillas
        context.insert(BankProfile(name: preset.name, presetKey: preset.key, pattern: preset.pattern))
        let card = CreditCard(name: "Visa AV Villas", lastFour: "9062")
        context.insert(card)
        try context.save()

        let sms = "AVVillas. 08/12/26 11:55 COMPRA CON TU TARJETA CREDITO 9062 POR $ 40,000 EN COOMEVA"
        let first = try SMSImporter.register(text: sms, keepUnrecognized: false, context: context)
        guard case .imported(let item) = first else {
            Issue.record("Se esperaba .imported")
            return
        }
        #expect(item.card?.id == card.id)
        #expect(item.parsedAmount == 40_000)
        #expect(item.status == .pending)

        let second = try SMSImporter.register(text: sms + "  ", keepUnrecognized: false, context: context)
        guard case .duplicate = second else {
            Issue.record("Se esperaba .duplicate")
            return
        }

        let otp = try SMSImporter.register(text: "AVVillas: tu clave es 1234", keepUnrecognized: false, context: context)
        guard case .ignored = otp else {
            Issue.record("Se esperaba .ignored")
            return
        }

        let other = try SMSImporter.register(
            text: "AVVillas. 08/12/26 12:12 COMPRA CON TU TARJETA CREDITO 9062 POR $ 106,000 EN COOMEVA",
            keepUnrecognized: false,
            context: context
        )
        guard case .imported(let otherItem) = other else {
            Issue.record("Se esperaba .imported")
            return
        }
        #expect(!otherItem.possibleDuplicate)
        #expect(try context.fetchCount(FetchDescriptor<SMSImport>()) == 2)
    }

    @Test func classifyingSplitCreatesShares() throws {
        let container = try DataStore.makeInMemoryContainer()
        let context = container.mainContext
        let ana = Person(name: "Ana")
        context.insert(ana)
        var draft = PurchaseDraft()
        draft.total = 90_000
        draft.detail = "Mercado"
        draft.ownership = .split
        draft.shares = [ShareDraft(person: ana)]
        draft.splitEqually(includeMe: true)
        #expect(draft.validationMessage == nil)
        let purchase = draft.apply(to: nil, smsImport: nil, context: context)
        try context.save()
        #expect(purchase.othersAmount == 45_000)
        #expect(purchase.myAmount == 45_000)
        #expect(ana.pendingBalance == 45_000)
    }
}
