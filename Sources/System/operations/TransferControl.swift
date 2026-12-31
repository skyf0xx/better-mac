import Foundation
import Synchronization

/// Shared between a running operation and the window that shows it.
public final class TransferControl: Sendable {
    public struct State: Equatable, Sendable {
        public var done: Int64 = 0
        public var total: Int64 = 0
        /// The item being worked on.
        public var current = ""
        public var isCancelled = false
        /// True while files are being changed.
        public var isRunning = false
    }

    private let guarded = Mutex(State())

    public init() {}

    public var state: State { guarded.withLock { $0 } }
    public var isCancelled: Bool { state.isCancelled }
    public func cancel() { update { $0.isCancelled = true } }

    func update(_ change: (inout State) -> Void) { guarded.withLock { change(&$0) } }
}
