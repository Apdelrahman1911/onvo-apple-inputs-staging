import Foundation

/// Runs one job per key, however many callers ask for it. The job is cancelled when its last
/// caller goes away, so scrolling past a picture also stops its download.
actor SharedWork<Key: Hashable & Sendable, Value: Sendable> {
    private struct Job {
        let id: Int
        let task: Task<Value, Error>
        var callers: Int
    }

    private var jobs: [Key: Job] = [:]
    private var lastID = 0

    func value(for key: Key, work: @escaping @Sendable () async throws -> Value) async throws -> Value {
        let (id, task) = join(key, work: work)
        return try await withTaskCancellationHandler {
            let value = try await task.value
            // A caller that gave up must not act on the result others waited for.
            try Task.checkCancellation()
            return value
        } onCancel: {
            Task { await self.leave(key, id: id) }
        }
    }

    private func join(_ key: Key, work: @escaping @Sendable () async throws -> Value) -> (Int, Task<Value, Error>) {
        if let job = jobs[key] {
            jobs[key]?.callers += 1
            return (job.id, job.task)
        }
        lastID += 1
        let id = lastID
        let task = Task {
            // Runs on success and failure alike: a finished job never answers later callers.
            defer { finish(key, id: id) }
            return try await work()
        }
        jobs[key] = Job(id: id, task: task, callers: 1)
        return (id, task)
    }

    private func leave(_ key: Key, id: Int) {
        guard let job = jobs[key], job.id == id else { return }
        if job.callers > 1 {
            jobs[key]?.callers -= 1
        } else {
            // Forget the job at once, so the next caller starts a fresh one.
            jobs[key] = nil
            job.task.cancel()
        }
    }

    private func finish(_ key: Key, id: Int) {
        if jobs[key]?.id == id { jobs[key] = nil }
    }
}
