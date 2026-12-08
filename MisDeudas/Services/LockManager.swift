import SwiftUI
import LocalAuthentication

enum Biometrics {
    /// Usa Face ID / Touch ID con respaldo del código del iPhone.
    static func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // Sin código configurado en el iPhone no hay forma de autenticar; no bloqueamos al usuario.
            return true
        }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            return false
        }
    }

    static var isAvailable: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    static var biometryName: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return String(localized: "Código del iPhone")
        }
    }

    static var biometrySymbol: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .touchID: return "touchid"
        case .opticID: return "opticid"
        default: return "faceid"
        }
    }
}

@Observable
@MainActor
final class LockManager {
    var isLocked: Bool
    private(set) var isAuthenticating = false

    init() {
        isLocked = UserDefaults.standard.bool(forKey: SettingsKeys.faceIDEnabled)
    }

    var isEnabled: Bool { UserDefaults.standard.bool(forKey: SettingsKeys.faceIDEnabled) }

    func lockIfNeeded() {
        if isEnabled { isLocked = true }
    }

    func unlock() async {
        guard isLocked, !isAuthenticating else { return }
        guard isEnabled else {
            isLocked = false
            return
        }
        isAuthenticating = true
        let ok = await Biometrics.authenticate(reason: String(localized: "Desbloquea Mis Deudas"))
        isAuthenticating = false
        if ok { isLocked = false }
    }
}

/// Ventana por encima de todo (incluidas hojas) para el bloqueo y el velo de privacidad.
@MainActor
final class PrivacyCover {
    static let shared = PrivacyCover()
    private var window: UIWindow?

    func show(lock: LockManager) {
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState != .unattached })
        else { return }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        let host = UIHostingController(rootView: LockView().environment(lock))
        host.view.backgroundColor = .clear
        window.rootViewController = host
        window.overrideUserInterfaceStyle = (AppearanceMode(rawValue: UserDefaults.standard.string(forKey: SettingsKeys.appearance) ?? "") ?? .system).interfaceStyle
        window.isHidden = false
        self.window = window
    }

    func hide() {
        window?.isHidden = true
        window = nil
    }
}
