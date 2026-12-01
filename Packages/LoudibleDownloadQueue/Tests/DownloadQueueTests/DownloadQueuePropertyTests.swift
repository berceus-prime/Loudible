import Foundation
import PropertyBased
import Testing
import LoudibleDownloadQueue

private actor RequestRecorder {
    enum RecordedEvent: Equatable {
        case finished(UUID, LoudibleDownloadQueue.State)
        case idle
    }

    private var gates: [UUID: CheckedContinuation<Void, Never>] = [:]
    private var opened: Set<UUID> = []
    private var releaseFuture = false
    private(set) var starts: [LoudibleDownloadQueue.Request] = []
    private(set) var exits: [UUID] = []
    private(set) var active: [UUID: String] = [:]
    private(set) var events: [RecordedEvent] = []

    func work(_ request: LoudibleDownloadQueue.Request) async -> URL {
        starts.append(request)
        active[request.id] = request.bookID
        if !releaseFuture, !opened.contains(request.id) {
            await withCheckedContinuation { gates[request.id] = $0 }
        }
        active[request.id] = nil
        exits.append(request.id)
        return Self.url(for: request)
    }

    func release(_ id: UUID) {
        opened.insert(id)
        gates.removeValue(forKey: id)?.resume()
    }

    func releaseAll() {
        releaseFuture = true
        for id in Array(gates.keys) { release(id) }
    }

    func record(_ event: LoudibleDownloadQueue.Event) {
        switch event {
        case let .finished(id, state): events.append(.finished(id, state))
        case .idle: events.append(.idle)
        }
    }

    static func url(for request: LoudibleDownloadQueue.Request) -> URL {
        URL(fileURLWithPath: "/tmp/queue-\(request.id.uuidString)")
    }
}

private func waitFor(_ condition: @escaping @Sendable () async -> Bool) async throws {
    for _ in 0..<200 {
        if await condition() { return }
        try await Task.sleep(for: .milliseconds(10))
    }
    Issue.record("Timed out waiting for a queue transition")
    throw WaitTimeout()
}

private struct WaitTimeout: Error {}

private func checkActive(_ recorder: RequestRecorder, capacity: Int) async {
    let active = await recorder.active
    #expect(active.count <= capacity)
    #expect(Set(active.values).count == active.count)
}

