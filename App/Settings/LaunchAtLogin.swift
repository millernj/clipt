import Observation
import ServiceManagement

/// clipt's login item. The system is the source of truth: the user can remove
/// clipt in System Settings → Login Items at any time, so the state is re-read
/// rather than saved.
@MainActor
@Observable
final class LaunchAtLogin {
    private(set) var status: SMAppService.Status
    /// Why the last change failed, or nil.
    private(set) var failure: String?

    init() {
        status = SMAppService.mainApp.status
    }

    /// On when registered, including while waiting for the user's approval.
    var isEnabled: Bool { status == .enabled || status == .requiresApproval }
    var needsApproval: Bool { status == .requiresApproval }

    func refresh() {
        status = SMAppService.mainApp.status
    }

    /// Registers or unregisters clipt. On failure the state stays as the system
    /// reports it, so a switch bound to `isEnabled` reverts, and `failure` says why.
    func setEnabled(_ enabled: Bool) {
        failure = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            failure = enabled
                ? "Couldn't add clipt to Login Items: \(error.localizedDescription)"
                : "Couldn't remove clipt from Login Items: \(error.localizedDescription)"
        }
        refresh()
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
