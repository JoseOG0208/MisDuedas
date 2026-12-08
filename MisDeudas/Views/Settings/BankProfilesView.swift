import SwiftUI
import SwiftData

struct BankProfilesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \BankProfile.sortOrder) private var banks: [BankProfile]
    @State private var editing: BankProfile?
    @State private var showNew = false

    var body: some View {
        List {
            Section {
                ForEach(banks) { bank in
                    Button {
                        editing = bank
                    } label: {
                        HStack {
                            Image(systemName: "building.columns.fill")
                                .foregroundStyle(bank.isEnabled ? Color.accentColor : Color.secondary)
                            VStack(alignment: .leading) {
                                Text(bank.name)
                                    .foregroundStyle(.primary)
                                Text("Palabras clave: \(bank.requiredKeywords)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if !bank.isEnabled {
                                Text("Desactivado")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .onDelete { offsets in
                    for index in offsets { context.delete(banks[index]) }
                    try? context.save()
                }
            } footer: {
                Text("Cada SMS se compara con los bancos activos, en orden. Debe contener todas las palabras clave; si no, se ignora (así no se registran códigos OTP ni avisos).")
            }

            Section {
                Button {
                    showNew = true
                } label: {
                    Label("Agregar banco", systemImage: "plus.circle.fill")
                }
                if !banks.contains(where: { $0.presetKey == BankPresets.avVillas.key }) {
                    Button {
                        let preset = BankPresets.avVillas
                        context.insert(BankProfile(name: preset.name, presetKey: preset.key, pattern: preset.pattern, sortOrder: banks.count))
                        try? context.save()
                    } label: {
                        Label("Restaurar AV Villas", systemImage: "arrow.counterclockwise")
                    }
                }
            }
        }
        .navigationTitle("Bancos")
        .sheet(item: $editing) { BankProfileFormView(bank: $0) }
        .sheet(isPresented: $showNew) { BankProfileFormView(nextOrder: banks.count) }
    }
}

struct BankProfileFormView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    let bank: BankProfile?
    let nextOrder: Int

    @State private var name: String
    @State private var isEnabled: Bool
    @State private var pattern: SMSPattern
    @State private var sample: String

    init(bank: BankProfile? = nil, nextOrder: Int = 0) {
        self.bank = bank
        self.nextOrder = nextOrder
        _name = State(initialValue: bank?.name ?? "")
        _isEnabled = State(initialValue: bank?.isEnabled ?? true)
        _pattern = State(initialValue: bank?.pattern ?? BankPresets.generic)
        _sample = State(initialValue: bank?.imports.last?.rawText ?? "")
    }

    private var invalidFields: Bool {
        ![pattern.amountPattern, pattern.merchantPattern, pattern.datePattern, pattern.lastFourPattern].allSatisfy(SMSParser.isValidRegex)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nombre del banco", text: $name)
                    Toggle("Activo", isOn: $isEnabled)
                    TextField("Palabras clave (separadas por coma)", text: $pattern.requiredKeywords)
                        .autocorrectionDisabled()
                }

                Section {
                    regexField("Monto", text: $pattern.amountPattern)
                    regexField("Comercio", text: $pattern.merchantPattern)
                    regexField("Fecha", text: $pattern.datePattern)
                    TextField("Formato de fecha (ej. d/M/yy H:mm)", text: $pattern.dateFormat)
                        .font(.callout.monospaced())
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    regexField("Últimos 4 dígitos", text: $pattern.lastFourPattern)
                } header: {
                    Text("Patrones (expresiones regulares)")
                } footer: {
                    Text("Cada patrón toma el primer grupo entre paréntesis. No distingue mayúsculas de minúsculas.")
                }

                Section {
                    TextEditor(text: $sample)
                        .frame(minHeight: 90)
                        .font(.callout)
                    tester
                } header: {
                    Text("Probar con un SMS")
                }
            }
            .navigationTitle(bank == nil ? "Nuevo banco" : "Editar banco")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: save)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || invalidFields)
                }
            }
        }
    }

    private func regexField(_ title: LocalizedStringKey, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField(title, text: text, axis: .vertical)
                .font(.callout.monospaced())
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !SMSParser.isValidRegex(text.wrappedValue) {
                Text("Expresión regular inválida")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    @ViewBuilder
    private var tester: some View {
        if sample.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Text("Pega un SMS de ejemplo para ver qué se extrae.")
                .foregroundStyle(.secondary)
        } else {
            let matches = SMSParser.matchesKeywords(sample, pattern: pattern)
            let parsed = SMSParser.parse(sample, pattern: pattern)
            Label(
                matches ? "Coincide con las palabras clave" : "No contiene todas las palabras clave",
                systemImage: matches ? "checkmark.circle.fill" : "xmark.circle.fill"
            )
            .foregroundStyle(matches ? .green : .red)
            LabeledContent("Monto", value: parsed.amount.map(Money.format) ?? "—")
            LabeledContent("Comercio", value: parsed.merchant ?? "—")
            LabeledContent("Fecha", value: parsed.date?.formatted(date: .abbreviated, time: .shortened) ?? "—")
            LabeledContent("Últimos 4", value: parsed.lastFour ?? "—")
        }
    }

    private func save() {
        let target: BankProfile
        if let bank {
            target = bank
        } else {
            target = BankProfile(name: "", pattern: pattern, sortOrder: nextOrder)
            context.insert(target)
        }
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.isEnabled = isEnabled
        target.pattern = pattern
        try? context.save()
        dismiss()
    }
}
