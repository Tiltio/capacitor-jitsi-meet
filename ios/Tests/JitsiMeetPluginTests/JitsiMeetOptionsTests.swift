import XCTest
@testable import JitsiMeetPlugin

class JitsiMeetOptionsTests: XCTestCase {
    func testRequiresServerAndRoom() {
        XCTAssertEqual(failure(JitsiMeetOptions.parse(["room": "demo"])), .missingServerOrRoom)
        XCTAssertEqual(failure(JitsiMeetOptions.parse(["serverURL": "https://meet.example.com"])), .missingServerOrRoom)
        XCTAssertEqual(
            failure(JitsiMeetOptions.parse(["serverURL": "not a url", "room": "demo"])), .invalidServerURL)
    }

    func testDefaults() throws {
        let options = try JitsiMeetOptions.parse(["serverURL": "https://meet.example.com", "room": "demo"]).get()
        XCTAssertEqual(options.serverURL.absoluteString, "https://meet.example.com")
        XCTAssertEqual(options.room, "demo")
        XCTAssertFalse(options.audioMuted)
        XCTAssertFalse(options.videoMuted)
        XCTAssertTrue(options.pictureInPicture)
        XCTAssertTrue(options.featureFlags.isEmpty)
        XCTAssertTrue(options.configOverrides.isEmpty)
    }

    func testBooleansAreNotNumbers() {
        XCTAssertEqual(JitsiMeetOptions.boolean(NSNumber(value: true)), true)
        XCTAssertNil(JitsiMeetOptions.boolean(NSNumber(value: 1)))
        XCTAssertEqual(JitsiMeetOptions.value(NSNumber(value: false)), .bool(false))
        XCTAssertEqual(JitsiMeetOptions.value(NSNumber(value: 360)), .other(NSNumber(value: 360)))
        XCTAssertNil(JitsiMeetOptions.value(NSNull()))
    }

    func testFlagsAndOverrides() throws {
        let options = try JitsiMeetOptions.parse([
            "serverURL": "https://meet.example.com",
            "room": "demo",
            "audioMuted": NSNumber(value: true),
            "userInfo": ["displayName": "Ada", "avatarURL": "https://example.com/a.png"],
            "featureFlags": ["welcomepage.enabled": NSNumber(value: false), "resolution": NSNumber(value: 360)],
            "configOverrides": ["toolbarButtons": ["microphone", "hangup"]]
        ]).get()
        XCTAssertTrue(options.audioMuted)
        XCTAssertEqual(options.displayName, "Ada")
        XCTAssertEqual(options.avatarURL?.absoluteString, "https://example.com/a.png")
        XCTAssertEqual(options.featureFlags.map(\.name), ["resolution", "welcomepage.enabled"])
        XCTAssertEqual(options.featureFlags.last?.value, .bool(false))
        XCTAssertEqual(options.configOverrides.first?.name, "toolbarButtons")
    }

    private func failure(
        _ result: Result<JitsiMeetOptions, JitsiMeetOptions.ParseError>
    ) -> JitsiMeetOptions.ParseError? {
        if case .failure(let error) = result { return error }
        return nil
    }
}
