import Foundation

public struct WayBack<App: Equatable & Sendable>: Sendable {
    private var task: UUID?, turn: UUID?, home: App?, led: App?

    public init() {}

    public mutating func begin(_ request: UserRequest, at front: App?) {
        if request.task != task { (home, led) = (front, front) } else if request.turn != turn, front != led { home = front }
        (task, turn) = (request.task, request.turn)
    }

    public mutating func led(to front: App?) { led = front }

    public func home(after request: UserRequest, from front: App?) -> App? { request.task == task && front == led && front != home ? home : nil }
}
