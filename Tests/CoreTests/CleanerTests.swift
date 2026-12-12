import Core
import Darwin
import XCTest

final class CleanerTests: XCTestCase {
    private let fm = FileManager.default
    private var base: URL!
    private var root: URL!
    private var device: dev_t!

    override func setUpWithError() throws {
        // Foundation can shorten /private/var back to /var, a symlink.
        guard let temp = realpath(fm.temporaryDirectory.path, nil) else { throw POSIXError(.EIO) }
        defer { free(temp) }
        base = URL(fileURLWithPath: String(cString: temp)).appendingPathComponent(UUID().uuidString)
        root = base.appendingPathComponent("volume")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        var info = stat()
        guard stat(root.path, &info) == 0 else { throw POSIXError(.EIO) }
        device = info.st_dev
    }

    override func tearDownWithError() throws {
        try fm.removeItem(at: base)
    }

    private func write(_ path: String, _ bytes: [UInt8] = [42]) throws {
        let url = root.appendingPathComponent(path)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(bytes).write(to: url)
    }

    private func exists(_ path: String) -> Bool {
        fm.fileExists(atPath: root.appendingPathComponent(path).path)
    }

    func testDefaultsAndAppleDoubleMagic() throws {
        let keep = ["photos/._notes", "photos/._short", "photos/image.jpg",
                    "photos/.Spotlight-V100/index", ".Trashes/501/.DS_Store", ".DS_Store.bak"]
        for path in keep { try write(path) }
        try write("photos/._notes", [0, 5, 22, 0, 1])
        try write("photos/._image.jpg", [0, 5, 22, 7, 0, 2])
        try write("photos/.DS_Store")
        try write(".Spotlight-V100/store/index")
        try write(".fseventsd/log")
        try fm.createDirectory(at: root.appendingPathComponent(".TemporaryItems"), withIntermediateDirectories: false)
        XCTAssertEqual(try Cleaner.clean(root: root, device: device, patterns: Cleaner.defaults), 5)
        XCTAssertFalse(exists(".TemporaryItems"))
        for path in keep { XCTAssertTrue(exists(path), path) }
        for path in ["photos/._image.jpg", "photos/.DS_Store", ".Spotlight-V100", ".fseventsd"] {
            XCTAssertFalse(exists(path), path)
        }
        XCTAssertEqual(try Cleaner.clean(root: root, device: device, patterns: Cleaner.defaults), 0)
    }

    func testProtectedSpotlightDoesNotBlockEjection() throws {
        try XCTSkipIf(geteuid() == 0)
        try write(".Spotlight-V100/index")
        try write("games/.DS_Store")
        let path = root.appendingPathComponent(".Spotlight-V100").path
        XCTAssertEqual(chmod(path, 0), 0)
        defer { chmod(path, 0o700) }
        XCTAssertEqual(try Cleaner.clean(root: root, device: device, patterns: Cleaner.defaults), 1)
        XCTAssertFalse(exists("games/.DS_Store"))
        XCTAssertTrue(exists(".Spotlight-V100"))
    }

    func testSystemOnlyPassDoesNotEnterUserFolders() throws {
        try XCTSkipIf(geteuid() == 0)
        try write("games/.Spotlight-V100/index")
        try write(".Spotlight-V100/store/index")
        try write(".fseventsd/log")
        try write(".DS_Store")
        let path = root.appendingPathComponent("games").path
        XCTAssertEqual(chmod(path, 0), 0)
        defer { chmod(path, 0o700) }
        XCTAssertEqual(try Cleaner.clean(root: root, device: device, patterns: [".Spotlight-V100"]), 1)
        XCTAssertTrue(exists(".fseventsd/log"))
        XCTAssertTrue(exists(".DS_Store"))
        XCTAssertFalse(exists(".Spotlight-V100"))
    }

    func testExactCustomFilesOnly() throws {
        for path in [".cache/data", "sub/.cache", ".cache.old", "other/.Cache", "._personal", ".DS_Store"] {
            try write(path)
        }
        XCTAssertEqual(try Cleaner.clean(root: root, device: device, patterns: [".cache", "._personal"]), 1)
        XCTAssertFalse(exists("sub/.cache"))
        for path in [".cache/data", ".cache.old", "other/.Cache", "._personal", ".DS_Store"] {
            XCTAssertTrue(exists(path), path)
        }
    }

    func testInvalidPatternsAndWrongDeviceFailBeforeDeletion() throws {
        for value in ["", ".", "..", "visible", "../file", ".x/y", ".x\\y", ".x\0", ".*", ".a?", ".a[1]"] {
            XCTAssertFalse(Cleaner.valid(value), value)
        }
        XCTAssertTrue(Cleaner.valid(".mes données"))
        try write(".DS_Store")
        XCTAssertThrowsError(try Cleaner.clean(root: root, device: device, patterns: [".DS_Store", "../x"]))
        XCTAssertThrowsError(try Cleaner.clean(root: root, device: device &+ 1, patterns: Cleaner.defaults))
        XCTAssertTrue(exists(".DS_Store"))
    }

    func testLinksAreNeverFollowedOrRemoved() throws {
        let outside = base.appendingPathComponent("outside")
        try fm.createDirectory(at: outside, withIntermediateDirectories: true)
        let target = outside.appendingPathComponent(".DS_Store")
        try Data([42]).write(to: target)
        let link = root.appendingPathComponent("linked")
        try fm.createSymbolicLink(at: link, withDestinationURL: outside)
        try fm.createSymbolicLink(at: root.appendingPathComponent(".DS_Store"), withDestinationURL: target)
        XCTAssertThrowsError(try Cleaner.clean(root: link, device: device, patterns: Cleaner.defaults))
        XCTAssertEqual(try Cleaner.clean(root: root, device: device, patterns: Cleaner.defaults), 0)
        XCTAssertTrue(exists(".DS_Store"))
        XCTAssertTrue(exists("linked/.DS_Store"))
    }
}
