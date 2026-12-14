import AppKit

/// Gets the paste target ready to receive ⌘V after a dictation. The side
/// effects are injected so the waiting policy can be unit-tested without
/// switching real apps.
struct FocusHandoff {
    var activate: () -> Void
    var sleep: (Duration) async -> Void = { try? await Task.sleep(for: $0) }

    func run() async {
        activate()
        await sleep(.milliseconds(500))
    }
}

extension FocusHandoff {
    /// `target` is the app that was in front when the dictation started, if any.
    init(target: NSRunningApplication?) {
        self.init(activate: { target?.activate() })
    }
}