@Suite struct DownloadQueuePropertyTests {
    @Test func boundedDistinctWorkersCompleteInOrder() async throws {
        let capacities = Gen.int(in: 1...3)
        let batches = Gen.int(in: 0...3).array(of: 1...8)
        await propertyCheck(count: 40, input: capacities, batches) { capacity, books in
            let recorder = RequestRecorder()
            let queue = LoudibleDownloadQueue(
                maximumConcurrentBooks: capacity,
                worker: { request, _ in await recorder.work(request) },
                onEvent: { event in await recorder.record(event) }
            )
            let requests = books.enumerated().map { index, book in
                LoudibleDownloadQueue.Request(
                    id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", index))!,
                    bookID: String(book), kind: .download
                )
            }
            // Keep every gate open on an early failure so no worker can remain suspended.
            defer { Task { await recorder.releaseAll() } }
            await queue.enqueue(requests)
            var released: Set<UUID> = []
            while released.count < requests.count {
                let releasedSoFar = released
                try await waitFor {
                    let starts = await recorder.starts
                    let active = await recorder.active
                    return starts.contains(where: { !releasedSoFar.contains($0.id) }) && !active.isEmpty
                }
                await checkActive(recorder, capacity: capacity)
                let started = await recorder.starts
                let next = started.first { !released.contains($0.id) }!
                released.insert(next.id)
                await recorder.release(next.id)
                try await waitFor { await recorder.exits.contains(next.id) }
                await checkActive(recorder, capacity: capacity)
            }
            await queue.waitUntilFinished()
            let snapshot = await queue.currentSnapshot
            #expect(snapshot.jobs.map(\.request) == requests)
            #expect(snapshot.jobs.map(\.state) == requests.map { .completed(RequestRecorder.url(for: $0)) })
            let events = await recorder.events
            #expect(events.count == requests.count + 1)
            #expect(events.last == .idle)
            for request in requests {
                #expect(events.filter { $0 == .finished(request.id, .completed(RequestRecorder.url(for: request))) }
                    .count == 1)
            }
        }
    }

    @Test func cancelledWorkerHoldsSlotThroughCleanup() async throws {
        let recorder = RequestRecorder()
        let queue = LoudibleDownloadQueue(maximumConcurrentBooks: 1) { request, _ in
            let url = await recorder.work(request)
            try Task.checkCancellation()
            return url
        }
        let first = LoudibleDownloadQueue.Request(id: UUID(), bookID: "first", kind: .download)
        let second = LoudibleDownloadQueue.Request(id: UUID(), bookID: "second", kind: .download)
        defer { Task { await recorder.releaseAll() } }
        await queue.enqueue([first])
        try await waitFor { await recorder.starts.count == 1 }
        await queue.cancel(first.id)
        await queue.enqueue([second])
        #expect(await recorder.starts.count == 1)
        #expect(await queue.currentSnapshot.jobs[1].state == .queued)
        await recorder.release(first.id)
        try await waitFor { await recorder.starts.count == 2 }
        #expect(await recorder.exits.contains(first.id))
        await recorder.release(second.id)
        await queue.waitUntilFinished()
        #expect(await queue.currentSnapshot.jobs.map(\.state) == [
            .cancelled, .completed(RequestRecorder.url(for: second))
        ])
    }

    @Test func waitIncludesFinishedAndIdleCallbacks() async throws {
        let finishedEntered = RequestRecorderGate()
        let idleEntered = RequestRecorderGate()
        let finishedRelease = RequestRecorderGate()
        let idleRelease = RequestRecorderGate()
        let waiterReturned = RequestRecorderGate()
        let queue = LoudibleDownloadQueue(
            worker: { _, _ in URL(fileURLWithPath: "/tmp/done") },
            onEvent: { event in
                switch event {
                case .finished:
                    await finishedEntered.open()
                    await finishedRelease.wait()
                case .idle:
                    await idleEntered.open()
                    await idleRelease.wait()
                }
            }
        )
        let request = LoudibleDownloadQueue.Request(id: UUID(), bookID: "book", kind: .download)
        defer {
            Task {
                await finishedRelease.open()
                await idleRelease.open()
            }
        }
        await queue.enqueue([request])
        let waiter = Task {
            await queue.waitUntilFinished()
            await waiterReturned.open()
        }
        try await waitFor { await finishedEntered.isOpen }
        #expect(await queue.currentSnapshot.isRunning)
        #expect(await !waiterReturned.isOpen)
        await finishedRelease.open()
        try await waitFor { await idleEntered.isOpen }
        #expect(await queue.currentSnapshot.isRunning)
        #expect(await !waiterReturned.isOpen)
        await idleRelease.open()
        await waiter.value
        #expect(await !queue.currentSnapshot.isRunning)
    }

    @Test func clearOnlyResetsCompletedRun() async throws {
        let recorder = RequestRecorder()
        let queue = LoudibleDownloadQueue(worker: { request, _ in await recorder.work(request) })
        let request = LoudibleDownloadQueue.Request(id: UUID(), bookID: "book", kind: .download)
        defer { Task { await recorder.releaseAll() } }
        await queue.enqueue([request])
        try await waitFor { await recorder.starts.count == 1 }
        let running = await queue.currentSnapshot
        await queue.clear()
        #expect(await queue.currentSnapshot == running)
        await recorder.release(request.id)
        await queue.waitUntilFinished()
        await queue.clear()
        #expect(await queue.currentSnapshot == LoudibleDownloadQueue.Snapshot())
    }
}

private actor RequestRecorderGate {
    private var opened = false
    private var waiter: CheckedContinuation<Void, Never>?

    var isOpen: Bool { opened }

    func wait() async {
        guard !opened else { return }
        await withCheckedContinuation { waiter = $0 }
    }

    func open() {
        opened = true
        waiter?.resume()
        waiter = nil
    }
}
