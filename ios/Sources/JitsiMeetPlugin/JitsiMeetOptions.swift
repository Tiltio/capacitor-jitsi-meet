import Foundation

/**
 * Options of `join`, read from the JavaScript call. Plain Swift (no Jitsi SDK type), so it can be unit tested.
 */
struct JitsiMeetOptions {
    /** Feature flag or config override value: the SDK has a dedicated setter for booleans. */
    enum Value: Equatable {
        case bool(Bool)
        case other(NSObject)
    }

    enum ParseError: Error, Equatable {
        case missingServerOrRoom
        case invalidServerURL
    }

    let serverURL: URL
    let room: String
    var token: String?
    var subject: String?
    var lang: String?
    var audioMuted = false
    var videoMuted = false
    var displayName: String?
    var email: String?
    var avatarURL: URL?
    var pictureInPicture = true
    /** Sorted by name, so they're applied in a stable order. */
    var featureFlags: [(name: String, value: Value)] = []
    /** Sorted by name, so they're applied in a stable order. */
    var configOverrides: [(name: String, value: Value)] = []

    init(serverURL: URL, room: String) {
        self.serverURL = serverURL
        self.room = room
    }

    static func parse(_ raw: [AnyHashable: Any]) -> Result<JitsiMeetOptions, ParseError> {
        guard let server = raw["serverURL"] as? String, let room = raw["room"] as? String, !room.isEmpty else {
            return .failure(.missingServerOrRoom)
        }
        guard let serverURL = URL(string: server), serverURL.scheme != nil, serverURL.host != nil else {
            return .failure(.invalidServerURL)
        }
        var options = JitsiMeetOptions(serverURL: serverURL, room: room)
        options.token = raw["token"] as? String
        options.subject = raw["subject"] as? String
        options.lang = raw["lang"] as? String
        options.audioMuted = boolean(raw["audioMuted"]) ?? false
        options.videoMuted = boolean(raw["videoMuted"]) ?? false
        options.pictureInPicture = boolean(raw["pictureInPicture"]) ?? true
        if let userInfo = raw["userInfo"] as? [AnyHashable: Any] {
            options.displayName = userInfo["displayName"] as? String
            options.email = userInfo["email"] as? String
            options.avatarURL = (userInfo["avatarURL"] as? String).flatMap(URL.init(string:))
        }
        options.featureFlags = values(raw["featureFlags"])
        options.configOverrides = values(raw["configOverrides"])
        return .success(options)
    }

    /** A JavaScript boolean: an `NSNumber` backed by `CFBoolean` (a number like `1` isn't one). */
    static func boolean(_ raw: Any?) -> Bool? {
        guard let number = raw as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
    }

    static func value(_ raw: Any) -> Value? {
        if let bool = boolean(raw) { return .bool(bool) }
        guard let object = raw as? NSObject, !(object is NSNull) else { return nil }
        return .other(object)
    }

    private static func values(_ raw: Any?) -> [(name: String, value: Value)] {
        guard let dictionary = raw as? [AnyHashable: Any] else { return [] }
        return dictionary
            .compactMap { key, raw -> (name: String, value: Value)? in
                guard let name = key as? String, let value = value(raw) else { return nil }
                return (name, value)
            }
            .sorted { $0.name < $1.name }
    }
}
