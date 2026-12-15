import Combine
import KeyboardShortcuts
import OSLog
import ServiceManagement
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
    private var miniRecorderController: MiniRecorderWindowController?
    private var updateWindow: NSWindow?
    private var globalFlagsMonitor: Any?
    private var localFlagsMonitor: Any?
    private var hotkeyEventTap: CFMachPort?
    private var hotkeyEventTapSource: CFRunLoopSource?
    var isHotkeyPressed = false
    /// System uptime when the hotkey last went down; key presses are timed against it.
    private var hotkeyDownUptime: TimeInterval = 0
    private var cancellables = Set<AnyCancellable>()
    private var lastHandledHotkeyTimestamp: TimeInterval = 0
    private var lastHandledHotkeyPressedState = false
    private var globalKeyDownMonitor: Any?
    private var localKeyDownMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        VocabularyDefaults.register()
        TranscriptionEngineSelection.registerDefault()
        WhisperCppTuning.registerDefaults()
        Self.applyDockIconPolicy()
        Self.syncLaunchAtLoginPreference()

        miniRecorderController = MiniRecorderWindowController()

        // The recorder panel is built on the first hotkey press, so without
        // this the model would only start loading then and a short first
        // dictation would wait for it: about half a second normally, about 8 s
        // on the first launch after an install while Metal compiles
        // whisper.cpp's shader library.
        //
        // Not when this process is hosting the unit tests: they would load the
        // owner's real model on every run, and the test host exits without
        // `applicationShouldTerminate`, which is what frees the whisper.cpp
        // context before ggml's Metal teardown asserts on it.
        if !Self.isHostingUnitTests {
            ModelPreload.start { message in
                AppLogger.transcription.info("Launch preload: \(message, privacy: .public)")
            }
        }

        // Setup dynamic hotkey monitoring based on user selection
        setupHotkeyMonitoring()

        checkForUpdatesOnLaunch()

        UpdateService.shared.showUpdateWindowPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.showUpdateWindow()
            }
            .store(in: &cancellables)
    }

    private static var isHostingUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    // MARK: - Termination

    private var didReplyToTerminate = false

    /// Free the whisper.cpp context before AppKit calls `exit()`.
    ///
    /// ⌘Q used to abort with "SpeakType quit unexpectedly": `exit()` runs ggml's
    /// static destructors, which tear down its global Metal device and assert
    /// `[rsets->data count] == 0` — "most likely you haven't deallocated all
    /// Metal resources before exiting" (ggml-metal-device.m:622). The engine is a
    /// process-lifetime singleton, so `whisper_free` had never run and the
    /// residency set was still populated. Releasing it here empties the set.
    ///
    /// `.terminateLater` (rather than blocking on a semaphore) because the app
    /// runs under default MainActor isolation — parking the main thread while
    /// awaiting main-actor work would deadlock.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let lifecycle = TranscriptionLifecycle.shared
        guard !lifecycle.isTerminating else { return .terminateLater }
        // Notification delivery is synchronous on MainActor. Recording views
        // register their stop/decode/save operation before admission closes.
        MediaPlaybackService.shared.resumeAfterRecording()
        NotificationCenter.default.post(name: .finishRecordingForTermination, object: nil)
        guard lifecycle.beginTermination() else { return .terminateLater }
        Task { @MainActor in
            do {
                try await lifecycle.finishTermination(
                    flush: { try await HistoryService.shared.flushForTermination() },
                    shutdown: { await WhisperService.shared.shutdown() }
                )
                self.replyToTerminateOnce()
            } catch {
                sender.reply(toApplicationShouldTerminate: false)
                let alert = NSAlert()
                alert.messageText = "SpeakType could not finish saving history"
                alert.informativeText = error.localizedDescription
                alert.addButton(withTitle: "Keep SpeakType Open")
                alert.runModal()
            }
        }
        // A fixed timeout must not exit while a decode or its save is pending.
        return .terminateLater
    }

    private func replyToTerminateOnce() {
        guard !didReplyToTerminate else { return }
        didReplyToTerminate = true
        NSApp.reply(toApplicationShouldTerminate: true)
    }

    // MARK: - Dock Icon

    /// Apply the user's Dock icon preference. `.accessory` hides the Dock icon
    /// (menu-bar-only operation); `.regular` restores it. Called at launch and
    /// whenever Settings toggles the preference. When hiding, the menu bar
    /// icon is forced on so the app always stays reachable.
    static func applyDockIconPolicy() {
        let hide = UserDefaults.standard.bool(forKey: "hideDockIcon")
        if hide {
            UserDefaults.standard.set(true, forKey: "showMenuBarIcon")
            NSApp.setActivationPolicy(.accessory)
        } else {
            NSApp.setActivationPolicy(.regular)
        }
    }

    // MARK: - Launch at Login

    /// Register or unregister the app as a macOS login item to match the
    /// user's "launchAtLogin" preference. Uses SMAppService (macOS 13+).
    /// Called from Settings whenever the toggle changes.
    static func applyLaunchAtLoginPolicy() {
        let shouldLaunch = UserDefaults.standard.bool(forKey: "launchAtLogin")
        let service = SMAppService.mainApp
        do {
            if shouldLaunch {
                if service.status != .enabled { try service.register() }
            } else {
                if service.status == .enabled { try service.unregister() }
            }
        } catch {
            NSLog("Failed to update launch-at-login state: \(error.localizedDescription)")
        }
    }

    /// Reconcile the stored preference with the system's actual login-item state.
    /// The user can change this directly in System Settings > General > Login Items,
    /// so the system is the source of truth — sync the toggle to match at launch.
    static func syncLaunchAtLoginPreference() {
        let isEnabled = SMAppService.mainApp.status == .enabled
        UserDefaults.standard.set(isEnabled, forKey: "launchAtLogin")
    }

    // MARK: - Emoji Picker Suppression

    /// F19 — posted by suppressEmojiPicker(). The synthetic event inherits the live
    /// modifier state (including the held Fn flag), so the modifier-combo cancel
    /// guard must ignore this key code or it cancels the recording it just started.
    private static let emojiSuppressionKeyCode: CGKeyCode = 0x50  // F19 (80)

    private func suppressEmojiPicker() {
        // A robust way to suppress the emoji picker is to post a harmless keydown/keyup
        // with the F19 key (a non-modifier key), which immediately breaks the Globe key's double-tap
        // or press-and-release listener without causing a spurious flagsChanged event.
        let dummyKeyCode = Self.emojiSuppressionKeyCode
        let eventSource = CGEventSource(stateID: .hidSystemState)

        if let keyDown = CGEvent(
            keyboardEventSource: eventSource, virtualKey: dummyKeyCode, keyDown: true)
        {
            keyDown.post(tap: .cghidEventTap)
        }

        if let keyUp = CGEvent(
            keyboardEventSource: eventSource, virtualKey: dummyKeyCode, keyDown: false)
        {
            keyUp.post(tap: .cghidEventTap)
        }
    }

    // MARK: - Hotkey Monitoring

    private func setupHotkeyMonitoring() {
        setupSuppressingHotkeyEventTap()

        // Add global monitor for hotkey events
        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) {
            [weak self] event in
            self?.handleHotkeyEvent(event)
        }

        // Add local monitor for hotkey events (same logic)
        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) {
            [weak self] event in
            self?.handleHotkeyEvent(event)
            return event
        }

        globalKeyDownMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) {
            [weak self] event in
            self?.handleModifierComboEvent(event)
        }

        localKeyDownMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) {
            [weak self] event in
            self?.handleModifierComboEvent(event)
            return event
        }

        setupChordHotkeyListeners()
    }

    /// Chord hotkeys (e.g. ⌃V) are handled by the KeyboardShortcuts package:
    /// Carbon registration both delivers keyDown/keyUp and consumes the chord
    /// so it never reaches the focused app. Only enabled while the selected
    /// hotkey is `.chord`, otherwise the recorded chord would be swallowed
    /// system-wide for no reason.
    private func setupChordHotkeyListeners() {
        KeyboardShortcuts.onKeyDown(for: .dictationChord) { [weak self] in
            guard let self, self.getSelectedHotkey() == .chord else { return }
            self.handleHotkeyStateChange(isPressed: true)
        }
        KeyboardShortcuts.onKeyUp(for: .dictationChord) { [weak self] in
            guard let self, self.getSelectedHotkey() == .chord else { return }
            self.handleHotkeyStateChange(isPressed: false)
        }
        syncChordHotkeyEnabled()
    }

    /// Keep the Carbon registration in sync with the selected hotkey. Called at
    /// launch and whenever Settings changes the hotkey selection.
    static func syncChordHotkeyEnabled() {
        let isChord = UserDefaults.standard.string(forKey: "selectedHotkey") == HotkeyOption.chord.rawValue
        if isChord {
            KeyboardShortcuts.enable(.dictationChord)
        } else {
            KeyboardShortcuts.disable(.dictationChord)
        }
    }

    private func syncChordHotkeyEnabled() {
        Self.syncChordHotkeyEnabled()
    }

    private func setupSuppressingHotkeyEventTap() {
        guard hotkeyEventTap == nil else { return }

        let eventMask = (1 << CGEventType.flagsChanged.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else {
                return Unmanaged.passUnretained(event)
            }

            let appDelegate = Unmanaged<AppDelegate>.fromOpaque(refcon).takeUnretainedValue()
            return appDelegate.handleHotkeyEventTap(type: type, event: event)
        }

        guard
            let eventTap = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: CGEventMask(eventMask),
                callback: callback,
                userInfo: Unmanaged.passUnretained(self).toOpaque()
            )
        else {
            print("Failed to create suppressing hotkey event tap")
            return
        }

        let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: eventTap, enable: true)

        hotkeyEventTap = eventTap
        hotkeyEventTapSource = runLoopSource
    }

    private func handleHotkeyEventTap(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let hotkeyEventTap {
                CGEvent.tapEnable(tap: hotkeyEventTap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        guard type == .flagsChanged else {
            return Unmanaged.passUnretained(event)
        }

        let currentHotkey = getSelectedHotkey()
        guard currentHotkey == .fn else {
            return Unmanaged.passUnretained(event)
        }

        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        guard keyCode == currentHotkey.keyCode else {
            return Unmanaged.passUnretained(event)
        }

        let isPressed = event.flags.contains(.maskSecondaryFn)
        DispatchQueue.main.async { [weak self] in
            self?.handleHotkeyStateChange(isPressed: isPressed)
        }

        // Suppress the Fn flagsChanged event so terminal apps do not receive raw CSI sequences.
        return nil
    }

    private func handleHotkeyEvent(_ event: NSEvent) {
        let currentHotkey = getSelectedHotkey()
        guard currentHotkey != .chord else { return }  // Chords are handled by KeyboardShortcuts
        guard event.keyCode == currentHotkey.keyCode else { return }

        let isPressed = event.modifierFlags.contains(currentHotkey.modifierFlag)
        handleHotkeyStateChange(isPressed: isPressed)
    }

    private func handleHotkeyStateChange(isPressed: Bool) {
        guard !isDuplicateHotkeyEvent(isPressed: isPressed) else { return }

        let currentHotkey = getSelectedHotkey()
        if isPressed && !isHotkeyPressed {
            isHotkeyPressed = true
            hotkeyDownUptime = ProcessInfo.processInfo.systemUptime

            if currentHotkey == .fn {
                suppressEmojiPicker()
            }

            let recordingMode = UserDefaults.standard.integer(forKey: "recordingMode")
            if recordingMode == 1 {
                if AudioRecordingService.shared.isRecording {
                    miniRecorderController?.stopRecording()
                } else {
                    miniRecorderController?.startRecording()
                }
            } else {
                miniRecorderController?.startRecording()
            }
        } else if !isPressed && isHotkeyPressed {
            isHotkeyPressed = false

            let recordingMode = UserDefaults.standard.integer(forKey: "recordingMode")
            if recordingMode == 0 {
                miniRecorderController?.stopRecording()
            }
        }
    }

    /// Only SpeakType's own standard quit shortcut preserves active capture.
    /// A Command-Q sent to another foreground app is still subject to combo-cancel.
    static func preservesRecordingForQuit(
        characters: String?, modifiers: NSEvent.ModifierFlags, isApplicationActive: Bool
    ) -> Bool {
        let shortcutModifiers = modifiers.intersection([.command, .control, .option, .shift])
        return isApplicationActive && characters?.lowercased() == "q" && shortcutModifiers == .command
    }

    /// How long after the hotkey goes down a key press still counts as part of a
    /// shortcut (⌘C typed with a ⌘ hotkey) rather than typing during dictation.
    static let shortcutWindow: TimeInterval = 0.5

    /// Whether a key press made while the hotkey is held cancels the recording.
    /// Combo-cancel exists for modifier-only hotkeys (#43): the user pressed
    /// e.g. ⌘C while their ⌘ hotkey was recording. A chord hotkey already
    /// includes a non-modifier key, so this heuristic does not apply.
    /// The held hotkey's own flag is on every key press, so a key cancels only
    /// right after the hotkey went down, or when it adds another modifier.
    static func shouldCancelForKeyPress(
        keyCode: UInt16, modifiers: NSEvent.ModifierFlags, hotkey: HotkeyOption, isHoldMode: Bool,
        secondsSinceHotkeyDown: TimeInterval
    ) -> Bool {
        guard hotkey != .chord, isHoldMode else { return false }
        guard keyCode != hotkey.keyCode else { return false }
        // Ignore the synthetic F19 posted by suppressEmojiPicker() — it carries the
        // held Fn flag and would otherwise cancel the recording immediately.
        guard keyCode != emojiSuppressionKeyCode else { return false }
        return secondsSinceHotkeyDown < shortcutWindow
            || hasExtraModifier(modifiers, hotkey: hotkey)
    }

    /// Command, Control, Option or Shift beyond the hotkey's own. Fn is left out:
    /// arrow, Home/End and function keys carry it without Fn being held.
    private static func hasExtraModifier(_ modifiers: NSEvent.ModifierFlags, hotkey: HotkeyOption) -> Bool {
        !modifiers.intersection([.command, .control, .option, .shift])
            .subtracting(hotkey.modifierFlag).isEmpty
    }

    private func handleModifierComboEvent(_ event: NSEvent) {
        guard isHotkeyPressed else { return }
        guard !Self.preservesRecordingForQuit(
            characters: event.charactersIgnoringModifiers,
            modifiers: event.modifierFlags,
            isApplicationActive: NSApp.isActive
        ) else { return }
        guard Self.shouldCancelForKeyPress(
            keyCode: event.keyCode,
            modifiers: event.modifierFlags,
            hotkey: getSelectedHotkey(),
            isHoldMode: UserDefaults.standard.integer(forKey: "recordingMode") == 0,
            secondsSinceHotkeyDown: event.timestamp - hotkeyDownUptime
        ) else { return }

        isHotkeyPressed = false
        miniRecorderController?.cancelRecording()
    }

    private func isDuplicateHotkeyEvent(isPressed: Bool) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        let isDuplicate =
            abs(now - lastHandledHotkeyTimestamp) < 0.05
            && lastHandledHotkeyPressedState == isPressed

        lastHandledHotkeyTimestamp = now
        lastHandledHotkeyPressedState = isPressed
        return isDuplicate
    }

    private func getSelectedHotkey() -> HotkeyOption {
        // Migration: Check if old useFnKey setting exists
        if UserDefaults.standard.object(forKey: "useFnKey") != nil {
            let useFnKey = UserDefaults.standard.bool(forKey: "useFnKey")
            if useFnKey {
                UserDefaults.standard.set(HotkeyOption.fn.rawValue, forKey: "selectedHotkey")
                UserDefaults.standard.removeObject(forKey: "useFnKey")
                return .fn
            }
        }

        if let rawValue = UserDefaults.standard.string(forKey: "selectedHotkey"),
            let option = HotkeyOption(rawValue: rawValue)
        {
            return option
        }

        return .fn
    }

    // MARK: - Update Checking

    private func checkForUpdatesOnLaunch() {
        let updateService = UpdateService.shared
        let autoUpdate = UserDefaults.standard.bool(forKey: "autoUpdate")
        guard autoUpdate && updateService.shouldCheckForUpdates() else { return }

        Task {
            await updateService.checkForUpdates(silent: true)
        }
    }

    private func showUpdateWindow() {
        guard let update = UpdateService.shared.availableUpdate else { return }
        let window = updateWindow ?? NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 360),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        let updateSheetView = UpdateSheet(update: update, onDismiss: { [weak window] in window?.close() })
        window.contentViewController = NSHostingController(rootView: updateSheetView)
        window.title = "Software Update"
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = true
        if updateWindow == nil { window.center() }
        updateWindow = window
        UpdateService.shared.markReminderShown()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
}
