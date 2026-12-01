import Foundation
import LoudibleScheduling

private actor ResumeGate {
    private var isOpen = false
    private var waiter: CheckedContinuation<Void, Never>?

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { waiter = $0 }
    }

    func open() {
        isOpen = true
        waiter?.resume()
        waiter = nil
    }
}

/// Runs download and M4B export requests in book order, with a limit across books.
public actor LoudibleDownloadQueue {
    public enum Kind: Sendable, Equatable {
        case download
        /// Produces an M4B; the worker may download the source first.
        case export
    }

    public struct Request: Sendable, Equatable {
        public let id: UUID
        public let bookID: String
        public let kind: Kind

        public init(id: UUID, bookID: String, kind: Kind) {
            self.id = id
            self.bookID = bookID
            self.kind = kind
        }
    }

    public enum State: Sendable, Equatable {
        case queued
        case running
        case waitingForResume
        case completed(URL)
        case failed(String)
        case cancelled

        public var isFinished: Bool {
            switch self {
            case .completed, .failed, .cancelled: true
            case .queued, .running, .waitingForResume: false
            }
        }
    }

    public struct Job: Sendable, Equatable {
        public let request: Request
        public var state: State
    }

    public struct Snapshot: Sendable, Equatable {
        public var jobs: [Job]
        public var isRunning: Bool
        public var isPaused: Bool

        public init(jobs: [Job] = [], isRunning: Bool = false, isPaused: Bool = false) {
            self.jobs = jobs
            self.isRunning = isRunning
            self.isPaused = isPaused
        }
    }

    /// Events that let a caller project queue lifecycle into its own job model.
    public enum Event: Sendable {
        case finished(UUID, State)
        case idle
    }

    /// Operations available to the caller's worker while a job holds a slot.
    public struct Context: Sendable {
        private let pause: @Sendable (@escaping @Sendable () async -> Void) async -> Void

        fileprivate init(pause: @escaping @Sendable (@escaping @Sendable () async -> Void) async -> Void) {
            self.pause = pause
        }

        /// Registers the pause, invokes `onPaused`, then waits for `resume()` or cancellation.
        public func pauseUntilResumed(onPaused: @escaping @Sendable () async -> Void = {}) async {
            await pause(onPaused)
        }
    }

    private let worker: @Sendable (Request, Context) async throws -> URL
    private let onEvent: @Sendable (Event) async -> Void
    private var scheduler: KeyedScheduler<UUID, String>
    private var snapshot = Snapshot()
    private var running: [UUID: Task<Void, Never>] = [:]
    private var pauseWaiters: [UUID: ResumeGate] = [:]
    private var finishWaiters: [CheckedContinuation<Void, Never>] = []
    private var isNotifyingIdle = false

    public init(
        maximumConcurrentBooks: Int = 3,
        worker: @escaping @Sendable (Request, Context) async throws -> URL,
        onEvent: @escaping @Sendable (Event) async -> Void = { _ in }
    ) {
        self.scheduler = KeyedScheduler(maximumConcurrent: maximumConcurrentBooks)
        self.worker = worker
        self.onEvent = onEvent
    }

    public var currentSnapshot: Snapshot { snapshot }

    /// Enqueues requests with unique IDs. The caller owns request validation and deduplication.
    public func enqueue(_ requests: [Request]) {
        guard !requests.isEmpty else { return }
        if !snapshot.isRunning { snapshot.jobs.removeAll() }
        for request in requests where !snapshot.jobs.contains(where: { $0.request.id == request.id }) {
            snapshot.jobs.append(Job(request: request, state: .queued))
            scheduler.enqueue(id: request.id, key: request.bookID)
        }
        if !scheduler.isIdle { snapshot.isRunning = true }
        schedule()
    }

    /// Cancels queued and active jobs; active jobs keep their slots through cleanup.
    public func cancel() async {
        for entry in scheduler.removeAllPending() {
            await finish(entry.id, as: .cancelled)
        }
        for task in running.values { task.cancel() }
        await finishIfIdle()
    }

    /// Cancels one unfinished job.
    public func cancel(_ id: UUID) async {
        if let task = running[id] {
            task.cancel()
        } else if scheduler.removePending(id: id) {
            await finish(id, as: .cancelled)
            schedule()
            await finishIfIdle()
        }
    }

    /// Wakes every paused worker; they decide whether to retry or pause again.
    public func resume() async {
        let waiters = pauseWaiters.values
        pauseWaiters.removeAll()
        setPaused(false)
        for waiter in waiters { await waiter.open() }
        schedule()
    }

    /// Waits until all work and its completion callbacks have finished.
    public func waitUntilFinished() async {
        guard snapshot.isRunning else { return }
        await withCheckedContinuation { finishWaiters.append($0) }
    }

    /// Forgets a finished run; ignored while work is active.
    public func clear() {
        guard !snapshot.isRunning else { return }
        snapshot = Snapshot()
    }

    private func index(of id: UUID) -> Int? { snapshot.jobs.firstIndex { $0.request.id == id } }

    private func schedule() {
        for entry in scheduler.reserveReady() {
            guard let index = index(of: entry.id) else { continue }
            snapshot.jobs[index].state = .running
            running[entry.id] = Task { await self.process(entry.id) }
        }
    }

    private func process(_ id: UUID) async {
        guard let index = index(of: id) else { return }
        let request = snapshot.jobs[index].request
        let context = Context { [weak self] onPaused in await self?.pause(id, onPaused: onPaused) }
        let outcome: State
        do {
            let output = try await worker(request, context)
            outcome = Task.isCancelled ? .cancelled : .completed(output)
        } catch {
            outcome = Task.isCancelled || error is CancellationError ? .cancelled : .failed(error.localizedDescription)
        }
        await finish(id, as: outcome)
        running[id] = nil
        scheduler.finish(id: id)
        await wakePauseWaiter(id)
        await finishIfIdle()
        schedule()
    }

    private func finish(_ id: UUID, as state: State) async {
        guard let index = index(of: id), !snapshot.jobs[index].state.isFinished else { return }
        snapshot.jobs[index].state = state
        await onEvent(.finished(id, state))
    }

    private func pause(_ id: UUID, onPaused: @escaping @Sendable () async -> Void) async {
        guard !Task.isCancelled, let initialIndex = index(of: id) else { return }
        let gate = ResumeGate()
        pauseWaiters[id] = gate
        snapshot.jobs[initialIndex].state = .waitingForResume
        setPaused(true)
        await withTaskCancellationHandler {
            await onPaused()
            await gate.wait()
        } onCancel: {
            Task { await self.wakePauseWaiter(id) }
        }
        if let index = index(of: id), !snapshot.jobs[index].state.isFinished {
            snapshot.jobs[index].state = .running
        }
    }

    private func wakePauseWaiter(_ id: UUID) async {
        if let gate = pauseWaiters.removeValue(forKey: id) { await gate.open() }
        if pauseWaiters.isEmpty {
            setPaused(false)
            schedule()
        }
    }

    private func setPaused(_ value: Bool) {
        guard snapshot.isPaused != value else { return }
        snapshot.isPaused = value
        scheduler.setPaused(value)
    }

    private func finishIfIdle() async {
        guard snapshot.isRunning, running.isEmpty, scheduler.isIdle, !isNotifyingIdle else { return }
        isNotifyingIdle = true
        await onEvent(.idle)
        isNotifyingIdle = false
        guard running.isEmpty, scheduler.isIdle else { return }
        snapshot.isRunning = false
        let waiters = finishWaiters
        finishWaiters.removeAll()
        waiters.forEach { $0.resume() }
    }
}
