public enum JSONError: Error, Sendable, Equatable {
    case invalid
    case tooDeep
    case tooLarge
}
