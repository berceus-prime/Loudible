import Bylaws
import Testing

let scheduler = Codebase(root: .automatic(),
                         including: ["Packages/LoudibleDownloadQueue/Sources/LoudibleScheduling/KeyedScheduler.swift"])

let projectRules: [Rule] = [
    Rule("keyed-scheduler-purity", "KeyedScheduler only imports Swift or Foundation") {
        try await scheduler.imports.violations(
            matching: !.named("Swift", "Foundation"),
            sourceLocation: SourceLocation(fileID: #fileID, filePath: #filePath, line: #line, column: 1)
        )
    }
]
