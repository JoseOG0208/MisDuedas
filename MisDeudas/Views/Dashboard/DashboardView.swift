import SwiftUI
import SwiftData
import Charts

enum DashboardRange: Int, CaseIterable, Identifiable {
    case three = 3, six = 6, twelve = 12
    var id: Int { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .three: "3 meses"
        case .six: "6 meses"
        case .twelve: "12 meses"
        }
    }
}

private struct MonthlyPoint: Identifiable {
    let month: Date
    let who: String
    let amount: Int
    var id: String { "\(month.timeIntervalSince1970)-\(who)" }
}

private struct CategorySlice: Identifiable {
    let id: String
    let name: String
    let colorHex: String
    let symbol: String
    let amount: Int
}

struct DashboardView: View {
    @Query(sort: \Purchase.date, order: .reverse) private var purchases: [Purchase]
    @Query(sort: \CreditCard.name) private var cards: [CreditCard]
    @Query(filter: #Predicate<SMSImport> { $0.statusRaw == "pending" || $0.statusRaw == "unrecognized" })
    private var inbox: [SMSImport]

    @AppStorage(SettingsKeys.hideAmounts) private var hideAmounts = false
    @State private var range: DashboardRange = .six
    @State private var cardFilterID: UUID?

    private let meLabel = String(localized: "Yo")
    private let othersLabel = String(localized: "Otros")

    private var filtered: [Purchase] {
        guard let cardFilterID else { return purchases }
        return purchases.filter { $0.card?.id == cardFilterID }
    }

    private var owedToMe: Int {
        filtered.flatMap(\.shares).filter { !$0.isPaid }.reduce(0) { $0 + $1.amount }
    }

    private var thisMonth: [Purchase] {
        let start = DateHelpers.startOfMonth(.now)
        return filtered.filter { $0.date >= start }
    }

    private var rangeStart: Date {
        DateHelpers.lastMonths(range.rawValue).first ?? .now
    }

    private var monthly: [MonthlyPoint] {
        let months = DateHelpers.lastMonths(range.rawValue)
        let grouped = Dictionary(grouping: filtered.filter { $0.date >= rangeStart }) { DateHelpers.startOfMonth($0.date) }
        return months.flatMap { month -> [MonthlyPoint] in
            let items = grouped[month] ?? []
            return [
                MonthlyPoint(month: month, who: meLabel, amount: items.reduce(0) { $0 + $1.myAmount }),
                MonthlyPoint(month: month, who: othersLabel, amount: items.reduce(0) { $0 + $1.othersAmount }),
            ]
        }
    }

    private var slices: [CategorySlice] {
        let mine = filtered.filter { $0.date >= rangeStart && $0.myAmount > 0 }
        let grouped = Dictionary(grouping: mine) { $0.category?.id.uuidString ?? "none" }
        return grouped.map { key, items in
            let category = items.first?.category
            return CategorySlice(
                id: key,
                name: category?.name ?? String(localized: "Sin categoría"),
                colorHex: category?.colorHex ?? "#8E8E93",
                symbol: category?.symbol ?? "questionmark",
                amount: items.reduce(0) { $0 + $1.myAmount }
            )
        }
        .sorted { $0.amount > $1.amount }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if !inbox.isEmpty {
                        inboxBanner
                    }

                    StatCard(title: "Me deben", amount: owedToMe, systemImage: "arrow.down.circle.fill", tint: .green)
                    HStack(spacing: 12) {
                        StatCard(title: "Mío este mes", amount: thisMonth.reduce(0) { $0 + $1.myAmount }, systemImage: "person.fill", tint: .accentColor)
                        StatCard(title: "De otros este mes", amount: thisMonth.reduce(0) { $0 + $1.othersAmount }, systemImage: "person.2.fill", tint: .orange)
                    }
                    .fixedSize(horizontal: false, vertical: true)

                    filters

                    monthlyChart
                    categoryChart
                    upcomingPayments
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Inicio")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { HideAmountsButton() }
            }
            .overlay {
                if purchases.isEmpty && cards.isEmpty && inbox.isEmpty {
                    ContentUnavailableView {
                        Label("Empieza aquí", systemImage: "creditcard")
                    } description: {
                        Text("Agrega tu primera tarjeta en la pestaña Tarjetas y luego registra tus compras.")
                    } actions: {
                        Button {
                            Router.shared.selectedTab = .cards
                        } label: {
                            BigButtonLabel(title: "Agregar tarjeta", systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                    .background(Color(.systemGroupedBackground))
                }
            }
        }
    }

    private var inboxBanner: some View {
        Button {
            Router.shared.showInbox = true
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "tray.full.fill")
                    .font(.title2)
                    .frame(width: 44, height: 44)
                    .background(.orange.gradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 2) {
                    Text("^[\(inbox.count) compra](inflect: true) por clasificar")
                        .font(.headline)
                    Text("Llegaron por SMS. Toca para decidir de quién son.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
            }
            .padding()
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var filters: some View {
        HStack {
            Picker("Periodo", selection: $range) {
                ForEach(DashboardRange.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)

            Menu {
                Picker("Tarjeta", selection: $cardFilterID) {
                    Text("Todas las tarjetas").tag(UUID?.none)
                    ForEach(cards) { card in
                        Text(card.displayName).tag(Optional(card.id))
                    }
                }
            } label: {
                Image(systemName: cardFilterID == nil ? "creditcard" : "creditcard.fill")
                    .font(.title3)
                    .frame(width: 44, height: 32)
            }
            .accessibilityLabel(Text("Filtrar por tarjeta"))
        }
    }

    private var monthlyChart: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Gasto mensual: yo vs. otros")
                .font(.headline)
            Chart(monthly) { point in
                BarMark(
                    x: .value("Mes", point.month, unit: .month),
                    y: .value("Monto", point.amount)
                )
                .foregroundStyle(by: .value("Quién", point.who))
                .cornerRadius(4)
            }
            .chartForegroundStyleScale(domain: [meLabel, othersLabel], range: [Color.accentColor, Color.orange])
            .chartXAxis {
                AxisMarks(values: .stride(by: .month)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated), centered: true)
                }
            }
            .chartYAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let amount = value.as(Int.self) {
                            Text(hideAmounts ? "•••" : Money.compact(amount))
                        }
                    }
                }
            }
            .frame(height: 220)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var categoryChart: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Mis gastos por categoría")
                .font(.headline)
            if slices.isEmpty {
                Text("Aún no hay compras propias en este periodo.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                let total = max(slices.reduce(0) { $0 + $1.amount }, 1)
                Chart(slices) { slice in
                    SectorMark(
                        angle: .value("Monto", slice.amount),
                        innerRadius: .ratio(0.62),
                        angularInset: 1.5
                    )
                    .cornerRadius(4)
                    .foregroundStyle(Color(hex: slice.colorHex))
                }
                .frame(height: 200)
                .chartBackground { _ in
                    VStack(spacing: 2) {
                        Text("Total")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        AmountText(amount: total)
                            .font(.headline)
                    }
                }

                VStack(spacing: 10) {
                    ForEach(slices) { slice in
                        HStack(spacing: 12) {
                            CategoryIcon(symbol: slice.symbol, colorHex: slice.colorHex, size: 30)
                            Text(slice.name)
                            Spacer()
                            Text((Double(slice.amount) / Double(total)).formatted(.percent.precision(.fractionLength(0))))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                            AmountText(amount: slice.amount)
                                .fontWeight(.semibold)
                        }
                    }
                }
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    @ViewBuilder
    private var upcomingPayments: some View {
        if !cards.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Próximos pagos")
                    .font(.headline)
                ForEach(cards.sorted { $0.nextPaymentDate() < $1.nextPaymentDate() }) { card in
                    let next = card.nextPaymentDate()
                    let days = DateHelpers.daysUntil(next)
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(hex: card.colorHex).gradient)
                            .frame(width: 40, height: 28)
                        VStack(alignment: .leading) {
                            Text(card.name).font(.body.weight(.semibold))
                            Text(next, format: .dateTime.day().month(.wide))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(days == 0 ? String(localized: "Hoy") : inflected("En ^[\(days) día](inflect: true)"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(days <= 3 ? .red : .secondary)
                    }
                }
            }
            .padding()
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }
}
