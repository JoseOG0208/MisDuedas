import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct BackupFile: Codable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var exportedAt: Date
    var appVersion: String
    var cards: [CardDTO]
    var categories: [CategoryDTO]
    var people: [PersonDTO]
    var purchases: [PurchaseDTO]
    var banks: [BankDTO]
    var smsImports: [SMSImportDTO]
    var merchantRules: [MerchantRuleDTO]

    struct CardDTO: Codable {
        var id: UUID, name: String, lastFour: String, cutoffDay: Int, paymentDay: Int
        var colorHex: String, notifyPayment: Bool, notifyDaysBefore: Int, createdAt: Date
    }

    struct CategoryDTO: Codable {
        var id: UUID, name: String, symbol: String, colorHex: String, sortOrder: Int
    }

    struct PersonDTO: Codable {
        var id: UUID, name: String, remindersEnabled: Bool, createdAt: Date
    }

    struct ShareDTO: Codable {
        var id: UUID, personID: UUID?, amount: Int, isPaid: Bool, paidAt: Date?, createdAt: Date
    }

    struct PurchaseDTO: Codable {
        var id: UUID, date: Date, detail: String, totalAmount: Int, installments: Int, notes: String
        var source: String, createdAt: Date, cardID: UUID?, categoryID: UUID?, shares: [ShareDTO]
    }

    struct BankDTO: Codable {
        var id: UUID, name: String, presetKey: String?, isEnabled: Bool, requiredKeywords: String
        var amountPattern: String, merchantPattern: String, datePattern: String, dateFormat: String
        var lastFourPattern: String, sortOrder: Int
    }

    struct SMSImportDTO: Codable {
        var id: UUID, textHash: String, rawText: String, receivedAt: Date, status: String
        var parsedAmount: Int?, parsedMerchant: String?, parsedDate: Date?, parsedLastFour: String?
        var possibleDuplicate: Bool, bankID: UUID?, cardID: UUID?, purchaseID: UUID?
    }

    struct MerchantRuleDTO: Codable {
        var merchantKey: String, categoryID: UUID?, updatedAt: Date
    }

    var summary: String {
        String(localized: "\(cards.count) tarjetas, \(purchases.count) compras, \(people.count) personas, \(categories.count) categorías.")
    }
}

enum BackupError: LocalizedError {
    case unsupportedVersion(Int)
    case unreadable

    var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let v):
            String(localized: "Este respaldo es de una versión más nueva de la app (esquema \(v)).")
        case .unreadable:
            String(localized: "El archivo no es un respaldo válido de Mis Deudas.")
        }
    }
}

@MainActor
enum BackupService {
    static func makeBackup(context: ModelContext) throws -> BackupFile {
        let cards = try context.fetch(FetchDescriptor<CreditCard>())
        let categories = try context.fetch(FetchDescriptor<SpendCategory>())
        let people = try context.fetch(FetchDescriptor<Person>())
        let purchases = try context.fetch(FetchDescriptor<Purchase>())
        let banks = try context.fetch(FetchDescriptor<BankProfile>())
        let imports = try context.fetch(FetchDescriptor<SMSImport>())
        let rules = try context.fetch(FetchDescriptor<MerchantRule>())

        return BackupFile(
            schemaVersion: BackupFile.currentSchemaVersion,
            exportedAt: .now,
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0",
            cards: cards.map {
                .init(id: $0.id, name: $0.name, lastFour: $0.lastFour, cutoffDay: $0.cutoffDay, paymentDay: $0.paymentDay,
                      colorHex: $0.colorHex, notifyPayment: $0.notifyPayment, notifyDaysBefore: $0.notifyDaysBefore, createdAt: $0.createdAt)
            },
            categories: categories.map {
                .init(id: $0.id, name: $0.name, symbol: $0.symbol, colorHex: $0.colorHex, sortOrder: $0.sortOrder)
            },
            people: people.map {
                .init(id: $0.id, name: $0.name, remindersEnabled: $0.remindersEnabled, createdAt: $0.createdAt)
            },
            purchases: purchases.map { p in
                .init(id: p.id, date: p.date, detail: p.detail, totalAmount: p.totalAmount, installments: p.installments,
                      notes: p.notes, source: p.sourceRaw, createdAt: p.createdAt, cardID: p.card?.id, categoryID: p.category?.id,
                      shares: p.shares.map {
                          .init(id: $0.id, personID: $0.person?.id, amount: $0.amount, isPaid: $0.isPaid, paidAt: $0.paidAt, createdAt: $0.createdAt)
                      })
            },
            banks: banks.map {
                .init(id: $0.id, name: $0.name, presetKey: $0.presetKey, isEnabled: $0.isEnabled, requiredKeywords: $0.requiredKeywords,
                      amountPattern: $0.amountPattern, merchantPattern: $0.merchantPattern, datePattern: $0.datePattern,
                      dateFormat: $0.dateFormat, lastFourPattern: $0.lastFourPattern, sortOrder: $0.sortOrder)
            },
            smsImports: imports.map {
                .init(id: $0.id, textHash: $0.textHash, rawText: $0.rawText, receivedAt: $0.receivedAt, status: $0.statusRaw,
                      parsedAmount: $0.parsedAmount, parsedMerchant: $0.parsedMerchant, parsedDate: $0.parsedDate,
                      parsedLastFour: $0.parsedLastFour, possibleDuplicate: $0.possibleDuplicate, bankID: $0.bank?.id,
                      cardID: $0.card?.id, purchaseID: $0.purchase?.id)
            },
            merchantRules: rules.map { .init(merchantKey: $0.merchantKey, categoryID: $0.categoryID, updatedAt: $0.updatedAt) }
        )
    }

