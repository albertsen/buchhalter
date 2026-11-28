import Foundation

// Mac-only: Complete Books runs while the window may be hidden.

/// Keeps App Nap from throttling a Complete Books run while it goes on.
/// `.userInitiated` does not keep the Mac awake; a sleeping Mac pauses the
/// run, which goes on after wake.
@MainActor
final class CompletionActivity {
    static let shared = CompletionActivity()
    private var token: NSObjectProtocol?

    func update(_ active: Bool) {
        if active, token == nil {
            token = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Completing books")
        } else if !active, let token {
            ProcessInfo.processInfo.endActivity(token)
            self.token = nil
        }
    }
}
