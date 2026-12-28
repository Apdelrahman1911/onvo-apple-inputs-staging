/// Error codes a game may see. Anything else could tell it about the account or the service.
enum PageErrors {
    private static let storage: Set<String> = [
        "offline", "group_changed", "suspended", "conflict", "quota_exceeded", "rate_limited", "validation_failed",
        "unauthorized", "forbidden", "not_found", "session_changed", "account_required", "invalid_command",
    ]

    static func storage(_ error: any Error) -> PlayError {
        guard let error = error as? PlayError, storage.contains(error.code) else { return PlayError("storage_unavailable") }
        return PlayError(error.code)
    }

    /// The room's own word for a refusal.
    static func command(_ error: any Error) -> String { word((error as? PlayError)?.code ?? "") }

    /// Codes are words like `stale_version`. Text with anything else in it, such as a digit, could
    /// be an id or a token and stays here.
    static func word(_ code: String) -> String {
        guard (1 ... 48).contains(code.utf8.count),
              code.utf8.allSatisfy({ RoomRules.isLowercase($0) || $0 == UInt8(ascii: "_") }) else { return "unavailable" }
        return code
    }
}
