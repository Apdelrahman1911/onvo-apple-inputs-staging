import LocalAuthentication

/// Face ID, Touch ID or the passcode before a step that would give an account away. The server
/// asks for no password there, so an unlocked phone in the wrong hands would be enough.
@MainActor
enum OwnerCheck {
    static func confirm() async -> Bool {
        let context = LAContext()
        var problem: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &problem) else {
            // A phone without a passcode has nothing to ask for. Its owner must not be locked out.
            return problem?.code == LAError.Code.passcodeNotSet.rawValue
        }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication,
                                                  localizedReason: tr("settings.security.confirmReason"))) ?? false
    }
}
