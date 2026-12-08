import Foundation
import SwiftData

// MARK: - Tarjeta de crédito

@Model
final class CreditCard {
    var id: UUID = UUID()
    var name: String = ""
    /// Últimos 4 dígitos. Se usan para asignar automáticamente las compras que llegan por SMS.
    var lastFour: String = ""
    var cutoffDay: Int = 1
    var paymentDay: Int = 15
    var colorHex: String = "#0A84FF"
    var notifyPayment: Bool = true
    var notifyDaysBefore: Int = 3
    var createdAt: Date = Date()

    @Relationship(deleteRule: .nullify, inverse: \Purchase.card)
    var purchases: [Purchase] = []

    @Relationship(deleteRule: .nullify, inverse: \SMSImport.card)
    var smsImports: [SMSImport] = []

    init(
        id: UUID = UUID(),
        name: String,
        lastFour: String = "",
        cutoffDay: Int = 1,
        paymentDay: Int = 15,
        colorHex: String = "#0A84FF",
        notifyPayment: Bool = true,
        notifyDaysBefore: Int = 3,
        createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.lastFour = lastFour
        self.cutoffDay = cutoffDay
        self.paymentDay = paymentDay
        self.colorHex = colorHex
        self.notifyPayment = notifyPayment
        self.notifyDaysBefore = notifyDaysBefore
        self.createdAt = createdAt
    }
}

// MARK: - Categoría (solo para mi parte)

@Model
final class SpendCategory {
    var id: UUID = UUID()
    var name: String = ""
    var symbol: String = "tag.fill"
    var colorHex: String = "#8E8E93"
    var sortOrder: Int = 0

    @Relationship(deleteRule: .nullify, inverse: \Purchase.category)
    var purchases: [Purchase] = []

    init(id: UUID = UUID(), name: String, symbol: String = "tag.fill", colorHex: String = "#8E8E93", sortOrder: Int = 0) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.colorHex = colorHex
        self.sortOrder = sortOrder
    }
}

// MARK: - Persona

@Model
final class Person {
    var id: UUID = UUID()
    var name: String = ""
    var remindersEnabled: Bool = true
    var createdAt: Date = Date()

    @Relationship(deleteRule: .nullify, inverse: \PurchaseShare.person)
    var shares: [PurchaseShare] = []

    init(id: UUID = UUID(), name: String, remindersEnabled: Bool = true, createdAt: Date = .now) {
        self.id = id
        self.name = name
        self.remindersEnabled = remindersEnabled
        self.createdAt = createdAt
    }
}

// MARK: - Compra

enum PurchaseSource: String, Codable {
    case manual, sms
}

@Model
final class Purchase {
    var id: UUID = UUID()
    var date: Date = Date()
    var detail: String = ""
    /// Monto total en pesos colombianos (enteros).
    var totalAmount: Int = 0
    var installments: Int = 1
    var notes: String = ""
    var sourceRaw: String = PurchaseSource.manual.rawValue
    var createdAt: Date = Date()

    var card: CreditCard?
    var category: SpendCategory?

    /// Partes asignadas a otras personas. Mi parte = total − Σ partes.
    @Relationship(deleteRule: .cascade, inverse: \PurchaseShare.purchase)
    var shares: [PurchaseShare] = []

    var smsImport: SMSImport?

    init(
        id: UUID = UUID(),
        date: Date = .now,
        detail: String = "",
        totalAmount: Int = 0,
        installments: Int = 1,
        notes: String = "",
        source: PurchaseSource = .manual,
        createdAt: Date = .now
    ) {
        self.id = id
        self.date = date
        self.detail = detail
        self.totalAmount = totalAmount
        self.installments = installments
        self.notes = notes
        self.sourceRaw = source.rawValue
        self.createdAt = createdAt
    }
}

// MARK: - Deuda (parte de una compra a nombre de otra persona)

