import SwiftUI
import UIKit

/// Muestra un monto en COP respetando "Ocultar montos".
struct AmountText: View {
    let amount: Int
    @AppStorage(SettingsKeys.hideAmounts) private var hideAmounts = false

    var body: some View {
        Text(hideAmounts ? Money.hidden : Money.format(amount))
            .monospacedDigit()
            .contentTransition(.numericText())
    }
}

struct HideAmountsButton: View {
    @AppStorage(SettingsKeys.hideAmounts) private var hideAmounts = false

    var body: some View {
        Button {
            withAnimation { hideAmounts.toggle() }
        } label: {
            Image(systemName: hideAmounts ? "eye.slash.fill" : "eye.fill")
        }
        .accessibilityLabel(hideAmounts ? Text("Mostrar montos") : Text("Ocultar montos"))
    }
}

/// Campo de monto en pesos con separador de miles mientras se escribe.
struct MoneyField: View {
    let title: LocalizedStringKey
    @Binding var amount: Int
    @State private var text = ""

    init(_ title: LocalizedStringKey, amount: Binding<Int>) {
        self.title = title
        self._amount = amount
    }

    var body: some View {
        HStack(spacing: 4) {
            Text(verbatim: "$")
                .foregroundStyle(.secondary)
            TextField(title, text: $text)
                .keyboardType(.numberPad)
                .monospacedDigit()
        }
        .onAppear {
            text = amount > 0 ? Money.grouped(amount) : ""
        }
        .onChange(of: text) { _, newValue in
            let digits = String(newValue.filter(\.isNumber).prefix(13))
            let value = Int(digits) ?? 0
            let formatted = value > 0 ? Money.grouped(value) : ""
            if formatted != newValue { text = formatted }
            if amount != value { amount = value }
        }
        .onChange(of: amount) { _, newValue in
            let current = Int(text.filter(\.isNumber)) ?? 0
            if current != newValue {
                text = newValue > 0 ? Money.grouped(newValue) : ""
            }
        }
    }
}

struct StatCard: View {
    let title: LocalizedStringKey
    let amount: Int
    let systemImage: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            AmountText(amount: amount)
                .font(.title2.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct CategoryIcon: View {
    let symbol: String
    let colorHex: String
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Color(hex: colorHex), in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
    }
}

struct PersonAvatar: View {
    let person: Person?
    var size: CGFloat = 36

    var body: some View {
        Text(person?.initials ?? "?")
            .font(.system(size: size * 0.38, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Color.accentColor.gradient, in: Circle())
    }
}

struct BigButtonLabel: View {
    let title: LocalizedStringKey
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 34)
    }
}

struct ColorSwatchPicker: View {
    @Binding var selection: String

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 6), spacing: 12) {
            ForEach(Palette.colors, id: \.self) { hex in
                Circle()
                    .fill(Color(hex: hex))
                    .frame(height: 38)
                    .overlay {
                        if hex == selection {
                            Image(systemName: "checkmark")
                                .font(.headline.bold())
                                .foregroundStyle(.white)
                        }
                    }
                    .onTapGesture { selection = hex }
                    .accessibilityAddTraits(.isButton)
            }
        }
        .padding(.vertical, 6)
    }
}

extension View {
    /// Botón "Listo" sobre el teclado numérico.
    func keyboardDoneButton() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Listo") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
        }
    }
}
