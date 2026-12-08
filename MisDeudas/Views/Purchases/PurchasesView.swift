import SwiftUI
import SwiftData

struct PurchasesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Purchase.date, order: .reverse) private var purchases: [Purchase]
    @Query(sort: \CreditCard.name) private var cards: [CreditCard]
    @Query(sort: \Person.name) private var people: [Person]
    @Query(sort: \SpendCategory.sortOrder) private var categories: [SpendCategory]
    @Query(filter: #Predicate<SMSImport> { $0.statusRaw == "pending" || $0.statusRaw == "unrecognized" })
    private var inbox: [SMSImport]

    @State private var searchText = ""
    @State private var cardID: UUID?
    @State private var personID: UUID?
    @State private var categoryID: UUID?
    @State private var showingNew = false
    @State private var editing: Purchase?
    @State private var toDelete: Purchase?

    private var hasFilters: Bool { cardID != nil || personID != nil || categoryID != nil }

    private var filtered: [Purchase] {
        purchases.filter { p in
            (cardID == nil || p.card?.id == cardID)
                && (categoryID == nil || p.category?.id == categoryID)
                && (personID == nil || p.shares.contains { $0.person?.id == personID })
                && (searchText.isEmpty
                    || p.detail.localizedCaseInsensitiveContains(searchText)
                    || p.sharedNames.localizedCaseInsensitiveContains(searchText))
        }
    }

    private var groups: [(month: Date, items: [Purchase])] {
        Dictionary(grouping: filtered) { DateHelpers.startOfMonth($0.date) }
            .map { (month: $0.key, items: $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.month > $1.month }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(groups, id: \.month) { group in
                    Section {
                        ForEach(group.items) { purchase in
                            Button {
                                editing = purchase
                            } label: {
                                PurchaseRow(purchase: purchase)
                            }
                            .buttonStyle(.plain)
                            .swipeActions {
                                Button(role: .destructive) {
                                    toDelete = purchase
                                } label: {
                                    Label("Eliminar", systemImage: "trash")
                                }
                            }
                        }
                    } header: {
                        HStack {
                            Text(group.month, format: .dateTime.month(.wide).year())
                            Spacer()
                            AmountText(amount: group.items.reduce(0) { $0 + $1.totalAmount })
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .overlay {
                if purchases.isEmpty {
                    ContentUnavailableView {
                        Label("Sin compras", systemImage: "cart")
                    } description: {
                        Text("Registra tu primera compra con el botón de abajo.")
                    }
                } else if filtered.isEmpty {
                    ContentUnavailableView.search
                }
            }
            .searchable(text: $searchText, prompt: Text("Buscar por descripción o persona"))
            .navigationTitle("Compras")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { filterMenu }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        Router.shared.showInbox = true
                    } label: {
                        Image(systemName: inbox.isEmpty ? "tray" : "tray.full.fill")
                            .overlay(alignment: .topTrailing) {
                                if !inbox.isEmpty {
                                    Text(verbatim: "\(inbox.count)")
                                        .font(.caption2.bold())
                                        .foregroundStyle(.white)
                                        .padding(4)
                                        .background(.red, in: Circle())
                                        .offset(x: 10, y: -10)
                                }
                            }
                    }
                    .accessibilityLabel(Text("Por clasificar"))
                    HideAmountsButton()
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    showingNew = true
                } label: {
                    BigButtonLabel(title: "Nueva compra", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
            .sheet(isPresented: $showingNew) {
                PurchaseFormView()
            }
            .sheet(item: $editing) { purchase in
                PurchaseFormView(purchase: purchase)
            }
            .confirmationDialog(
                "¿Eliminar esta compra?",
                isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                titleVisibility: .visible
            ) {
                Button("Eliminar compra", role: .destructive) {
                    if let toDelete {
                        context.delete(toDelete)
                        context.saveAndRefresh()
                    }
                    toDelete = nil
                }
            } message: {
                Text("También se eliminan las deudas asociadas a otras personas.")
            }
        }
    }

    private var filterMenu: some View {
        Menu {
            Picker("Tarjeta", selection: $cardID) {
                Text("Todas las tarjetas").tag(UUID?.none)
                ForEach(cards) { Text($0.displayName).tag(Optional($0.id)) }
            }
            .pickerStyle(.menu)
            Picker("Persona", selection: $personID) {
                Text("Todas las personas").tag(UUID?.none)
                ForEach(people) { Text($0.name).tag(Optional($0.id)) }
            }
            .pickerStyle(.menu)
            Picker("Categoría", selection: $categoryID) {
                Text("Todas las categorías").tag(UUID?.none)
                ForEach(categories) { Text($0.name).tag(Optional($0.id)) }
            }
            .pickerStyle(.menu)
            if hasFilters {
                Button("Quitar filtros", role: .destructive) {
                    cardID = nil
                    personID = nil
                    categoryID = nil
                }
            }
        } label: {
            Image(systemName: hasFilters ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
        .accessibilityLabel(Text("Filtros"))
    }
}

struct PurchaseRow: View {
    let purchase: Purchase

    private var subtitle: String {
        var parts = [purchase.date.formatted(.dateTime.day().month(.abbreviated))]
        if purchase.installments > 1 {
            parts.append(String(localized: "\(purchase.installments) cuotas"))
        }
        if let card = purchase.card {
            parts.append(card.name)
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            if purchase.myAmount == 0 && purchase.isShared {
                PersonAvatar(person: purchase.shares.first?.person, size: 40)
            } else {
                CategoryIcon(
                    symbol: purchase.category?.symbol ?? "tag.fill",
                    colorHex: purchase.category?.colorHex ?? "#8E8E93",
                    size: 40
                )
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(purchase.detail)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    if purchase.source == .sms {
                        Image(systemName: "message.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if purchase.isShared {
                    Label(purchase.sharedNames, systemImage: "person.2.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                AmountText(amount: purchase.totalAmount)
                    .font(.body.weight(.semibold))
                if purchase.isShared && purchase.myAmount > 0 {
                    HStack(spacing: 3) {
                        Text("Mía:")
                        AmountText(amount: purchase.myAmount)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
