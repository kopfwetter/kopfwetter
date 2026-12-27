import Capacitor
import Foundation
import LocalAuthentication
import Security

/// Biometric unlocking: the app's secret (the data key) is in the Keychain, on this device only
/// (no backup, no iCloud) and only readable after Face ID / Touch ID with the currently enrolled biometrics
/// (biometryCurrentSet: new fingerprints or a new face make the entry unusable).
@objc(KwBiometricPlugin)
public class KwBiometricPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "KwBiometricPlugin"
    public let jsName = "KwBiometric"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "isAvailable", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "store", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "load", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "remove", returnType: CAPPluginReturnPromise),
    ]

    private let service = "app.kopfwetter.unlock.v1"
    private let account = "dek"

    private var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    @objc func isAvailable(_ call: CAPPluginCall) {
        let ctx = LAContext()
        var err: NSError?
        let ok = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err)
        var type = "none"
        switch ctx.biometryType {
        case .faceID: type = "face"
        case .touchID: type = "fingerprint"
        default: if #available(iOS 17.0, *), ctx.biometryType == .opticID { type = "iris" }
        }
        var reason = ""
        if let code = err?.code, code == LAError.biometryNotEnrolled.rawValue { reason = "none-enrolled" }
        else if !ok { reason = "unavailable" }
        call.resolve(["available": ok, "type": type, "reason": reason, "stored": exists()])
    }

    @objc func store(_ call: CAPPluginCall) {
        guard let secret = call.getString("secret"), let data = secret.data(using: .utf8), !data.isEmpty else {
            call.reject("secret missing", "BAD_INPUT"); return
        }
        let ctx = LAContext()
        ctx.localizedCancelTitle = call.getString("cancel")
        ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: call.getString("title") ?? "Kopfwetter") { ok, error in
            guard ok else { self.rejectAuth(call, error); return }
            SecItemDelete(self.baseQuery as CFDictionary)
            var acErr: Unmanaged<CFError>?
            guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
                                                               .biometryCurrentSet, &acErr) else {
                call.reject("access control failed", "STORE_FAILED"); return
            }
            var add = self.baseQuery
            add[kSecValueData as String] = data
            add[kSecAttrAccessControl as String] = access
            let status = SecItemAdd(add as CFDictionary, nil)
            if status == errSecSuccess { call.resolve() } else { call.reject("keychain \(status)", "STORE_FAILED") }
        }
    }

    @objc func load(_ call: CAPPluginCall) {
        guard exists() else { call.reject("nothing stored", "NOT_STORED"); return }
        let ctx = LAContext()
        ctx.localizedCancelTitle = call.getString("cancel")
        ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: call.getString("title") ?? "Kopfwetter") { ok, error in
            guard ok else { self.rejectAuth(call, error); return }
            var q = self.baseQuery
            q[kSecReturnData as String] = true
            q[kSecMatchLimit as String] = kSecMatchLimitOne
            q[kSecUseAuthenticationContext as String] = ctx          // already confirmed: no second prompt
            var out: AnyObject?
            let status = SecItemCopyMatching(q as CFDictionary, &out)
            switch status {
            case errSecSuccess:
                guard let d = out as? Data, let s = String(data: d, encoding: .utf8) else { call.reject("bad data", "LOAD_FAILED"); return }
                call.resolve(["secret": s])
            case errSecItemNotFound, errSecAuthFailed:
                SecItemDelete(self.baseQuery as CFDictionary)         // biometrics have changed
                call.reject("biometrics changed", "INVALIDATED")
            case errSecUserCanceled:
                call.reject("canceled", "CANCELED")
            default:
                call.reject("keychain \(status)", "LOAD_FAILED")
            }
        }
    }

    @objc func remove(_ call: CAPPluginCall) {
        SecItemDelete(baseQuery as CFDictionary)
        call.resolve()
    }

    /// Is there an entry? Without a biometric prompt (interactionNotAllowed).
    private func exists() -> Bool {
        let ctx = LAContext()
        ctx.interactionNotAllowed = true
        var q = baseQuery
        q[kSecUseAuthenticationContext as String] = ctx
        q[kSecReturnAttributes as String] = true
        let status = SecItemCopyMatching(q as CFDictionary, nil)
        return status == errSecSuccess || status == errSecInteractionNotAllowed
    }

    private func rejectAuth(_ call: CAPPluginCall, _ error: Error?) {
        let code = (error as? LAError)?.code
        switch code {
        case .userCancel?, .appCancel?, .systemCancel?, .userFallback?: call.reject("canceled", "CANCELED")
        case .biometryLockout?: call.reject("locked out", "LOCKOUT")
        default: call.reject(error?.localizedDescription ?? "auth failed", "AUTH_ERROR")
        }
    }
}
