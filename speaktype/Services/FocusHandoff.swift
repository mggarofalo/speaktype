import AppKit

/// Gets the paste target ready to receive ⌘V after a dictation. The side
/// effects are injected so the waiting policy can be unit-tested without
/// switching real apps.
struct FocusHandoff {
    enum Outcome: Equatable {
        /// The target never lost focus — the normal case, since the recorder
        /// is a non-activating panel. Nothing was waited for.
        case alreadyFrontmost
        case becameFrontmost
        /// Still not frontmost after `maxPolls`; the paste goes ahead anyway.
        case timedOut
    }

    static let pollInterval: Duration = .milliseconds(10)
    /// 50 polls × 10 ms = the 0.5 seconds this step used to sleep unconditionally.
    /// Counted in polls rather than read from a clock so tests are deterministic.
    static let maxPolls = 50
    /// An app can be reported frontmost slightly before its key window accepts
    /// key events; this keeps the ⌘V from landing in that gap.
    static let settle: Duration = .milliseconds(50)

    var isFrontmost: () -> Bool
    var activate: () -> Void
    var sleep: (Duration) async -> Void = { try? await Task.sleep(for: $0) }

    @discardableResult
    func run() async -> Outcome {
        guard !isFrontmost() else { return .alreadyFrontmost }

        activate()
        var polls = 0
        while !isFrontmost(), polls < Self.maxPolls {
            await sleep(Self.pollInterval)
            polls += 1
        }
        let outcome: Outcome = isFrontmost() ? .becameFrontmost : .timedOut
        await sleep(Self.settle)
        return outcome
    }
}

extension FocusHandoff {
    /// `target` is the app that was in front when the dictation started. With
    /// no target there is nothing to bring forward, so the paste is immediate.
    init(target: NSRunningApplication?) {
        self.init(
            isFrontmost: {
                guard let target else { return true }
                return NSWorkspace.shared.frontmostApplication?.processIdentifier
                    == target.processIdentifier
            },
            activate: { target?.activate() })
    }
}
