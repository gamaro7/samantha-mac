import Foundation
import OpenDirectory

package struct MacPassword: Sendable {
    package enum Check: Equatable, Sendable { case right, wrong, failed(String) }

    package enum Problem: LocalizedError, Equatable {
        case wrong, changed, notSaved, cantSeal, cantOpen, unchecked(String)

        package var errorDescription: String? {
            switch self {
            case .wrong: "That isn’t this Mac’s password."
            case .changed: "This Mac’s password has changed. Save the new one at the Mac, in Settings, Remote."
            case .notSaved: "This Mac’s password isn’t saved for this passkey. Save it at the Mac, in Settings, Remote."
            case .cantSeal: "This Mac’s security chip couldn’t seal the password."
            case .cantOpen: "The saved password couldn’t be opened. Save it again at the Mac, in Settings, Remote."
            case .unchecked(let why): "This Mac couldn’t check the password: \(why)"
            }
        }
    }

    private let ask: @Sendable (String) -> Check

    package init(_ ask: @escaping @Sendable (String) -> Check = Self.askTheMac) { self.ask = ask }

    package func check(_ password: String) async throws(Problem) {
        switch await Task.detached(operation: { [ask] in ask(password) }).value {
        case .right: return
        case .wrong: throw .wrong
        case .failed(let why): throw .unchecked(why)
        }
    }

    package static let askTheMac: @Sendable (String) -> Check = { password in
        do {
            let users = try ODNode(session: ODSession.default(), type: ODNodeType(kODNodeTypeLocalNodes))
            try users.record(withRecordType: kODRecordTypeUsers, name: NSUserName(), attributes: nil).verifyPassword(password)
            return .right
        } catch let error as NSError {
            return error.domain == ODFrameworkErrorDomain && error.code == Int(kODErrorCredentialsInvalid.rawValue) ? .wrong : .failed(error.localizedDescription)
        }
    }
}
