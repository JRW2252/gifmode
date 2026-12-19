import Foundation
import Security
import ApplicationServices
import ServiceManagement

enum Keychain {
    private static let service = "gifmode"

    static func get(_ account: String) -> String {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func set(_ value: String, for account: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: service,
                                   kSecAttrAccount as String: account]
        SecItemDelete(base as CFDictionary)
        guard !value.isEmpty else { return }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(add as CFDictionary, nil)
    }
}

@MainActor
@Observable
final class AppSettings {
    static let shared = AppSettings()

    /// Only change these through `saveKey`/`removeKey`, so the previous key is kept for restore.
    private(set) var giphyKey: String
    private(set) var klipyKey: String
    var rating: String { didSet { UserDefaults.standard.set(rating, forKey: "rating") } }
    var autoPaste: Bool { didSet { UserDefaults.standard.set(autoPaste, forKey: "autoPaste") } }

    /// Stable anonymous id; KLIPY asks for a per-user identifier.
    let customerID: String

    private init() {
        giphyKey = Keychain.get("giphy")
        klipyKey = Keychain.get("klipy")
        let d = UserDefaults.standard
        rating = d.string(forKey: "rating") ?? "pg-13"
        autoPaste = d.object(forKey: "autoPaste") as? Bool ?? true
        if let id = d.string(forKey: "customerID") { customerID = id }
        else { customerID = UUID().uuidString; d.set(customerID, forKey: "customerID") }
    }

    var providers: [GIFProvider] {
        var p: [GIFProvider] = []
        let g = giphyKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let k = klipyKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !g.isEmpty { p.append(GiphyProvider(apiKey: g)) }
        if !k.isEmpty { p.append(KlipyProvider(apiKey: k, customerID: customerID)) }
        return p
    }

    // MARK: API keys

    enum Source: String, CaseIterable, Identifiable {
        case giphy, klipy
        var id: String { rawValue }
        var name: String { self == .giphy ? "GIPHY" : "KLIPY" }
        var signupURL: URL {
            URL(string: self == .giphy ? "https://developers.giphy.com/dashboard/" : "https://klipy.com/docs")!
        }
    }

    func key(_ s: Source) -> String { s == .giphy ? giphyKey : klipyKey }

    /// The key that was in place before the last change or removal, if any.
    func previousKey(_ s: Source) -> String { Keychain.get("\(s.rawValue).previous") }

    func provider(_ s: Source, key: String) -> GIFProvider {
        s == .giphy ? GiphyProvider(apiKey: key) : KlipyProvider(apiKey: key, customerID: customerID)
    }

    func saveKey(_ value: String, for s: Source) {
        let new = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let old = key(s)
        guard new != old else { return }
        if !old.isEmpty { Keychain.set(old, for: "\(s.rawValue).previous") }
        Keychain.set(new, for: s.rawValue)
        if s == .giphy { giphyKey = new } else { klipyKey = new }
    }

    func removeKey(_ s: Source) { saveKey("", for: s) }

    /// Swaps the current and previous keys, so a restore can itself be undone.
    func restorePreviousKey(_ s: Source) {
        let prev = previousKey(s)
        guard !prev.isEmpty else { return }
        saveKey(prev, for: s)
    }

    // MARK: Global shortcut

    private(set) var shortcut = Shortcut.load()

    /// Registers the new shortcut, falling back to the old one if it can't be used.
    /// Returns an error message, or nil on success.
    func applyShortcut(_ s: Shortcut) -> String? {
        if HotKey.shared.register(s) {
            shortcut = s
            s.save()
            return nil
        }
        HotKey.shared.register(shortcut)
        return "\(s.display) is already in use. Try another combination."
    }

    // MARK: Launch at login

    private(set) var loginStatus: SMAppService.Status = SMAppService.mainApp.status
    private(set) var loginError: String?

    var launchAtLogin: Bool { loginStatus == .enabled || loginStatus == .requiresApproval }

    func setLaunchAtLogin(_ on: Bool) {
        loginError = nil
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            loginError = error.localizedDescription
        }
        refreshLoginStatus()
    }

    func refreshLoginStatus() {
        let s = SMAppService.mainApp.status
        if s != loginStatus { loginStatus = s }
    }

    /// Turn it on once, the first time gifmode runs from /Applications; after that the user's choice sticks.
    func enableLaunchAtLoginOnFirstRun() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: "loginItemConfigured"),
              Bundle.main.bundlePath.hasPrefix("/Applications/") else { return }
        setLaunchAtLogin(true)
        if loginError == nil { d.set(true, forKey: "loginItemConfigured") }
    }

    var accessibilityTrusted: Bool { AXIsProcessTrusted() }
    private(set) var trusted = AXIsProcessTrusted()
    func refreshTrust() { let t = AXIsProcessTrusted(); if t != trusted { trusted = t } }

    func requestAccessibility() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }
}
