// CoffeeStoreTests.swift
// TipCheckerTests
//
// "Shout me a coffee": order and names, hiding when Apple supplies none, and
// a plain message for each purchase outcome.

import Foundation
import Testing
@testable import TipChecker

/// A stand-in App Store.
private struct FakeShop: CoffeeShop {
    var found: [Coffee] = []
    var failLoad = false
    var outcome: Result<CoffeeOutcome, URLError> = .success(.thanked)

    func coffees(_ ids: [String]) async throws -> [Coffee] {
        if failLoad { throw URLError(.notConnectedToInternet) }
        return found
    }
    func buy(_ id: String) async throws -> CoffeeOutcome { try outcome.get() }
}

/// Tests for `CoffeeStore`.
@MainActor
struct CoffeeStoreTests {
    private static let apple = [Coffee(id: "com.mahoney.tipchecker.tip.large", name: "Big", price: "A$9.99"),
                                Coffee(id: "com.mahoney.tipchecker.tip.small", name: "Small", price: "A$1.99"),
                                Coffee(id: "com.other.unknown", name: "?", price: "A$1")]

    @Test func coffeesAreOrderedAndNamedAndUnknownOnesDropped() async {
        let store = CoffeeStore(shop: FakeShop(found: Self.apple))
        await store.load()
        #expect(store.coffees.map(\.name) == ["Small coffee", "Coffee and cake"])
        #expect(store.coffees.map(\.price) == ["A$1.99", "A$9.99"]) // Apple's prices are kept
    }

    @Test func noCoffeesWhenTheAppStoreFails() async {
        let store = CoffeeStore(shop: FakeShop(failLoad: true))
        await store.load()
        #expect(store.coffees.isEmpty)
    }

    @Test(arguments: [(CoffeeOutcome.thanked, "Thank you"), (.pending, "waiting for approval"), (.unverified, "couldn't confirm")])
    func eachOutcomeSaysWhatHappened(outcome: CoffeeOutcome, words: String) async throws {
        let store = CoffeeStore(shop: FakeShop(found: Self.apple, outcome: .success(outcome)))
        await store.load()
        await store.buy(try #require(store.coffees.first))
        #expect(store.message?.contains(words) == true)
        #expect(store.details == nil && store.buying == nil)
    }

    @Test func cancellingSaysNothingAndAFailureSaysNotCharged() async throws {
        let coffee = try #require(Self.apple.first)
        let cancelled = CoffeeStore(shop: FakeShop(outcome: .success(.cancelled)))
        await cancelled.buy(coffee)
        #expect(cancelled.message == nil)
        let failed = CoffeeStore(shop: FakeShop(outcome: .failure(URLError(.timedOut))))
        await failed.buy(coffee)
        #expect(failed.message?.contains("haven't been charged") == true && failed.details != nil)
    }

    /// The purchase test file must offer the same products the app asks for.
    @Test func theStoreKitTestFileMatchesTheCatalogue() throws {
        struct File: Decodable {
            struct Product: Decodable { let productID: String }
            let products: [Product]
        }
        let bundle = Bundle(for: StubURLProtocol.self)
        let url = try #require(bundle.url(forResource: "TipChecker", withExtension: "storekit"))
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
        #expect(file.products.map(\.productID) == CoffeeStore.catalogue.map(\.id))
    }
}
