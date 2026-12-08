import SwiftUI
import SwiftData

struct CategoriesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SpendCategory.sortOrder) private var categories: [SpendCategory]
    @State private var editing: SpendCategory?
    @State private var showNew = false

    var body: some View {
        List {
            ForEach(categories) { category in
                Button {
                    editing = category
                } label: {
                    HStack(spacing: 12) {
                        CategoryIcon(symbol: category.symbol, colorHex: category.colorHex)
                        Text(category.name)
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("^[\(category.purchases.count) compra](inflect: true)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete(perform: delete)
            .onMove(perform: move)
        }
        .navigationTitle("Categorías")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
            ToolbarItem(placement: .bottomBar) {
                Button {
                    showNew = true
                } label: {
                    Label("Nueva categoría", systemImage: "plus.circle.fill")
                        .labelStyle(.titleAndIcon)
                        .font(.headline)
                }
            }
        }
        .sheet(item: $editing) { CategoryFormView(category: $0) }
        .sheet(isPresented: $showNew) { CategoryFormView(nextOrder: (categories.last?.sortOrder ?? 0) + 1) }
    }

    private func delete(_ offsets: IndexSet) {
        for index in offsets { context.delete(categories[index]) }
        try? context.save()
    }

    private func move(_ source: IndexSet, _ destination: Int) {
        var items = categories
        items.move(fromOffsets: source, toOffset: destination)
        for (index, item) in items.enumerated() { item.sortOrder = index }
        try? context.save()
    }
}

struct CategoryFormView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    let category: SpendCategory?
    let nextOrder: Int
    @State private var name: String
    @State private var symbol: String
    @State private var colorHex: String

    init(category: SpendCategory? = nil, nextOrder: Int = 0) {
        self.category = category
        self.nextOrder = nextOrder
        _name = State(initialValue: category?.name ?? "")
        _symbol = State(initialValue: category?.symbol ?? "tag.fill")
        _colorHex = State(initialValue: category?.colorHex ?? Palette.colors[0])
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        CategoryIcon(symbol: symbol, colorHex: colorHex, size: 48)
                        TextField("Nombre", text: $name)
                            .font(.title3)
                    }
                }
                Section("Color") {
                    ColorSwatchPicker(selection: $colorHex)
                }
                Section("Ícono") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                        ForEach(Palette.symbols, id: \.self) { item in
                            Image(systemName: item)
                                .font(.title3)
                                .frame(width: 44, height: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(item == symbol ? Color(hex: colorHex) : Color(.tertiarySystemFill))
                                )
                                .foregroundStyle(item == symbol ? Color.white : Color.primary)
                                .onTapGesture { symbol = item }
                                .accessibilityAddTraits(.isButton)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
            .navigationTitle(category == nil ? "Nueva categoría" : "Editar categoría")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        let trimmed = name.trimmingCharacters(in: .whitespaces)
                        if let category {
                            category.name = trimmed
                            category.symbol = symbol
                            category.colorHex = colorHex
                        } else {
                            context.insert(SpendCategory(name: trimmed, symbol: symbol, colorHex: colorHex, sortOrder: nextOrder))
                        }
                        try? context.save()
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
