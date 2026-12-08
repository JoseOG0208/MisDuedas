import Foundation
import SwiftData

enum SMSImportOutcome {
    /// Compra reconocida y enviada a la bandeja.
    case imported(SMSImport)
    /// Se guardó en la bandeja pero faltan datos (p. ej. no se encontró el monto).
    case unrecognized(SMSImport)
    /// El mismo SMS ya se había registrado.
    case duplicate
    /// No coincide con ningún banco (OTP, avisos, etc.).
    case ignored
    case empty
}

@MainActor
enum SMSImporter {
    /// Ventana para marcar posibles duplicados con texto distinto (mismo monto, tarjeta y comercio).
    static let duplicateWindow: TimeInterval = 10 * 60

    /// - Parameter keepUnrecognized: si es `true` (pegado manual), guarda el SMS aunque no coincida con ningún banco.
    @discardableResult
    static func register(
        text: String,
        receivedAt: Date = .now,
        keepUnrecognized: Bool,
        context: ModelContext
    ) throws -> SMSImportOutcome {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }

        let hash = SMSParser.fingerprint(trimmed)
        var existing = FetchDescriptor<SMSImport>(predicate: #Predicate { $0.textHash == hash })
        existing.fetchLimit = 1
        if try context.fetchCount(existing) > 0 {
            return .duplicate
        }

        let banks = try context.fetch(FetchDescriptor<BankProfile>(sortBy: [SortDescriptor(\.sortOrder)]))
            .filter(\.isEnabled)
        let bank = banks.first { SMSParser.matchesKeywords(trimmed, pattern: $0.pattern) }
        if bank == nil && !keepUnrecognized {
            return .ignored
        }

        let item = SMSImport(rawText: trimmed, textHash: hash, receivedAt: receivedAt)
        context.insert(item)
        item.bank = bank
        try apply(bank.map { SMSParser.parse(trimmed, pattern: $0.pattern) } ?? ParsedSMS(), to: item, context: context)
        try context.save()

        return item.status == .unrecognized ? .unrecognized(item) : .imported(item)
    }

    /// Vuelve a analizar un SMS pendiente (útil después de ajustar los patrones del banco).
    static func reparse(_ item: SMSImport, context: ModelContext) throws {
        let banks = try context.fetch(FetchDescriptor<BankProfile>(sortBy: [SortDescriptor(\.sortOrder)]))
            .filter(\.isEnabled)
        let bank = banks.first { SMSParser.matchesKeywords(item.rawText, pattern: $0.pattern) }
        item.bank = bank
        try apply(bank.map { SMSParser.parse(item.rawText, pattern: $0.pattern) } ?? ParsedSMS(), to: item, context: context)
        try context.save()
    }

    private static func apply(_ parsed: ParsedSMS, to item: SMSImport, context: ModelContext) throws {
        item.parsedAmount = parsed.amount
        item.parsedMerchant = parsed.merchant
        item.parsedDate = parsed.date
        item.parsedLastFour = parsed.lastFour

        if let lastFour = parsed.lastFour {
            let cards = try context.fetch(FetchDescriptor<CreditCard>())
            item.card = cards.first { $0.lastFour == lastFour }
        } else {
            item.card = nil
        }

        item.status = parsed.amount == nil ? .unrecognized : .pending
        item.possibleDuplicate = try hasSimilar(to: item, context: context)
    }

    private static func hasSimilar(to item: SMSImport, context: ModelContext) throws -> Bool {
        guard let amount = item.parsedAmount else { return false }
        let itemID = item.id
        let candidates = try context.fetch(FetchDescriptor<SMSImport>(
            predicate: #Predicate { $0.parsedAmount == amount && $0.id != itemID }
        ))
        let itemDate = item.parsedDate ?? item.receivedAt
        let itemMerchant = MerchantKey.make(item.parsedMerchant ?? "")
        return candidates.contains { other in
            other.parsedLastFour == item.parsedLastFour
                && MerchantKey.make(other.parsedMerchant ?? "") == itemMerchant
                && abs((other.parsedDate ?? other.receivedAt).timeIntervalSince(itemDate)) <= duplicateWindow
        }
    }

    /// Marca el SMS como clasificado y recuerda la categoría para ese comercio.
    static func markClassified(_ item: SMSImport, purchase: Purchase, context: ModelContext) {
        item.status = .classified
        item.purchase = purchase
        guard let merchant = item.parsedMerchant, let categoryID = purchase.category?.id else { return }
        let key = MerchantKey.make(merchant)
        let descriptor = FetchDescriptor<MerchantRule>(predicate: #Predicate { $0.merchantKey == key })
        if let rule = try? context.fetch(descriptor).first {
            rule.categoryID = categoryID
            rule.updatedAt = .now
        } else {
            context.insert(MerchantRule(merchantKey: key, categoryID: categoryID))
        }
    }

    static func suggestedCategory(for merchant: String?, context: ModelContext) -> SpendCategory? {
        guard let merchant else { return nil }
        let key = MerchantKey.make(merchant)
        let descriptor = FetchDescriptor<MerchantRule>(predicate: #Predicate { $0.merchantKey == key })
        guard let categoryID = (try? context.fetch(descriptor).first)?.categoryID else { return nil }
        let categories = FetchDescriptor<SpendCategory>(predicate: #Predicate { $0.id == categoryID })
        return try? context.fetch(categories).first
    }
}
