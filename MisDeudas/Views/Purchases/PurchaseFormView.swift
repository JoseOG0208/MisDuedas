import SwiftUI
import SwiftData

/// Formulario para crear, editar o clasificar (desde SMS) una compra.
struct PurchaseFormView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \CreditCard.name) private var cards: [CreditCard]
    @Query(sort: \SpendCategory.sortOrder) private var categories: [SpendCategory]
    @Query(sort: \Person.name) private var people: [Person]

    let purchase: Purchase?
    let smsImport: SMSImport?

    @State private var draft: PurchaseDraft
    @State private var showNewPerson = false
    @State private var newPersonName = ""
    @State private var newPersonForSplit = false
    @State private var confirmDelete = false
    @State private var didPrefill = false

    init(purchase: Purchase? = nil, smsImport: SMSImport? = nil) {
        self.purchase = purchase
        self.smsImport = smsImport
        _draft = State(initialValue: PurchaseDraft(purchase: purchase, smsImport: smsImport))
    }

    private var title: LocalizedStringKey {
        if smsImport != nil { return "Clasificar compra" }
        return purchase == nil ? "Nueva compra" : "Editar compra"
    }

    var body: some View {
        NavigationStack {
            Form {
                if let smsImport { smsSection(smsImport) }
                mainSection
                ownershipSection
                switch draft.ownership {
                case .mine: EmptyView()
                case .other: otherSection
                case .split: splitSections
                }
                if draft.myAmount > 0 {
                    categorySection
                }
                Section("Notas") {
                    TextField("Notas (opcional)", text: $draft.notes, axis: .vertical)
                }
                if purchase != nil {
                    Section {
                        Button("Eliminar compra", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: save)
                        .disabled(draft.validationMessage != nil)
                }
            }
            .safeAreaInset(edge: .bottom) { saveBar }
            .alert("Nueva persona", isPresented: $showNewPerson) {
                TextField("Nombre", text: $newPersonName)
                Button("Cancelar", role: .cancel) { newPersonName = "" }
                Button("Agregar", action: createPerson)
            }
            .confirmationDialog("¿Eliminar esta compra?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Eliminar compra", role: .destructive, action: deletePurchase)
            } message: {
                Text("También se eliminan las deudas asociadas a otras personas.")
            }
            .onAppear(perform: prefill)
        }
    }

    // MARK: Secciones

    private func smsSection(_ item: SMSImport) -> some View {
        Section {
            Text(item.rawText)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
            if item.possibleDuplicate {
                Label("Posible duplicado: ya hay un SMS con el mismo monto, tarjeta y comercio.", systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
            if item.card == nil, let lastFour = item.parsedLastFour {
                Label("No hay ninguna tarjeta terminada en \(lastFour). Elígela abajo o agrégala en Tarjetas.", systemImage: "creditcard.trianglebadge.exclamationmark")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
            if item.status == .unrecognized {
                Label("No se pudo leer todo el mensaje. Completa los datos a mano.", systemImage: "questionmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        } header: {
            Text("Mensaje del banco")
        }
    }

    private var mainSection: some View {
        Section {
            MoneyField("Monto total", amount: $draft.total)
                .font(.title.bold())
            TextField("Descripción", text: $draft.detail)
                .font(.title3)
            DatePicker("Fecha", selection: $draft.date)
            Picker("Tarjeta", selection: $draft.card) {
                Text("Sin tarjeta").tag(CreditCard?.none)
                ForEach(cards) { card in
                    Text(card.displayName).tag(Optional(card))
                }
            }
            Stepper(value: $draft.installments, in: 1...72) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("^[\(draft.installments) cuota](inflect: true)")
                    if draft.installments > 1 && draft.total > 0 {
                        Text("Cuota fija: \(Money.format(Installments.amount(total: draft.total, count: draft.installments)))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var ownershipSection: some View {
        Section("¿De quién es la compra?") {
            HStack(spacing: 10) {
                ForEach(Ownership.allCases) { option in
                    Button {
                        withAnimation { select(option) }
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: option.symbol)
                                .font(.title2)
                            Text(option.title)
                                .font(.footnote.weight(.semibold))
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, minHeight: 76)
                        .padding(.horizontal, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(draft.ownership == option ? Color.accentColor : Color(.tertiarySystemFill))
                        )
                        .foregroundStyle(draft.ownership == option ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(draft.ownership == option ? .isSelected : [])
                }
            }
            .listRowInsets(EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10))
        }
    }

    private var otherSection: some View {
        Section {
            Picker("Persona", selection: $draft.single.person) {
                Text("Elegir…").tag(Person?.none)
                ForEach(people) { person in
                    Text(person.name).tag(Optional(person))
                }
            }
            Button {
                newPersonForSplit = false
                showNewPerson = true
            } label: {
                Label("Crear persona nueva", systemImage: "person.badge.plus")
            }
            Toggle("Ya me pagó", isOn: $draft.single.isPaid)
        } header: {
            Text("Persona")
        } footer: {
            Text("Todo el monto queda como deuda de esta persona, sin intereses.")
        }
    }

    @ViewBuilder
    private var splitSections: some View {
        Section {
            ForEach($draft.shares) { $share in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Picker("Persona", selection: $share.person) {
                            Text("Elegir persona…").tag(Person?.none)
                            ForEach(people) { person in
                                Text(person.name).tag(Optional(person))
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        Spacer()
                        Button(role: .destructive) {
                            draft.shares.removeAll { $0.id == share.id }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.title3)
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.red)
                        .accessibilityLabel(Text("Quitar"))
                    }
                    HStack {
                        MoneyField("Monto", amount: $share.amount)
                        Toggle("Pagado", isOn: $share.isPaid)
                            .fixedSize()
                    }
                }
                .padding(.vertical, 4)
            }
            Button {
                draft.shares.append(ShareDraft())
            } label: {
                Label("Agregar persona", systemImage: "plus.circle.fill")
            }
            Button {
                newPersonForSplit = true
                showNewPerson = true
            } label: {
                Label("Crear persona nueva", systemImage: "person.badge.plus")
            }
        } header: {
            Text("Dividir con")
        } footer: {
            Text("Los montos son personalizados y sin intereses. Lo que no asignes queda como tu parte.")
        }

        Section {
            HStack {
                Text("Mi parte")
                    .font(.headline)
                Spacer()
                Text(Money.format(draft.myAmount))
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(draft.myAmount < 0 ? Color.red : Color.primary)
            }
            Button("Dividir en partes iguales (incluyéndome)") {
                draft.splitEqually(includeMe: true)
            }
            Button("Dividir solo entre ellos") {
                draft.splitEqually(includeMe: false)
            }
        }
        .disabled(draft.shares.isEmpty)
    }

    private var categorySection: some View {
        Section {
            Picker("Categoría", selection: $draft.category) {
                Text("Sin categoría").tag(SpendCategory?.none)
                ForEach(categories) { category in
                    Label(category.name, systemImage: category.symbol).tag(Optional(category))
                }
            }
        } header: {
            Text("Categoría de mi parte")
        }
    }

    private var saveBar: some View {
        VStack(spacing: 6) {
            if let message = draft.validationMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Button(action: save) {
                BigButtonLabel(title: smsImport == nil ? "Guardar" : "Clasificar", systemImage: "checkmark")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(draft.validationMessage != nil)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    // MARK: Acciones

    private func prefill() {
        guard !didPrefill else { return }
        didPrefill = true
        if purchase == nil && draft.card == nil && smsImport?.parsedLastFour == nil && cards.count == 1 {
            draft.card = cards.first
        }
        if let smsImport, draft.category == nil {
            draft.category = SMSImporter.suggestedCategory(for: smsImport.parsedMerchant, context: context)
        }
    }

    private func select(_ option: Ownership) {
        if option == .split && draft.shares.isEmpty {
            draft.shares = draft.single.person != nil ? [draft.single] : [ShareDraft()]
        }
        if option == .other && draft.single.person == nil, draft.shares.count == 1 {
            draft.single = draft.shares[0]
        }
        draft.ownership = option
    }

    private func createPerson() {
        let name = newPersonName.trimmingCharacters(in: .whitespacesAndNewlines)
        newPersonName = ""
        guard !name.isEmpty else { return }
        let person = Person(name: name)
        context.insert(person)
        try? context.save()
        if newPersonForSplit {
            draft.shares.append(ShareDraft(person: person))
        } else {
            draft.single.person = person
        }
    }

    private func save() {
        guard draft.validationMessage == nil else { return }
        _ = draft.apply(to: purchase, smsImport: smsImport, context: context)
        context.saveAndRefresh()
        dismiss()
    }

    private func deletePurchase() {
        if let purchase {
            context.delete(purchase)
            context.saveAndRefresh()
        }
        dismiss()
    }
}