@Model
final class PurchaseShare {
    var id: UUID = UUID()
    var amount: Int = 0
    var isPaid: Bool = false
    var paidAt: Date?
    var createdAt: Date = Date()

    var person: Person?
    var purchase: Purchase?

    init(id: UUID = UUID(), amount: Int, isPaid: Bool = false, paidAt: Date? = nil, createdAt: Date = .now) {
        self.id = id
        self.amount = amount
        self.isPaid = isPaid
        self.paidAt = paidAt
        self.createdAt = createdAt
    }
}

// MARK: - Banco (patrones de SMS)

@Model
final class BankProfile {
    var id: UUID = UUID()
    var name: String = ""
    var presetKey: String?
    var isEnabled: Bool = true
    var requiredKeywords: String = ""
    var amountPattern: String = ""
    var merchantPattern: String = ""
    var datePattern: String = ""
    var dateFormat: String = ""
    var lastFourPattern: String = ""
    var sortOrder: Int = 0

    @Relationship(deleteRule: .nullify, inverse: \SMSImport.bank)
    var imports: [SMSImport] = []

    init(id: UUID = UUID(), name: String, presetKey: String? = nil, isEnabled: Bool = true, pattern: SMSPattern, sortOrder: Int = 0) {
        self.id = id
        self.name = name
        self.presetKey = presetKey
        self.isEnabled = isEnabled
        self.sortOrder = sortOrder
        self.requiredKeywords = pattern.requiredKeywords
        self.amountPattern = pattern.amountPattern
        self.merchantPattern = pattern.merchantPattern
        self.datePattern = pattern.datePattern
        self.dateFormat = pattern.dateFormat
        self.lastFourPattern = pattern.lastFourPattern
    }

    var pattern: SMSPattern {
        get {
            SMSPattern(
                requiredKeywords: requiredKeywords,
                amountPattern: amountPattern,
                merchantPattern: merchantPattern,
                datePattern: datePattern,
                dateFormat: dateFormat,
                lastFourPattern: lastFourPattern
            )
        }
        set {
            requiredKeywords = newValue.requiredKeywords
            amountPattern = newValue.amountPattern
            merchantPattern = newValue.merchantPattern
            datePattern = newValue.datePattern
            dateFormat = newValue.dateFormat
            lastFourPattern = newValue.lastFourPattern
        }
    }
}

// MARK: - SMS importado (bandeja "Por clasificar")

enum SMSStatus: String, Codable {
    case pending, unrecognized, classified, discarded
}

@Model
final class SMSImport {
    var id: UUID = UUID()
    /// SHA-256 del texto normalizado; evita duplicados.
    var textHash: String = ""
    var rawText: String = ""
    var receivedAt: Date = Date()
    var statusRaw: String = SMSStatus.pending.rawValue
    var parsedAmount: Int?
    var parsedMerchant: String?
    var parsedDate: Date?
    var parsedLastFour: String?
    var possibleDuplicate: Bool = false

    var bank: BankProfile?
    var card: CreditCard?

    @Relationship(deleteRule: .nullify, inverse: \Purchase.smsImport)
    var purchase: Purchase?

    init(id: UUID = UUID(), rawText: String, textHash: String, receivedAt: Date = .now, status: SMSStatus = .pending) {
        self.id = id
        self.rawText = rawText
        self.textHash = textHash
        self.receivedAt = receivedAt
        self.statusRaw = status.rawValue
    }

    var status: SMSStatus {
        get { SMSStatus(rawValue: statusRaw) ?? .pending }
        set { statusRaw = newValue.rawValue }
    }
}

// MARK: - Regla comercio → categoría (para preseleccionar al clasificar)

@Model
final class MerchantRule {
    var merchantKey: String = ""
    var categoryID: UUID?
    var updatedAt: Date = Date()

    init(merchantKey: String, categoryID: UUID?, updatedAt: Date = .now) {
        self.merchantKey = merchantKey
        self.categoryID = categoryID
        self.updatedAt = updatedAt
    }
}
