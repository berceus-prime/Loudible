import Bylaws
import Testing

@Test("Code follows project rules", arguments: projectRules)
func projectRule(_ rule: Rule) async throws {
    try await rule.report()
}
