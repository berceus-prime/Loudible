import Foundation
import Testing
import LoudibleDownloadQueue

private actor Gate {
    private var opened = false
    private var waiter: CheckedContinuation<Void, Never>?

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

private func eventually(_ condition: @escaping @Sendable () async -> Bool) async throws {
    for _ in 0..<200 {
        if await condition() { return }
        try await Task.sleep(for: .milliseconds(10))
    }
    Issue.record("Timed out waiting for the queue state")
}

@Suite struct DownloadQueueTests {
    private func request(_ id: UUID = UUID(), book: String, kind: LoudibleDownloadQueue.Kind = .download)
        -> LoudibleDownloadQueue.Request {
        .init(id: id, bookID: book, kind: kind)
    }

    @Test func serializesOneBookAndRunsDifferentBooksConcurrently() async throws {
        let firstStarted = Gate()
        let releaseFirst = Gate()
        let otherStarted = Gate()
        let queue = LoudibleDownloadQueue(maximumConcurrentBooks: 2) { request, _ in
            if request.bookID == "first" {
                await firstStarted.open()
                await releaseFirst.wait()
            } else {
                await otherStarted.open()
            }
            return URL(fileURLWithPath: "/tmp/\(request.bookID)")
        }
        let first = request(book: "first")
        let second = request(book: "first", kind: .export)
        let other = request(book: "other")
        await queue.enqueue([first, second, other])
        await firstStarted.wait()
        await otherStarted.wait()
        let waiting = await queue.currentSnapshot
        #expect(waiting.jobs[0].state == .running)
        #expect(waiting.jobs[1].state == .queued)
        #expect(waiting.jobs[2].state == .running ||
            waiting.jobs[2].state == .completed(URL(fileURLWithPath: "/tmp/other")))
        await releaseFirst.open()
        await queue.waitUntilFinished()
        let final = await queue.currentSnapshot
        #expect(final.jobs.allSatisfy { if case .completed = $0.state { true } else { false } })
    }

    @Test func cancelledWorkKeepsItsSlotUntilCleanupFinishes() async throws {
        let started = Gate()
        let cleanup = Gate()
        let queue = LoudibleDownloadQueue(maximumConcurrentBooks: 1) { request, _ in
            if request.bookID == "first" {
                await started.open()
                await cleanup.wait()
                try Task.checkCancellation()
            }
            return URL(fileURLWithPath: "/tmp/\(request.bookID)")
        }
        let first = request(book: "first")
        let second = request(book: "second")
        await queue.enqueue([first])
        await started.wait()
        await queue.cancel(first.id)
        await queue.enqueue([second])
        #expect(await queue.currentSnapshot.jobs.last?.state == .queued)
        await cleanup.open()
        await queue.waitUntilFinished()
        #expect(await queue.currentSnapshot.jobs.map(\.state) == [
            .cancelled, .completed(URL(fileURLWithPath: "/tmp/second"))
        ])
    }

    @Test func pauseStopsAdmissionUntilResume() async throws {
        let queue = LoudibleDownloadQueue(maximumConcurrentBooks: 1) { request, context in
            if request.bookID == "first" { await context.pauseUntilResumed() }
            try Task.checkCancellation()
            return URL(fileURLWithPath: "/tmp/\(request.bookID)")
        }
        await queue.enqueue([request(book: "first"), request(book: "second")])
        try await eventually { await queue.currentSnapshot.isPaused }
        #expect(await queue.currentSnapshot.jobs.map(\.state) == [.waitingForResume, .queued])
        await queue.resume()
        await queue.waitUntilFinished()
        #expect(await queue.currentSnapshot.jobs.allSatisfy(\.state.isFinished))
    }

    @Test func cancellationWakesTheLastPausedWorkerAndAdmitsPendingWork() async throws {
        let queue = LoudibleDownloadQueue(maximumConcurrentBooks: 1) { request, context in
            if request.bookID == "first" { await context.pauseUntilResumed() }
            try Task.checkCancellation()
            return URL(fileURLWithPath: "/tmp/\(request.bookID)")
        }
        let first = request(book: "first")
        await queue.enqueue([first, request(book: "second")])
        try await eventually { await queue.currentSnapshot.isPaused }
        await queue.cancel(first.id)
        await queue.waitUntilFinished()
        let final = await queue.currentSnapshot
        #expect(final.jobs[0].state == .cancelled)
        #expect(final.jobs[1].state == .completed(URL(fileURLWithPath: "/tmp/second")))
        #expect(!final.isPaused)
    }

    @Test func aWorkerCanPauseAgainAfterResume() async throws {
        let beginSecondPause = Gate()
        let queue = LoudibleDownloadQueue(maximumConcurrentBooks: 1) { _, context in
            await context.pauseUntilResumed()
            await beginSecondPause.wait()
            await context.pauseUntilResumed()
            return URL(fileURLWithPath: "/tmp/done")
        }
        await queue.enqueue([request(book: "first")])
        try await eventually { await queue.currentSnapshot.isPaused }
        await queue.resume()
        try await eventually { await !queue.currentSnapshot.isPaused }
        await beginSecondPause.open()
        try await eventually { await queue.currentSnapshot.isPaused }
        #expect(await queue.currentSnapshot.jobs[0].state == .waitingForResume)
        await queue.resume()
        await queue.waitUntilFinished()
        #expect(await queue.currentSnapshot.jobs[0].state == .completed(URL(fileURLWithPath: "/tmp/done")))
    }

    @Test func waitForIdleIncludesTheCompletionCallback() async {
        let enteredIdleCallback = Gate()
        let releaseIdleCallback = Gate()
        let queue = LoudibleDownloadQueue(
            worker: { _, _ in URL(fileURLWithPath: "/tmp/done") },
            onEvent: { event in
                if case .idle = event {
                    await enteredIdleCallback.open()
                    await releaseIdleCallback.wait()
                }
            }
        )
        await queue.enqueue([request(book: "first")])
        await enteredIdleCallback.wait()
        #expect(await queue.currentSnapshot.isRunning)
        await releaseIdleCallback.open()
        await queue.waitUntilFinished()
        #expect(await !queue.currentSnapshot.isRunning)
    }
}
