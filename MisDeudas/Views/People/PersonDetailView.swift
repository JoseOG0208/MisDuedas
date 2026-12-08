import SwiftUI
import SwiftData

enum ShareFilter: String, CaseIterable, Identifiable {
    case pending, paid, all
    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .pending: "Pendientes"
        case .paid: "Pagadas"
        case .all: "Todas"
        }
    }
}

struct PersonDetailView: View {
    @Environment(\.modelContext) private var context
    @Bindable var person: Person

    @State private var filter: ShareFilter = .pending
    @State private var confirmPayAll = false
    @State private var renaming = false
    @State private var newName = ""
    @State private var editingPurchase: Purchase?

    private var shares: [PurchaseShare] {
        person.shares
            .filter {
                switch filter {
                case .pending: !$0.isPaid
                case .paid: $0.isPaid
                case .all: true
                }
            }
            .sorted { ($0.purchase?.date ?? .distantPast) > ($1.purchase?.date ?? .distantPast) }
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 6) {
                    Text("Saldo pendiente")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    AmountText(amount: person.pendingBalance)
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .foregroundStyle(person.pendingBalance > 0 ? Color.primary : Color.green)
                    HStack(spacing: 4) {
                        Text("Ya pagado:")
                        AmountText(amount: person.paidTotal)
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)

                if person.pendingBalance > 0 {
                    Button {
                        confirmPayAll = true
                    } label: {
                        BigButtonLabel(title: "Marcar todo como pagado", systemImage: "checkmark.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))

                    ShareLink(item: StatementBuilder.text(for: person)) {
                        BigButtonLabel(title: "Enviar estado de cuenta", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }
            }

            Section {
                Picker("Filtro", selection: $filter) {
                    ForEach(ShareFilter.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            Section("Historial") {
                if shares.isEmpty {
                    Text("Nada por aquí.")
                        .foregroundStyle(.secondary)
                }
                ForEach(shares) { share in
                    ShareRow(share: share) {
                        toggle(share)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        editingPurchase = share.purchase
                    }
                    .swipeActions(edge: .leading) {
                        Button {
                            toggle(share)
                        } label: {
                            Label(share.isPaid ? "No pagado" : "Pagado", systemImage: share.isPaid ? "arrow.uturn.backward" : "checkmark")
                        }
                        .tint(share.isPaid ? .orange : .green)
                    }
                }
            }

            Section {
                Toggle("Recordatorios de cobro", isOn: $person.remindersEnabled)
                    .onChange(of: person.remindersEnabled) { _, _ in context.saveAndRefresh() }
            } footer: {
                Text("Recibirás un aviso el día de cobro configurado en Ajustes mientras tenga saldo pendiente.")
            }
        }
        .navigationTitle(person.name)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                HideAmountsButton()
                Button {
                    newName = person.name
                    renaming = true
                } label: {
                    Image(systemName: "pencil")
                }
                .accessibilityLabel(Text("Cambiar nombre"))
            }
        }
        .alert("Cambiar nombre", isPresented: $renaming) {
            TextField("Nombre", text: $newName)
            Button("Cancelar", role: .cancel) {}
            Button("Guardar") {
                let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                person.name = name
                context.saveAndRefresh()
            }
        }
        .confirmationDialog("¿Marcar todas las deudas como pagadas?", isPresented: $confirmPayAll, titleVisibility: .visible) {
            Button("Marcar todo como pagado") {
                for share in person.pendingShares { share.setPaid(true) }
                context.saveAndRefresh()
            }
        }
        .sheet(item: $editingPurchase) { purchase in
            PurchaseFormView(purchase: purchase)
        }
    }

    private func toggle(_ share: PurchaseShare) {
        withAnimation {
            share.setPaid(!share.isPaid)
        }
        context.saveAndRefresh()
    }
}

struct ShareRow: View {
    let share: PurchaseShare
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: share.isPaid ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 30))
                    .foregroundStyle(share.isPaid ? Color.green : Color.secondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(share.isPaid ? Text("Marcar como no pagado") : Text("Marcar como pagado"))

            VStack(alignment: .leading, spacing: 3) {
                Text(share.purchase?.detail ?? "")
                    .font(.body.weight(.semibold))
                    .strikethrough(share.isPaid)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    if let date = share.purchase?.date {
                        Text(date, format: .dateTime.day().month(.abbreviated).year())
                    }
                    if let card = share.purchase?.card {
                        Text(verbatim: "·")
                        Text(card.name).lineLimit(1)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if let installments = share.purchase?.installments, installments > 1 {
                    HStack(spacing: 3) {
                        Text("\(installments) cuotas de")
                        AmountText(amount: share.installmentAmount)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                if share.isPaid, let paidAt = share.paidAt {
                    Text("Pagado el \(paidAt.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption)
                        .foregroundStyle(.green)
                }
            }
            Spacer()
            AmountText(amount: share.amount)
                .font(.body.weight(.semibold))
                .foregroundStyle(share.isPaid ? Color.secondary : Color.primary)
        }
        .padding(.vertical, 4)
    }
}

enum StatementBuilder {
    static func text(for person: Person) -> String {
        let pending = person.pendingShares.sorted { ($0.purchase?.date ?? .distantPast) < ($1.purchase?.date ?? .distantPast) }
        var lines = [String(localized: "Hola \(person.name), este es el detalle de lo pendiente:"), ""]
        for share in pending {
            let date = share.purchase?.date.formatted(date: .numeric, time: .omitted) ?? ""
            var line = "• \(date) \(share.purchase?.detail ?? ""): \(Money.format(share.amount))"
            if let installments = share.purchase?.installments, installments > 1 {
                line += " " + String(localized: "(\(installments) cuotas de \(Money.format(share.installmentAmount)))")
            }
            lines.append(line)
        }
        lines.append("")
        lines.append(String(localized: "Total pendiente: \(Money.format(person.pendingBalance))"))
        return lines.joined(separator: "\n")
    }
}
