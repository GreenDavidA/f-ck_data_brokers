// Raw mail.json facts only: does the file exist, and does it say remember=true? The app never opens the
// Keychain and never trusts a parsed value beyond those two facts — mailsettings.load() in the CLI is the
// authority on whether the settings are usable.

import Foundation

struct MailFacts: Equatable {
    var exists = false
    var remember = false
    var transport: String?

    static func load(fromPath path: String) -> MailFacts {
        guard FileManager.default.isReadableFile(atPath: path),
              let data = FileManager.default.contents(atPath: path),
              let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any] else {
            return MailFacts(exists: FileManager.default.fileExists(atPath: path))
        }
        return MailFacts(exists: true, remember: dict["remember"] as? Bool ?? false,
                         transport: dict["transport"] as? String)
    }
}
