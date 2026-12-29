import Foundation
import SamanthaCore
import Synchronization

package final class Now: Sendable {
    private let moment: Mutex<Date>
    package init(_ text: String) { moment = Mutex(Self.read(text)) }

    package static func read(_ text: String) -> Date { LocalTime.span(from: text, to: text)!.lowerBound }

    package var date: @Sendable () -> Date { { self.moment.withLock(\.self) } }
    package func move(to text: String) { moment.withLock { $0 = Self.read(text) } }
    package func moveOn(_ seconds: Double) { moment.withLock { $0 += seconds } }
}
