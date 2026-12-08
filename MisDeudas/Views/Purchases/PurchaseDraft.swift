import Foundation
import SwiftData

enum Ownership: String, CaseIterable, Identifiable {
    case mine, other, split
    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .mine: "Mía"
        case .other: "De otra persona"
        case .split: "Dividida"
        }
    }

    var symbol: String {
        switch self {
        case .mine: "person.fill"
        case .other: "person.fill.questionmark"
        case .split: "person.2.fill"
        }
    }
}

struct ShareDraft: Identifiable {
    var id = UUID()
    var person: Person?
    var amount = 0
    var isPaid = false
    var paidAt: Date?
}

/// Estado editable del formulario de compra (no toca SwiftData hasta guardar).
struct PurchaseDraft {
    var date = Date()
    var detail = ""
    var card: CreditCard?
    var total = 0
    var installments = 1
    var category: SpendCategory?
    var notes = ""
    var ownership: Ownership = .mine
    var single = ShareDraft()
    var shares: [ShareDraft] = []

    init() {}

    init(purchase: Purchase?, smsImport: SMSImport?) {
        if let purchase {
            date = purchase.date
            detail = purchase.detail
            card = purchase.card
            total = purchase.totalAmount
            installments = max(1, purchase.installments)
            category = purchase.category
            notes = purchase.notes
            let existing = purchase.shares
                .sorted { ($0.person?.name ?? "") < ($1.person?.name ?? "") }
                .map { ShareDraft(id: $0.id, person: $0.person, amount: $0.amount, isPaid: $0.isPaid, paidAt: $0.paidAt) }
            if existing.isEmpty {
                ownership = .mine
            } else if existing.count == 1 && existing[0].amount == purchase.totalAmount {
                ownership = .other
                single = existing[0]
            } else {
                ownership = .split
                shares = existing
            }
        } else if let smsImport {
            date = smsImport.parsedDate ?? smsImport.receivedAt
            detail = smsImport.parsedMerchant ?? ""
            card = smsImport.card
            total = smsImport.parsedAmount ?? 0
        }
    }

    var othersTotal: Int {
        switch ownership {
        case .mine: 0
        case .other: total
        case .split: shares.reduce(0) { $0 + $1.amount }
        }
    }

    var myAmount: Int { total - othersTotal }

    var validationMessage: LocalizedStringResource? {
        if total <= 0 { return "Ingresa el monto total." }
        if detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Escribe una descripción." }
        switch ownership {
        case .mine:
            return nil
        case .other:
            return single.person == nil ? "Elige la persona." : nil
        case .split:
            if shares.isEmpty { return "Agrega al menos una persona." }
            if shares.contains(where: { $0.person == nil }) { return "Elige la persona en cada parte." }
            if shares.contains(where: { $0.amount <= 0 }) { return "Cada parte debe tener un monto." }
            let ids = shares.compactMap { $0.person?.id }
            if Set(ids).count != ids.count { return "Una persona aparece dos veces." }
            if othersTotal > total { return "Las partes de otros superan el total." }
            return nil
        }
    }

    var finalShares: [ShareDraft] {
        switch ownership {
        case .mine:
            return []
        case .other:
            var share = single
            share.amount = total
            return [share]
        case .split:
            return shares
        }
    }

    /// Reparte el total en partes iguales. La diferencia del redondeo queda para mí (o para el primero).
    mutating func splitEqually(includeMe: Bool) {
        guard !shares.isEmpty, total > 0 else { return }
        let parts = shares.count + (includeMe ? 1 : 0)
        let each = total / parts
        for index in shares.indices {
            shares[index].amount = each
        }
        if !includeMe {
            shares[0].amount += total - each * parts
        }
    }

    /// Escribe el borrador en SwiftData. Devuelve la compra guardada.
    @MainActor
    func apply(to existing: Purchase?, smsImport: SMSImport?, context: ModelContext) -> Purchase {
        let purchase: Purchase
        if let existing {
            purchase = existing
        } else {
            purchase = Purchase()
            context.insert(purchase)
        }
        purchase.date = date
        purchase.detail = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        purchase.card = card
        purchase.totalAmount = total
        purchase.installments = max(1, installments)
        purchase.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        purchase.category = myAmount > 0 ? category : nil

        let target = finalShares
        let current = purchase.shares
        for share in current where !target.contains(where: { $0.id == share.id }) {
            context.delete(share)
        }
        for draft in target {
            if let share = current.first(where: { $0.id == draft.id }) {
                share.person = draft.person
                share.amount = draft.amount
                if share.isPaid != draft.isPaid { share.setPaid(draft.isPaid) }
            } else {
                let share = PurchaseShare(id: draft.id, amount: draft.amount, isPaid: draft.isPaid, paidAt: draft.isPaid ? .now : nil)
                context.insert(share)
                share.person = draft.person
                share.purchase = purchase
            }
        }

        if let smsImport {
            purchase.sourceRaw = PurchaseSource.sms.rawValue
            SMSImporter.markClassified(smsImport, purchase: purchase, context: context)
        }
        return purchase
    }
}
