import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context
    @Environment(LockManager.self) private var lock
    @State private var router = Router.shared

    @AppStorage(SettingsKeys.appearance) private var appearance = AppearanceMode.system.rawValue
    @AppStorage(SettingsKeys.faceIDEnabled) private var faceIDEnabled = false

    @Query(filter: #Predicate<SMSImport> { $0.statusRaw == "pending" || $0.statusRaw == "unrecognized" })
    private var inbox: [SMSImport]

    private var shouldCover: Bool {
        lock.isLocked || (faceIDEnabled && scenePhase != .active)
    }

    var body: some View {
        TabView(selection: $router.selectedTab) {
            DashboardView()
                .tabItem { Label("Inicio", systemImage: "chart.pie.fill") }
                .tag(AppTab.dashboard)
            PurchasesView()
                .tabItem { Label("Compras", systemImage: "cart.fill") }
                .badge(inbox.count)
                .tag(AppTab.purchases)
            PeopleView()
                .tabItem { Label("Personas", systemImage: "person.2.fill") }
                .tag(AppTab.people)
            CardsView()
                .tabItem { Label("Tarjetas", systemImage: "creditcard.fill") }
                .tag(AppTab.cards)
            SettingsView()
                .tabItem { Label("Ajustes", systemImage: "gearshape.fill") }
                .tag(AppTab.settings)
        }
        .sheet(isPresented: $router.showInbox) {
            InboxView()
        }
        .task {
            Seeder.seedIfNeeded(context)
            #if DEBUG
            DemoData.loadIfRequested(context)
            #endif
            AppearanceMode.apply(appearance)
            await lock.unlock()
            await NotificationScheduler.shared.reschedule(context: context)
        }
        .onChange(of: appearance) { _, newValue in
            AppearanceMode.apply(newValue)
        }
        .onChange(of: shouldCover, initial: true) { _, cover in
            if cover {
                PrivacyCover.shared.show(lock: lock)
            } else {
                PrivacyCover.shared.hide()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                lock.lockIfNeeded()
            case .active:
                Task {
                    await lock.unlock()
                    await NotificationScheduler.shared.reschedule(context: context)
                }
            default:
                break
            }
        }
    }
}

struct LockView: View {
    @Environment(LockManager.self) private var lock

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThickMaterial)
                .ignoresSafeArea()
            VStack(spacing: 24) {
                Image(systemName: "creditcard.and.123")
                    .font(.system(size: 64, weight: .semibold))
                    .foregroundStyle(.tint)
                Text("Mis Deudas")
                    .font(.largeTitle.bold())
                if lock.isLocked {
                    Text("Tus datos están protegidos.")
                        .foregroundStyle(.secondary)
                    Button {
                        Task { await lock.unlock() }
                    } label: {
                        Label("Desbloquear con \(Biometrics.biometryName)", systemImage: Biometrics.biometrySymbol)
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 34)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .padding(.horizontal, 40)
                    .disabled(lock.isAuthenticating)
                }
            }
            .padding()
        }
    }
}
