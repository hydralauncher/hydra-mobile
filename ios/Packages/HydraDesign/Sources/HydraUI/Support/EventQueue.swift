import Foundation

/// One-off events for a screen (its toasts, a pop): Android's `Channel(BUFFERED).receiveAsFlow()`.
///
/// Each `stream()` is a new subscription, so a screen can listen in `.task`, stop when it
/// disappears (a pushed screen covers it, another tab is picked) and listen again when it comes
/// back. A single shared `AsyncStream` can't do that: cancelling the task that iterates it ends
/// the stream for good, and every later event is lost. Events sent while nobody listens wait for
/// the next listener; a new listener replaces the previous one.
///
/// ```swift
/// // View model
/// let events = EventQueue<Event>()
/// events.send(.saved)
/// // View
/// .task { for await event in model.events.stream() { … } }
/// ```
@MainActor
public final class EventQueue<Event: Sendable> {
    private var pending: [Event] = []
    private var listener: (id: UUID, continuation: AsyncStream<Event>.Continuation)?

    public init() {}

    /// Delivers to the listener, or holds the event for the next one.
    public func send(_ event: Event) {
        if let listener, case .enqueued = listener.continuation.yield(event) { return }
        listener = nil
        pending.append(event)
    }

    /// A new subscription: first the held events, then live ones. Ends the previous subscription.
    public func stream() -> AsyncStream<Event> {
        let (stream, continuation) = AsyncStream.makeStream(of: Event.self)
        let id = UUID()
        listener?.continuation.finish()
        listener = (id, continuation)
        for event in pending { continuation.yield(event) }
        pending.removeAll()
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.stopListening(id) }
        }
        return stream
    }

    private func stopListening(_ id: UUID) {
        if listener?.id == id { listener = nil }
    }
}