    static func encode(_ backup: BackupFile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(backup)
    }

    static func decode(_ data: Data) throws -> BackupFile {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup: BackupFile
        do {
            backup = try decoder.decode(BackupFile.self, from: data)
        } catch {
            throw BackupError.unreadable
        }
        guard backup.schemaVersion <= BackupFile.currentSchemaVersion else {
            throw BackupError.unsupportedVersion(backup.schemaVersion)
        }
        return backup
    }

    /// Reemplaza todos los datos por los del respaldo.
    static func restore(_ backup: BackupFile, context: ModelContext) throws {
        try deleteAll(context: context)

        var cards: [UUID: CreditCard] = [:]
        for dto in backup.cards {
            let card = CreditCard(id: dto.id, name: dto.name, lastFour: dto.lastFour, cutoffDay: dto.cutoffDay, paymentDay: dto.paymentDay,
                                  colorHex: dto.colorHex, notifyPayment: dto.notifyPayment, notifyDaysBefore: dto.notifyDaysBefore, createdAt: dto.createdAt)
            context.insert(card)
            cards[dto.id] = card
        }

        var categories: [UUID: SpendCategory] = [:]
        for dto in backup.categories {
            let category = SpendCategory(id: dto.id, name: dto.name, symbol: dto.symbol, colorHex: dto.colorHex, sortOrder: dto.sortOrder)
            context.insert(category)
            categories[dto.id] = category
        }

        var people: [UUID: Person] = [:]
        for dto in backup.people {
            let person = Person(id: dto.id, name: dto.name, remindersEnabled: dto.remindersEnabled, createdAt: dto.createdAt)
            context.insert(person)
            people[dto.id] = person
        }

        var purchases: [UUID: Purchase] = [:]
        for dto in backup.purchases {
            let purchase = Purchase(id: dto.id, date: dto.date, detail: dto.detail, totalAmount: dto.totalAmount, installments: dto.installments,
                                    notes: dto.notes, source: PurchaseSource(rawValue: dto.source) ?? .manual, createdAt: dto.createdAt)
            context.insert(purchase)
            purchase.card = dto.cardID.flatMap { cards[$0] }
            purchase.category = dto.categoryID.flatMap { categories[$0] }
            for shareDTO in dto.shares {
                let share = PurchaseShare(id: shareDTO.id, amount: shareDTO.amount, isPaid: shareDTO.isPaid, paidAt: shareDTO.paidAt, createdAt: shareDTO.createdAt)
                context.insert(share)
                share.person = shareDTO.personID.flatMap { people[$0] }
                share.purchase = purchase
            }
            purchases[dto.id] = purchase
        }

        var banks: [UUID: BankProfile] = [:]
        for dto in backup.banks {
            let pattern = SMSPattern(requiredKeywords: dto.requiredKeywords, amountPattern: dto.amountPattern, merchantPattern: dto.merchantPattern,
                                     datePattern: dto.datePattern, dateFormat: dto.dateFormat, lastFourPattern: dto.lastFourPattern)
            let bank = BankProfile(id: dto.id, name: dto.name, presetKey: dto.presetKey, isEnabled: dto.isEnabled, pattern: pattern, sortOrder: dto.sortOrder)
            context.insert(bank)
            banks[dto.id] = bank
        }

        for dto in backup.smsImports {
            let item = SMSImport(id: dto.id, rawText: dto.rawText, textHash: dto.textHash, receivedAt: dto.receivedAt,
                                 status: SMSStatus(rawValue: dto.status) ?? .pending)
            context.insert(item)
            item.parsedAmount = dto.parsedAmount
            item.parsedMerchant = dto.parsedMerchant
            item.parsedDate = dto.parsedDate
            item.parsedLastFour = dto.parsedLastFour
            item.possibleDuplicate = dto.possibleDuplicate
            item.bank = dto.bankID.flatMap { banks[$0] }
            item.card = dto.cardID.flatMap { cards[$0] }
            item.purchase = dto.purchaseID.flatMap { purchases[$0] }
        }

        for dto in backup.merchantRules {
            context.insert(MerchantRule(merchantKey: dto.merchantKey, categoryID: dto.categoryID, updatedAt: dto.updatedAt))
        }

        try context.save()
        UserDefaults.standard.set(true, forKey: SettingsKeys.didSeed)
    }

    static func deleteAll(context: ModelContext) throws {
        for item in try context.fetch(FetchDescriptor<SMSImport>()) { context.delete(item) }
        for item in try context.fetch(FetchDescriptor<PurchaseShare>()) { context.delete(item) }
        for item in try context.fetch(FetchDescriptor<Purchase>()) { context.delete(item) }
        for item in try context.fetch(FetchDescriptor<Person>()) { context.delete(item) }
        for item in try context.fetch(FetchDescriptor<CreditCard>()) { context.delete(item) }
        for item in try context.fetch(FetchDescriptor<SpendCategory>()) { context.delete(item) }
        for item in try context.fetch(FetchDescriptor<BankProfile>()) { context.delete(item) }
        for item in try context.fetch(FetchDescriptor<MerchantRule>()) { context.delete(item) }
        try context.save()
    }
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
