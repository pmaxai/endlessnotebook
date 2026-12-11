import XCTest
@testable import EndlessNotebook

final class SmokeTests: XCTestCase {
    func testAppBundleCarriesMarketingVersion() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        XCTAssertEqual(version, "0.1.0")
    }

    func testAppBundleIdentifier() {
        XCTAssertEqual(Bundle.main.bundleIdentifier, "com.antalyse.endlessnotebook")
    }
}
