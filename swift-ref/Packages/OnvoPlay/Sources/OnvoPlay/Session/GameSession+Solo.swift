/// Playing alone: one save, kept in memory and written to the store in the background.
extension GameSession {
    enum SoloChange {
        case store(RawJSON)
        case clear
    }

    public func hasSoloSave() async -> Bool {
        await loadSolo()
        return soloSave != nil
    }

    /// Starts the game's own save over. Does nothing in a room. The running page is not told and
    /// can no longer save, so that it cannot bring the old progress back: load it again.
    public func resetSoloSave() async {
        await loadSolo()
        guard link == nil, !isClosed else { return }
        sessionID = makeID()
        soloSave = nil
        soloVersion = 0
        write(.clear)
        await writing?.value
    }

    func loadSolo() async {
        guard !isSoloLoaded else { return }
        let stored = await soloLoading.value
        // Another caller may have been faster, and the game may have saved since.
        guard !isSoloLoaded else { return }
        isSoloLoaded = true
        keep(stored)
    }

    /// A saved `null` is what a game has before its first save.
    private func keep(_ save: RawJSON?) { soloSave = save == .null ? nil : save }

    func saveSolo(_ save: RawJSON) {
        keep(save)
        soloVersion += 1
        write(.store(save))
        sendView()
    }

    /// One write at a time, in order. A save that is already replaced by a newer one is skipped.
    private func write(_ change: SoloChange) {
        unwritten = change
        guard writing == nil else { return }
        writing = Task {
            while let next = unwritten {
                unwritten = nil
                switch next {
                case .store(let save): await soloStore.store(save)
                case .clear: await soloStore.clear()
                }
            }
            writing = nil
        }
    }
}
