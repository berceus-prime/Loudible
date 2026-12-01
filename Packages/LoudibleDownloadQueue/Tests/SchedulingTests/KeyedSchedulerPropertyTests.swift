import PropertyBased
import Testing
import LoudibleScheduling

private enum Operation: Sendable {
    case enqueue(Int, Int)
    case reserveReady
    case removePending(Int)
    case removeAllPending
    case finish(Int)
    case setPaused(Bool)
}

private func operation(choice: Int, id: Int, key: Int, paused: Bool) -> Operation {
    switch choice {
    case 0: .enqueue(id, key)
    case 1: .reserveReady
    case 2: .removePending(id)
    case 3: .removeAllPending
    case 4: .finish(id)
    default: .setPaused(paused)
    }
}

private struct ReferenceScheduler {
    struct Entry: Equatable {
        let id: Int
        let key: Int
    }

    let capacity: Int
    var pending: [Entry] = []
    var active: [Int: Int] = [:]
    var paused = false

    var isIdle: Bool { pending.isEmpty && active.isEmpty }

    mutating func enqueue(id: Int, key: Int) -> Bool {
        guard active[id] == nil, !pending.contains(where: { $0.id == id }) else { return false }
        pending.append(Entry(id: id, key: key))
        return true
    }

    mutating func reserveReady() -> [Entry] {
        guard !paused else { return [] }
        var available = max(1, capacity) - active.count
        var occupied = Set(active.values)
        var remaining: [Entry] = []
        var admitted: [Entry] = []
        for entry in pending {
            if available > 0, !occupied.contains(entry.key) {
                admitted.append(entry)
                occupied.insert(entry.key)
                active[entry.id] = entry.key
                available -= 1
            } else {
                remaining.append(entry)
            }
        }
        pending = remaining
        return admitted
    }

    mutating func removePending(id: Int) -> Bool {
        guard let index = pending.firstIndex(where: { $0.id == id }) else { return false }
        pending.remove(at: index)
        return true
    }

    mutating func removeAllPending() -> [Entry] {
        let removed = pending
        pending = []
        return removed
    }
}

@Suite struct KeyedSchedulerPropertyTests {
    @Test(.shrinking) func operationSequencesMatchReference() async {
        let operation = zip(Gen.int(in: 0...5), Gen.int(in: 0...5), Gen.int(in: 0...3), Gen.bool)
            .map { choice, id, key, paused in operation(choice: choice, id: id, key: key, paused: paused) }
        await propertyCheck(count: 200, input: Gen.int(in: -1...4), operation.array(of: 1...40)) { capacity, steps in
            var actual = KeyedScheduler<Int, Int>(maximumConcurrent: capacity)
            var actualActive: [Int: Int] = [:]
            var model = ReferenceScheduler(capacity: capacity)
            for step in steps {
                switch step {
                case let .enqueue(id, key):
                    #expect(actual.enqueue(id: id, key: key) == model.enqueue(id: id, key: key))
                case .reserveReady:
                    let admitted = actual.reserveReady().map { ReferenceScheduler.Entry(id: $0.id, key: $0.key) }
                    #expect(admitted == model.reserveReady())
                    for entry in admitted { actualActive[entry.id] = entry.key }
                case let .removePending(id):
                    #expect(actual.removePending(id: id) == model.removePending(id: id))
                case .removeAllPending:
                    let removed = actual.removeAllPending().map { ReferenceScheduler.Entry(id: $0.id, key: $0.key) }
                    #expect(removed == model.removeAllPending())
                case let .finish(id):
                    actual.finish(id: id)
                    actualActive[id] = nil
                    model.active[id] = nil
                case let .setPaused(paused):
                    actual.setPaused(paused)
                    model.paused = paused
                }
                #expect(actualActive.count <= max(1, capacity))
                #expect(Set(actualActive.values).count == actualActive.count)
                #expect(actualActive == model.active)
                #expect(actual.isIdle == model.isIdle)
            }
        }
    }

    @Test func contendedKeyStaysPendingBehindAnotherReadyKey() {
        var scheduler = KeyedScheduler<Int, String>(maximumConcurrent: 2)
        scheduler.enqueue(id: 1, key: "A")
        scheduler.enqueue(id: 2, key: "A")
        scheduler.enqueue(id: 3, key: "B")
        #expect(scheduler.reserveReady().map(\.id) == [1, 3])
        scheduler.finish(id: 1)
        #expect(scheduler.reserveReady().map(\.id) == [2])
    }
}
