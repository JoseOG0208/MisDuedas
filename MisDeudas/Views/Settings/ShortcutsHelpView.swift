import SwiftUI

struct ShortcutsHelpView: View {
    var body: some View {
        List {
            Section {
                step(1, "Abre la app Atajos y ve a la pestaña Automatización.")
                step(2, "Toca + (o Nueva automatización) y elige Mensaje.")
                step(3, "En «El mensaje contiene» escribe COMPRA. En «Remitente» elige el contacto o número corto del banco (AV Villas).")
                step(4, "Marca «Ejecutar inmediatamente» y desactiva «Notificar al ejecutar» si no quieres el aviso.")
                step(5, "Toca Siguiente › Nueva automatización en blanco › Agregar acción, busca «Mis Deudas» y elige «Registrar SMS de compra».")
                step(6, "Toca el campo «Texto del mensaje» y selecciona la variable «Entrada del atajo» (Shortcut Input) › Contenido.")
                step(7, "Guarda. Cada SMS de compra llegará a la bandeja «Por clasificar».")
            } header: {
                Text("Automatización de Atajos")
            } footer: {
                Text("Si la app no está firmada (pasaron 7 días con cuenta gratuita), la automatización fallará. Los SMS siguen en Mensajes: puedes pegarlos después desde la bandeja.")
            }
        }
        .navigationTitle("Atajos")
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(verbatim: "\(number)")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(Color.accentColor, in: Circle())
            Text(text)
        }
        .padding(.vertical, 4)
    }
}
