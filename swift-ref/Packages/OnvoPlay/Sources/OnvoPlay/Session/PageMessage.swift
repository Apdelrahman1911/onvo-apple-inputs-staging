/// The messages `GameSession` sends to a page, as player/bridge.js reads them.
struct PageMessage {
    let kind: PageOutbox.Kind
    let json: RawJSON

    private init(_ kind: PageOutbox.Kind, _ type: String, _ fields: [(String, RawJSON?)]) {
        self.kind = kind
        json = .object([("type", RawJSON(type))] + fields)
    }

    static func view(_ view: RawJSON, storageMode: String) -> PageMessage {
        PageMessage(.view, "view", [("payload", view), ("storageMode", RawJSON(storageMode))])
    }

    static func answer(_ id: Int, _ result: RawJSON?) -> PageMessage {
        PageMessage(.answer, "ack", [("id", RawJSON(id)), ("result", result)])
    }

    static func refusal(_ id: Int, _ code: String) -> PageMessage {
        PageMessage(.answer, "ack", [("id", RawJSON(id)), ("error", RawJSON(code))])
    }

    // MARK: Room

    static func event(from seat: String, _ data: RawJSON) -> PageMessage {
        PageMessage(.news, "event", [("from", RawJSON(seat)), ("payload", data)])
    }

    static func signal(from seat: String, _ data: RawJSON) -> PageMessage {
        PageMessage(.motion(from: seat, name: nil), "signal", [("from", RawJSON(seat)), ("payload", data)])
    }

    static func sync(from seat: String, name: String, _ data: RawJSON, session: String) -> PageMessage {
        PageMessage(.motion(from: seat, name: name), "sync", [
            ("session", RawJSON(session)), ("from", RawJSON(seat)), ("name", RawJSON(name)), ("payload", data),
        ])
    }

    static func data(_ change: RoomDataChange, session: String) -> PageMessage {
        PageMessage(.news, "data", [("session", RawJSON(session)), ("payload", .object([
            ("collection", RawJSON(change.collection)), ("key", RawJSON(change.key)),
            ("revision", change.revision.map { RawJSON($0) } ?? .null),
        ]))])
    }

    // MARK: Player

    static func viewport(_ viewport: GameViewport) -> PageMessage {
        // The browser reports whole CSS pixels, and insets that never fall short.
        func size(_ value: Double) -> RawJSON { RawJSON(max(0, value.rounded())) }
        func inset(_ value: Double) -> RawJSON { RawJSON(max(0, value.rounded(.up))) }
        let insets = viewport.insets
        return PageMessage(.setting("viewport"), "viewport", [("payload", .object([
            ("width", size(viewport.width)),
            ("height", size(viewport.height)),
            ("insets", .object([
                ("top", inset(insets.top)), ("bottom", inset(insets.bottom)),
                ("left", inset(insets.left)), ("right", inset(insets.right)),
            ])),
            ("layout", RawJSON(viewport.layout.rawValue)),
            ("fullscreen", RawJSON(viewport.fullscreen)),
            ("collapsed", RawJSON(viewport.collapsed)),
        ]))])
    }

    static func focus(_ active: Bool) -> PageMessage {
        PageMessage(.focus, "focus", [("active", RawJSON(active))])
    }

    static func sound(_ enabled: Bool) -> PageMessage {
        PageMessage(.setting("sound"), "sound", [("enabled", RawJSON(enabled))])
    }

    /// Games only learn the sign.
    static func look(x: Double, y: Double) -> PageMessage {
        PageMessage(.setting("look"), "look", [("x", RawJSON(x < 0 ? -1 : 1)), ("y", RawJSON(y < 0 ? -1 : 1))])
    }

    static func graphics(_ settings: [(String, GraphicsValue)]) -> PageMessage {
        PageMessage(.setting("graphics"), "graphics", [("settings", .object(settings.map { name, value in
            switch value {
            case .flag(let flag): (name, RawJSON(flag))
            case .choice(let choice): (name, RawJSON(choice))
            }
        }))])
    }
}
