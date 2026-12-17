import Foundation

/// The one thread for Apple's Vision requests. They block their thread until others have worked for them, so run in a
/// Swift task, a few at once can take every thread there is and wait forever. One file at a time here.
public enum VisionQueue {
    private static let queue = DispatchQueue(label: "ch.keystone.vision", qos: .userInitiated)

    public static func run<Value: Sendable>(_ work: @escaping @Sendable () -> Value) async -> Value {
        await withCheckedContinuation { done in queue.async { done.resume(returning: work()) } }
    }
}
