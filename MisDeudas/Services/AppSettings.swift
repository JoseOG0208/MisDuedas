import SwiftUI
import UIKit

enum SettingsKeys {
    static let appearance = "appearance"
    static let hideAmounts = "hideAmounts"
    static let faceIDEnabled = "faceIDEnabled"
    static let cardRemindersEnabled = "cardRemindersEnabled"
    static let collectRemindersEnabled = "collectRemindersEnabled"
    static let collectDay = "collectDay"
    static let reminderMinutes = "reminderMinutes"
    static let notifyImports = "notifyImports"
    static let didSeed = "didSeed"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            appearance: AppearanceMode.system.rawValue,
            cardRemindersEnabled: true,
            collectRemindersEnabled: true,
            collectDay: 5,
            reminderMinutes: 9 * 60,
            notifyImports: true,
        ])
    }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .system: "Automático"
        case .light: "Claro"
        case .dark: "Oscuro"
        }
    }

    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }

    /// Aplica el modo a todas las ventanas (incluye hojas y la ventana de bloqueo).
    @MainActor
    static func apply(_ raw: String) {
        let style = (AppearanceMode(rawValue: raw) ?? .system).interfaceStyle
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows {
                window.overrideUserInterfaceStyle = style
            }
        }
    }
}

enum AppTab: Hashable {
    case dashboard, purchases, people, cards, settings
}

@Observable
@MainActor
final class Router {
    static let shared = Router()
    var selectedTab: AppTab = .dashboard
    var showInbox = false

    func handle(route: String?) {
        switch route {
        case "inbox":
            selectedTab = .purchases
            showInbox = true
        case "people":
            selectedTab = .people
        case "cards":
            selectedTab = .cards
        default:
            break
        }
    }
}
