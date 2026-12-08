import SwiftUI
import SwiftData

struct PeopleView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Person.name) private var people: [Person]

    @State private var showNew = false
    @State private var newName = ""
    @State private var blockedDelete: Person?

    private var sorted: [Person] {
        people.sorted {
            if $0.pendingBalance != $1.pendingBalance { return $0.pendingBalance > $1.pendingBalance }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    private var totalOwed: Int { people.reduce(0) { $0 + $1.pendingBalance } }

    var body: some View {
        NavigationStack {
            List {
                if !people.isEmpty {
                    Section {
                        StatCard(title: "Total que me deben", amount: totalOwed, systemImage: "arrow.down.circle.fill", tint: .green)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                }
                Section {
                    ForEach(sorted) { person in
                        NavigationLink(value: person) {
                            PersonRow(person: person)
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                delete(person)
                            } label: {
                                Label("Eliminar", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .overlay {
                if people.isEmpty {
                    ContentUnavailableView {
                        Label("Sin personas", systemImage: "person.2")
                    } description: {
                        Text("Agrega a las personas que usan tus tarjetas para llevar lo que te deben.")
                    } actions: {
                        Button {
                            showNew = true
                        } label: {
                            BigButtonLabel(title: "Agregar persona", systemImage: "person.badge.plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                }
            }
            .navigationTitle("Personas")
            .navigationDestination(for: Person.self) { PersonDetailView(person: $0) }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    HideAmountsButton()
                    Button {
                        showNew = true
                    } label: {
                        Image(systemName: "person.badge.plus")
                    }
                    .accessibilityLabel(Text("Agregar persona"))
                }
            }
            .alert("Nueva persona", isPresented: $showNew) {
                TextField("Nombre", text: $newName)
                Button("Cancelar", role: .cancel) { newName = "" }
                Button("Agregar") {
                    let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                    newName = ""
                    guard !name.isEmpty else { return }
                    context.insert(Person(name: name))
                    try? context.save()
                }
            }
            .alert(
                "No se puede eliminar",
                isPresented: Binding(get: { blockedDelete != nil }, set: { if !$0 { blockedDelete = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Esta persona tiene compras asociadas. Elimina o edita esas compras primero.")
            }
        }
    }

    private func delete(_ person: Person) {
        if person.shares.isEmpty {
            context.delete(person)
            context.saveAndRefresh()
        } else {
            blockedDelete = person
        }
    }
}

struct PersonRow: View {
    let person: Person

    var body: some View {
        HStack(spacing: 12) {
            PersonAvatar(person: person, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(person.name)
                    .font(.body.weight(.semibold))
                let pending = person.pendingShares.count
                Text(pending == 0 ? String(localized: "Al día") : inflected("^[\(pending) deuda pendiente](inflect: true)"))
                    .font(.caption)
                    .foregroundStyle(pending == 0 ? .green : .secondary)
            }
            Spacer()
            AmountText(amount: person.pendingBalance)
                .font(.body.weight(.semibold))
                .foregroundStyle(person.pendingBalance > 0 ? Color.primary : Color.secondary)
        }
        .padding(.vertical, 4)
    }
}
