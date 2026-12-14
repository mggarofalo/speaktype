import Cocoa
import OSLog
import SwiftUI

class MiniRecorderWindowController: NSObject {
    private var panel: NSPanel?
    private var hostingController: NSHostingController<AnyView>?
    private var lastActiveApp: NSRunningApplication?

    // Start recording - show panel and begin recording
    func startRecording() {
        guard !TranscriptionLifecycle.shared.isTerminating else { return }
        // Capture previous app to restore focus later
        lastActiveApp = NSWorkspace.shared.frontmostApplication

        if panel == nil {
            setupPanel()
        }

        guard let panel = panel else { return }

        if !panel.isVisible {
            print("Showing Mini Recorder Panel")

            // Force layout to ensure frame is correct
            panel.layoutIfNeeded()

            // Position above dock with fixed width (panel width should be 220)
            if let screen = NSScreen.main {
                let visibleFrame = screen.visibleFrame
                let windowWidth: CGFloat = 260  // Fixed width from setupPanel
                let x = visibleFrame.midX - (windowWidth / 2)
                let y = visibleFrame.minY + 50  // 50px padding above dock
                panel.setFrameOrigin(NSPoint(x: x, y: y))
            } else {
                panel.center()
            }

            // Showing any window while the app is hidden (⌘H) makes AppKit unhide
            // the entire app, which would also restore the main window behind the
            // user's current app. Unhide explicitly and order out every other
            // window first so only the recorder panel appears.
            if NSApp.isHidden {
                NSApp.unhideWithoutActivation()
                for window in NSApp.windows where window !== panel {
                    window.orderOut(nil)
                }
            }

            // Show without activating to avoid pulling main app focus unnecessarily
            panel.orderFrontRegardless()
        }

        // Pause any playing media before the mic opens (opt-in, #63)
        MediaPlaybackService.shared.pauseForRecording()

        // Trigger instant recording
        NotificationCenter.default.post(name: .recordingStartRequested, object: nil)
    }

    // Stop recording - trigger transcription and paste
    func stopRecording() {
        // 1. Hide recorder immediately - REMOVED so it shows "Transcribing..."
        // panel?.orderOut(nil)

        // Recording is over — resume media while transcription continues.
        MediaPlaybackService.shared.resumeAfterRecording()

        // Keep focus unchanged while the hotkey is still being released.
        // Re-activation happens later during commit, right before auto-paste.
        NotificationCenter.default.post(name: .recordingStopRequested, object: nil)
    }

    func cancelRecording() {
        MediaPlaybackService.shared.resumeAfterRecording()
        NotificationCenter.default.post(name: .recordingCancelRequested, object: nil)
    }

    private func setupPanel() {
        // Initialize View with callbacks
        let recorderView = MiniRecorderView(
            onCommit: { [weak self] text in
                self?.handleCommit(text: text)
            },
            onCancel: { [weak self] in
                self?.panel?.orderOut(nil)
            }
        )

        // Initialize hosting controller with transparent background view
        // Wrap in AnyView because .background() changes the type from MiniRecorderView to some View
        hostingController = NSHostingController(
            rootView: AnyView(recorderView.background(Color.clear)))

        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 260, height: 50),
            styleMask: [.nonactivatingPanel, .fullSizeContentView, .borderless],
            backing: .buffered,
            defer: false
        )

        p.isOpaque = false
        p.backgroundColor = .clear

        p.contentViewController = hostingController

        // Ensure hosting view has transparent background to prevent visual artifacts
        if let hostView = hostingController?.view {
            hostView.wantsLayer = true
            hostView.layer?.backgroundColor = NSColor.clear.cgColor
        }
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        p.isMovableByWindowBackground = true
        p.hasShadow = false  // Disable system shadow to avoid transparency artifacts (View has its own shadow)

        // Window Behavior
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false  // Keep floating even if focus lost
        p.standardWindowButton(.closeButton)?.isHidden = true
        p.standardWindowButton(.miniaturizeButton)?.isHidden = true
        p.standardWindowButton(.zoomButton)?.isHidden = true

        self.panel = p
    }

    private func handleCommit(text: String) {
        Task {
            // 1. Check accessibility first — it decides the delivery mechanism.
            let accessibilityTrusted = ClipboardService.shared.isAccessibilityTrusted

            // 2. Copy to clipboard. When auto-paste will run, the clipboard is
            // only a transport — snapshot the user's contents for restore (#62).
            // Without accessibility the clipboard IS the delivery, so keep it.
            if accessibilityTrusted {
                ClipboardService.shared.copyTranscriptPreservingClipboard(text)
            } else {
                ClipboardService.shared.copy(text: text)
            }

            // 3. Close panel
            await MainActor.run {
                self.panel?.orderOut(nil)
            }

            if !accessibilityTrusted {
                // Don't show annoying popup - user can paste manually with Cmd+V
                print(
                    "⚠️ Accessibility not granted - text copied to clipboard, user can paste with Cmd+V"
                )
                return
            }

            // 4. Make sure the target app is frontmost. It normally never
            // lost focus, in which case this returns at once.
            let focusStart = ContinuousClock.now
            let focus = await FocusHandoff(target: self.lastActiveApp).run()
            AppLogger.transcription.info(
                "⏱️ Paste target focus: \(String(describing: focus), privacy: .public) after \(String(describing: ContinuousClock.now - focusStart), privacy: .public)"
            )

            // 5. Paste using CGEvent (Accessibility permission only)
            await MainActor.run {
                ClipboardService.shared.paste()
            }

            // 6. Give the target app time to consume the ⌘V, then put the
            // user's original clipboard back. Restoring too early would make
            // the paste deliver the OLD clipboard instead of the transcript.
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            await MainActor.run {
                ClipboardService.shared.restorePreservedClipboard()
            }
        }
    }

    private func showAccessibilityAlert() {
        let alert = NSAlert()
        alert.messageText = "Accessibility Permission Required"
        alert.informativeText =
            "SpeakType needs Accessibility permission to automatically paste transcriptions into the active app.\n\nYour transcription has been copied to the clipboard.\n\nTo enable auto-paste, grant permission in:\nSystem Settings → Privacy & Security → Accessibility"
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "OK")

        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            if let url = URL(
                string:
                    "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
            {
                NSWorkspace.shared.open(url)
            }
        }
    }
}
