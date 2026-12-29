import Foundation
import SamanthaCore

public struct PhoneSetting: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case toggle, choice, text, field, secret, paragraph, search, info, moment, note }

    public struct Button: Codable, Equatable, Sendable {
        public let label: String
        public var page: String?, link: URL?, file: String?
        public var fields: [String]?, next: String?
        public var isMain: Bool?, picksFile: Bool?

        public init(_ label: String, page: String? = nil, link: URL? = nil, file: String? = nil, fields: [String]? = nil, next: String? = nil, isMain: Bool? = nil, picksFile: Bool? = nil) {
            (self.label, self.page, self.link, self.file, self.fields, self.next, self.isMain, self.picksFile) = (label, page, link, file, fields, next, isMain, picksFile)
        }

        var isPressedAtTheMac: Bool { page == nil && link == nil && file == nil }
    }

    public static let longest = 4_000, fileField = "File"

    public let pane: String, kind: Kind, value: String
    public var label: String, note: String?
    public var options: [String]?, tags: [String]?
    public var key: String?
    public var isDisabled: Bool
    public var until: String?
    public var buttons: [Button]?
    public var page: String?, section: String?, hint: String?, colour: String?, symbol: String?
    public var isLive: Bool?, isProblem: Bool?, isUnder: Bool?

    public init(_ pane: SettingsPane, _ label: String, note: String? = nil, _ kind: Kind, value: String = "", options: [String]? = nil, key: String? = nil, until: String? = nil, buttons: [Button]? = nil) {
        (self.pane, self.label, self.note, self.kind, self.value, self.options, self.key) = (pane.rawValue, label, note, kind, value, options, key)
        (self.isDisabled, self.until, self.buttons) = (until != nil, until, buttons)
    }

    public var id: String { [pane, page, key ?? label].compactMap { $0 }.joined(separator: "/") }

    public func takes(_ wanted: String) -> Bool { !isDisabled && wanted != value && allows(wanted) }

    public func takes(_ pressed: String, with fields: [String: String], on page: [PhoneSetting]) -> Bool {
        guard let button = buttons?.first(where: { $0.label == pressed }), button.isPressedAtTheMac else { return [.toggle, .choice].contains(kind) && takes(pressed) }
        let shown = page.filter { $0.pane == pane && $0.page == self.page }, needed = (button.fields ?? []) + (button.picksFile == true ? [Self.fileField] : [])
        return Set(needed) == Set(fields.keys) && fields.allSatisfy { label, wanted in
            label == Self.fileField ? wanted.utf8.count <= Profile.maxFileBytes : shown.contains { $0.label == label && $0.allows(wanted) }
        }
    }

    private func allows(_ wanted: String) -> Bool {
        switch kind {
        case .toggle: ["On", "Off"].contains(wanted)
        case .choice: options?.contains(wanted) == true
        case .text, .field, .secret, .paragraph: wanted.count <= Self.longest
        case .search, .info, .moment, .note: false
        }
    }
}
