import Foundation
import LibreMonitorKit
import XCTest

// Port of windows/tests/LibreMonitor.Core.Tests/ReadingAgeTests.cs

final class ReadingAgeTests: XCTestCase {
    func testDescribeUsesTheLargestWholeUnit() {
        let cases: [(TimeInterval, String)] = [
            (0, "just now"),
            (59, "just now"),
            (60, "1 min ago"),
            (59 * 60 + 59, "59 min ago"),
            (3600, "1 hour ago"),
            (2 * 3600 - 1, "1 hour ago"),
            (2 * 3600, "2 hours ago"),
            (23 * 3600 + 3599, "23 hours ago"),
            (86400, "1 day ago"),
            (4210 * 60, "2 days ago"), // 70 hours, rounded down
            (10 * 86400, "10 days ago"),
        ]
        for (seconds, expected) in cases {
            XCTAssertEqual(ReadingAge.describe(seconds), expected, "\(seconds) s")
        }
    }
}
