import Synchronization

/// Set on main when newer work supersedes older work; read on the apps' queues (a retile's per-app work checks it
/// between windows and before each size retry).
final class CancelFlag: Sendable {
    private let state = Mutex(false)

    func cancel() { state.withLock { $0 = true } }
    var isCancelled: Bool { state.withLock { $0 } }
}
