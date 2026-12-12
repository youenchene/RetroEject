import XCTest
@testable import Core

final class MediaPolicyTests: XCTestCase {
    func testPhysicalMediaGate() {
        func blocked(_ bus: String? = "USB", internalDevice: Bool? = false,
                     removable: Bool? = true, ejectable: Bool? = true,
                     bytes: UInt64? = 32_000_000_000, format: String? = "msdos",
                     writable: Bool? = true, count: Int = 1) -> Bool {
            MediaPolicy.rejection(bus: bus, isInternal: internalDevice, removable: removable,
                                  ejectable: ejectable, writable: writable, bytes: bytes,
                                  format: format, mountedVolumes: count) != nil
        }
        XCTAssertFalse(blocked())
        XCTAssertFalse(blocked("Secure Digital", internalDevice: true, format: "exfat"))
        XCTAssertTrue(blocked("PCI-Express", internalDevice: true))
        XCTAssertTrue(blocked(internalDevice: true))
        XCTAssertTrue(blocked(internalDevice: nil))
        XCTAssertTrue(blocked(removable: false))
        XCTAssertTrue(blocked(removable: nil))
        XCTAssertTrue(blocked(ejectable: false))
        XCTAssertTrue(blocked(bytes: 128_000_000_001))
        XCTAssertTrue(blocked(bytes: nil))
        XCTAssertTrue(blocked(format: "apfs"))
        XCTAssertTrue(blocked(writable: false))
        XCTAssertTrue(blocked(count: 2))
    }
}
