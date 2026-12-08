import SwiftUI
import SwiftData
import UserNotifications

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(LockManager.self) private var lock

    @AppStorage(SettingsKeys.appearance) private var appearance = AppearanceMode.system.rawValue
    @AppStorage(SettingsKeys.faceIDEnabled) private var faceIDEnabled = false
    @AppStorage(SettingsKeys.hideAmounts) private var hideAmounts = false
    @AppStorage(SettingsKeys.cardRemindersEnabled) private var cardReminders = true
    @AppStorage(SettingsKeys.collectRemindersEnabled) private var collectReminders = true
    @AppStorage(SettingsKeys.collectDay) private var collectDay = 5
    @AppStorage(SettingsKeys.reminderMinutes) private var reminderMinutes = 9 * 60
    @AppStorage(SettingsKeys.notifyImports) private var notifyImports = true

    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined

    private var reminderTime: Binding<Date> {
        Binding(
            get: { DateHelpers.at(.now, minutes: reminderMinutes) },
            set: { date in
                let c = DateHelpers.calendar.dateComponents([.hour, .minute], from: date)
                reminderMinutes = (c.hour ?? 9) * 60 + (c.minute ?? 0)
            }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Apariencia") {
                    Picker("Modo", selection: $appearance) {
                        ForEach(AppearanceMode.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Toggle(isOn: Binding(get: { faceIDEnabled }, set: setFaceID)) {
                        Label("Bloquear con \(Biometrics.biometryName)", systemImage: Biometrics.biometrySymbol)
                    }
                    Toggle(isOn: $hideAmounts) {
                        Label("Ocultar montos", systemImage: "eye.slash")
                    }
                } header: {
                    Text("Privacidad")
                } footer: {
                    Text("También puedes ocultar o mostrar los montos con el botón del ojo en cada pantalla.")
                }

                notificationsSection

                Section("Datos") {
                    NavigationLink {
                        CategoriesView()
                    } label: {
                        Label("Categorías", systemImage: "square.grid.2x2.fill")
                    }
                    NavigationLink {
                        BankProfilesView()
                    } label: {
                        Label("Bancos y patrones de SMS", systemImage: "building.columns.fill")
                    }
                    Button {
                        Router.shared.showInbox = true
                    } label: {
                        Label("Bandeja por clasificar", systemImage: "tray.full.fill")
                    }
                    NavigationLink {
                        ShortcutsHelpView()
                    } label: {
                        Label("Cómo configurar Atajos", systemImage: "square.2.layers.3d.fill")
                    }
                }

                BackupSection()

                Section {
                    LabeledContent("Versión", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                } footer: {
                    Text("Todos los datos se guardan solo en este iPhone. Haz respaldos periódicos en la app Archivos.")
                }
            }
            .navigationTitle("Ajustes")
            .task { notificationStatus = await NotificationScheduler.shared.authorizationStatus() }
            .onChange(of: cardReminders) { _, _ in context.saveAndRefresh() }
            .onChange(of: collectReminders) { _, _ in context.saveAndRefresh() }
            .onChange(of: collectDay) { _, _ in context.saveAndRefresh() }
            .onChange(of: reminderMinutes) { _, _ in context.saveAndRefresh() }
            .onChange(of: hideAmounts) { _, _ in context.saveAndRefresh() }
        }
    }

    private var notificationsSection: some View {
        Section {
            if notificationStatus == .denied {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Label("Notificaciones desactivadas. Abrir Configuración", systemImage: "bell.slash.fill")
                        .foregroundStyle(.red)
                }
            } else if notificationStatus == .notDetermined {
                Button {
                    Task {
                        _ = await NotificationScheduler.shared.requestAuthorization()
                        notificationStatus = await NotificationScheduler.shared.authorizationStatus()
                        context.saveAndRefresh()
                    }
                } label: {
                    Label("Permitir notificaciones", systemImage: "bell.badge.fill")
                }
            }
            Toggle("Pagos de tarjetas", isOn: $cardReminders)
            Toggle("Cobros a personas", isOn: $collectReminders)
            if collectReminders {
                Stepper(value: $collectDay, in: 1...31) {
                    Text("Día de cobro: \(collectDay) de cada mes")
                }
            }
            DatePicker("Hora de los avisos", selection: reminderTime, displayedComponents: .hourAndMinute)
            Toggle("Avisar compras importadas por SMS", isOn: $notifyImports)
        } header: {
            Text("Notificaciones")
        } footer: {
            Text("Los días de anticipación del pago se configuran en cada tarjeta.")
        }
    }

    private func setFaceID(_ enabled: Bool) {
        Task {
            // Confirmar identidad antes de cambiar el ajuste.
            let ok = await Biometrics.authenticate(reason: String(localized: "Confirma para cambiar el bloqueo"))
            if ok {
                faceIDEnabled = enabled
                if !enabled { lock.isLocked = false }
            }
        }
    }
}

struct BackupSection: View {
    @Environment(\.modelContext) private var context

    @State private var exportDocument: BackupDocument?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var pendingRestore: BackupFile?
    @State private var message: String?

    private var fileName: String {
        "MisDeudas-" + Date.now.formatted(.iso8601.year().month().day())
    }

    var body: some View {
        Section {
            Button {
                exportBackup()
            } label: {
                Label("Exportar respaldo (JSON)", systemImage: "square.and.arrow.up")
            }
            .fileExporter(
                isPresented: $showExporter,
                document: exportDocument,
                contentType: .json,
                defaultFilename: fileName
            ) { result in
                switch result {
                case .success:
                    message = String(localized: "Respaldo guardado en Archivos.")
                case .failure(let error):
                    message = error.localizedDescription
                }
            }

            Button {
                showImporter = true
            } label: {
                Label("Importar respaldo", systemImage: "square.and.arrow.down")
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                readBackup(result)
            }
        } header: {
            Text("Respaldo")
        } footer: {
            Text("Importar reemplaza todos los datos actuales por los del archivo.")
        }
        .alert(
            "¿Reemplazar todos los datos?",
            isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } })
        ) {
            Button("Cancelar", role: .cancel) {}
            Button("Reemplazar", role: .destructive) {
                restore()
            }
        } message: {
            if let pendingRestore {
                Text("El respaldo contiene: \(pendingRestore.summary) Se borrarán los datos actuales.")
            }
        }
        .alert(
            "Respaldo",
            isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message ?? "")
        }
    }

    private func exportBackup() {
        do {
            let backup = try BackupService.makeBackup(context: context)
            exportDocument = BackupDocument(data: try BackupService.encode(backup))
            showExporter = true
        } catch {
            message = error.localizedDescription
        }
    }

    private func readBackup(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            pendingRestore = try BackupService.decode(data)
        } catch {
            message = error.localizedDescription
        }
    }

    private func restore() {
        guard let backup = pendingRestore else { return }
        do {
            try BackupService.restore(backup, context: context)
            context.saveAndRefresh()
            message = String(localized: "Datos restaurados correctamente.")
        } catch {
            message = error.localizedDescription
        }
        pendingRestore = nil
    }
}
