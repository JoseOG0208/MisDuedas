import SwiftUI
import SwiftData

struct CardsView: View {
    @Query(sort: \CreditCard.name) private var cards: [CreditCard]
    @State private var showNew = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(cards) { card in
                    NavigationLink(value: card) {
                        CardRow(card: card)
                    }
                }
            }
            .overlay {
                if cards.isEmpty {
                    ContentUnavailableView {
                        Label("Sin tarjetas", systemImage: "creditcard")
                    } description: {
                        Text("Agrega tus tarjetas de crédito con su fecha de corte y de pago.")
                    } actions: {
                        Button {
                            showNew = true
                        } label: {
                            BigButtonLabel(title: "Agregar tarjeta", systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                }
            }
            .navigationTitle("Tarjetas")
            .navigationDestination(for: CreditCard.self) { CardDetailView(card: $0) }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    HideAmountsButton()
                    Button {
                        showNew = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel(Text("Agregar tarjeta"))
                }
            }
            .sheet(isPresented: $showNew) {
                CardFormView()
            }
        }
    }
}

struct CardRow: View {
    let card: CreditCard

    var body: some View {
        let next = card.nextPaymentDate()
        let days = DateHelpers.daysUntil(next)
        HStack(spacing: 14) {
            CardChip(card: card)
            VStack(alignment: .leading, spacing: 3) {
                Text(card.name)
                    .font(.body.weight(.semibold))
                Text("Corte día \(card.cutoffDay) · Pago día \(card.paymentDay)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(days == 0 ? String(localized: "El pago vence hoy") : inflected("Próximo pago en ^[\(days) día](inflect: true)"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(days <= 3 ? .red : .secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

struct CardChip: View {
    let card: CreditCard
    var width: CGFloat = 56

    var body: some View {
        RoundedRectangle(cornerRadius: width * 0.14, style: .continuous)
            .fill(Color(hex: card.colorHex).gradient)
            .frame(width: width, height: width * 0.63)
            .overlay(alignment: .bottomTrailing) {
                if !card.lastFour.isEmpty {
                    Text(verbatim: card.lastFour)
                        .font(.system(size: width * 0.18, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.9))
                        .padding(width * 0.08)
                }
            }
    }
}

struct CardDetailView: View {
    let card: CreditCard
    @State private var editing = false
    @State private var editingPurchase: Purchase?

    private var purchases: [Purchase] {
        card.purchases.sorted { $0.date > $1.date }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Text(card.name)
                            .font(.title2.bold())
                        Spacer()
                        Image(systemName: "wave.3.right")
                    }
                    Spacer(minLength: 0)
                    Text(verbatim: card.maskedNumber)
                        .font(.title3.monospaced())
                }
                .foregroundStyle(.white)
                .padding(20)
                .frame(maxWidth: .infinity, minHeight: 170, alignment: .leading)
                .background(Color(hex: card.colorHex).gradient, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            Section {
                LabeledContent("Día de corte", value: "\(card.cutoffDay)")
                LabeledContent("Día de pago", value: "\(card.paymentDay)")
                LabeledContent("Próximo corte") {
                    Text(card.nextCutoffDate(), format: .dateTime.day().month(.wide))
                }
                LabeledContent("Próximo pago") {
                    Text(card.nextPaymentDate(), format: .dateTime.day().month(.wide))
                }
                LabeledContent("Cuotas activas (aprox./mes)") {
                    AmountText(amount: card.activeMonthlyInstallments())
                }
            }

            Section("Compras") {
                if purchases.isEmpty {
                    Text("Aún no hay compras con esta tarjeta.")
                        .foregroundStyle(.secondary)
                }
                ForEach(purchases) { purchase in
                    Button {
                        editingPurchase = purchase
                    } label: {
                        PurchaseRow(purchase: purchase)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .navigationTitle(card.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Editar") { editing = true }
            }
        }
        .sheet(isPresented: $editing) {
            CardFormView(card: card)
        }
        .sheet(item: $editingPurchase) { purchase in
            PurchaseFormView(purchase: purchase)
        }
    }
}

struct CardFormView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    let card: CreditCard?

    @State private var name: String
    @State private var lastFour: String
    @State private var cutoffDay: Int
    @State private var paymentDay: Int
    @State private var colorHex: String
    @State private var notifyPayment: Bool
    @State private var notifyDaysBefore: Int
    @State private var confirmDelete = false

    init(card: CreditCard? = nil) {
        self.card = card
        _name = State(initialValue: card?.name ?? "")
        _lastFour = State(initialValue: card?.lastFour ?? "")
        _cutoffDay = State(initialValue: card?.cutoffDay ?? 25)
        _paymentDay = State(initialValue: card?.paymentDay ?? 10)
        _colorHex = State(initialValue: card?.colorHex ?? Palette.colors[0])
        _notifyPayment = State(initialValue: card?.notifyPayment ?? true)
        _notifyDaysBefore = State(initialValue: card?.notifyDaysBefore ?? 3)
    }

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && (lastFour.isEmpty || lastFour.count == 4)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nombre (ej. Visa AV Villas)", text: $name)
                        .font(.title3)
                    TextField("Últimos 4 dígitos", text: $lastFour)
                        .keyboardType(.numberPad)
                        .onChange(of: lastFour) { _, newValue in
                            let digits = String(newValue.filter(\.isNumber).prefix(4))
                            if digits != newValue { lastFour = digits }
                        }
                } footer: {
                    Text("Los últimos 4 dígitos se usan para asignar automáticamente las compras que llegan por SMS.")
                }

                Section {
                    Picker("Día de corte", selection: $cutoffDay) {
                        ForEach(1...31, id: \.self) { Text(verbatim: "\($0)").tag($0) }
                    }
                    Picker("Día de pago", selection: $paymentDay) {
                        ForEach(1...31, id: \.self) { Text(verbatim: "\($0)").tag($0) }
                    }
                } header: {
                    Text("Fechas")
                } footer: {
                    Text("Si un mes tiene menos días, se usa el último día del mes.")
                }

                Section("Color") {
                    ColorSwatchPicker(selection: $colorHex)
                }

                Section("Recordatorio de pago") {
                    Toggle("Recordarme el pago", isOn: $notifyPayment)
                    if notifyPayment {
                        Stepper(value: $notifyDaysBefore, in: 0...10) {
                            Text(notifyDaysBefore == 0
                                 ? String(localized: "Solo el día del pago")
                                 : inflected("También ^[\(notifyDaysBefore) día](inflect: true) antes"))
                        }
                    }
                }

                if let card {
                    Section {
                        Button("Eliminar tarjeta", role: .destructive) { confirmDelete = true }
                            .disabled(!card.purchases.isEmpty)
                    } footer: {
                        if !card.purchases.isEmpty {
                            Text("No se puede eliminar porque tiene compras registradas.")
                        }
                    }
                }
            }
            .navigationTitle(card == nil ? "Nueva tarjeta" : "Editar tarjeta")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: save).disabled(!isValid)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: save) {
                    BigButtonLabel(title: "Guardar", systemImage: "checkmark")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!isValid)
                .padding()
                .background(.bar)
            }
            .confirmationDialog("¿Eliminar esta tarjeta?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Eliminar tarjeta", role: .destructive) {
                    if let card {
                        context.delete(card)
                        context.saveAndRefresh()
                    }
                    dismiss()
                }
            }
        }
    }

    private func save() {
        guard isValid else { return }
        let target: CreditCard
        if let card {
            target = card
        } else {
            target = CreditCard(name: "")
            context.insert(target)
        }
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.lastFour = lastFour
        target.cutoffDay = cutoffDay
        target.paymentDay = paymentDay
        target.colorHex = colorHex
        target.notifyPayment = notifyPayment
        target.notifyDaysBefore = notifyDaysBefore
        context.saveAndRefresh()
        Task { _ = await NotificationScheduler.shared.requestAuthorization() }
        dismiss()
    }
}
