// Test double used by Tests/CoffeePreferencesViewTests.swift.
import Foundation
@testable import blend_project

@MainActor
final class PreferenceFixture: CoffeePreferenceProviding {
    var record: CoffeePreferences?
    var failSave = false
    var saves = 0
    func load(user: String) async throws -> CoffeePreferences? { record }
    func save(_ preferences: CoffeePreferences?, user: String) async throws {
        if failSave { throw NSError(domain: "Fixture", code: 1) }
        record = preferences
        saves += 1
    }
}
