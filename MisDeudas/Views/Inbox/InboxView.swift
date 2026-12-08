import SwiftUI
import SwiftData

/// Bandeja "Por clasificar": compras que llegaron por SMS.
struct InboxView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(
        filter: #Predicate<SMSImport> { $0.statusRaw == "pending" || $0.statusRaw == "unrecognized" },
        sort: \SMSImport.receivedAt,
        order: .reverse
    )
    private var items: [SMSImport]

    @State private var selected: SMSImport?
    @State private var showPaste = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(items) { item in
                    Button {
                        selected = item
                    } label: {
                        InboxRow(item: item)
                    }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button(role: .destructive) {
                            discard(item)
                        } label: {
                            Label("Descartar", systemImage: "xmark.bin")
                        }
                    }
                    .contextMenu {
                        Button {
                            try? SMSImporter.reparse(item, context: context)
                        } label: {
                            Label("Volver a analizar", systemImage: "arrow.clockwise")
                        }
                        Button(role: .destructive) {
                            discard(item)
                        } label: {
                            Label("Descartar", systemImage: "xmark.bin")
                        }
                    }
                }
            }
            .overlay {
                if items.isEmpty {
                    ContentUnavailableView {
                        Label("Bandeja vacía", systemImage: "tray")
                    } description: {
                        Text("Las compras que lleguen por SMS aparecerán aquí para que decidas de quién son.")
                    }
                }
            }
            .navigationTitle("Por clasificar")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) { HideAmountsButton() }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    showPaste = true
                } label: {
                    BigButtonLabel(title: "Pegar SMS", systemImage: "doc.on.clipboard")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
            .sheet(item: $selected) { item in
                PurchaseFormView(smsImport: item)
            }
            .sheet(isPresented: $showPaste) {
                PasteSMSView()
            }
            #if DEBUG
            .task {
                if ProcessInfo.processInfo.arguments.contains("-openFirst") {
                    try? await Task.sleep(for: .milliseconds(600))
                    selected = items.first
                }
            }
            #endif
        }
    }

    private func discard(_ item: SMSImport) {
        item.status = .discarded
        try? context.save()
    }
}

struct InboxRow: View {
    let item: SMSImport

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.status == .unrecognized ? "questionmark.bubble.fill" : "message.fill")
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background((item.status == .unrecognized ? Color.gray : Color.green).gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(item.parsedMerchant ?? String(localized: "Mensaje sin reconocer"))
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                Text((item.parsedDate ?? item.receivedAt).formatted(.dateTime.day().month(.abbreviated).hour().minute()))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if let card = item.card {
                    Text(card.displayName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if let lastFour = item.parsedLastFour {
                    Label("Tarjeta ••\(lastFour) no registrada", systemImage: "exclamationmark.circle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                }
                if item.possibleDuplicate {
                    Label("Posible duplicado", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer()
            if let amount = item.parsedAmount {
                AmountText(amount: amount)
                    .font(.body.weight(.semibold))
            }
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

/// Registro manual: pegar el texto de un SMS.
struct PasteSMSView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var text = ""
    @State private var resultMessage: String?
    @State private var shouldClose = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 140)
                        .font(.callout)
                    PasteButton(payloadType: String.self) { strings in
                        Task { @MainActor in
                            text = strings.first ?? ""
                        }
                    }
                } header: {
                    Text("Texto del SMS")
                } footer: {
                    Text("En Mensajes, mantén presionado el SMS del banco, toca Copiar y pégalo aquí.")
                }
            }
            .navigationTitle("Pegar SMS")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: register) {
                    BigButtonLabel(title: "Registrar", systemImage: "tray.and.arrow.down.fill")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding()
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .alert(
                "Pegar SMS",
                isPresented: Binding(get: { resultMessage != nil }, set: { if !$0 { resultMessage = nil } })
            ) {
                Button("OK") {
                    if shouldClose { dismiss() }
                }
            } message: {
                Text(resultMessage ?? "")
            }
        }
    }

    private func register() {
        do {
            switch try SMSImporter.register(text: text, keepUnrecognized: true, context: context) {
            case .imported:
                shouldClose = true
                resultMessage = String(localized: "Compra agregada a la bandeja.")
            case .unrecognized:
                shouldClose = true
                resultMessage = String(localized: "Se guardó en la bandeja, pero no se reconoció el monto. Complétalo a mano.")
            case .duplicate:
                shouldClose = false
                resultMessage = String(localized: "Este SMS ya estaba registrado.")
            case .ignored, .empty:
                shouldClose = false
                resultMessage = String(localized: "El mensaje está vacío.")
            }
        } catch {
            shouldClose = false
            resultMessage = error.localizedDescription
        }
    }
}
