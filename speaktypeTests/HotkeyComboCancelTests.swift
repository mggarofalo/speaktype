import AppKit
import XCTest
@testable import speaktype

@MainActor
final class HotkeyComboCancelTests: XCTestCase {
    private let keyA: UInt16 = 0
    private let keyC: UInt16 = 8
    private let key4: UInt16 = 21
    private let leftArrow: UInt16 = 123
    private let f19: UInt16 = 0x50

    private func cancels(
        _ keyCode: UInt16, _ modifiers: NSEvent.ModifierFlags, hotkey: HotkeyOption,
        after seconds: TimeInterval, holdMode: Bool = true
    ) -> Bool {
        AppDelegate.shouldCancelForKeyPress(
            keyCode: keyCode, modifiers: modifiers, hotkey: hotkey, isHoldMode: holdMode,
            secondsSinceHotkeyDown: seconds)
    }

    func testShortcutRightAfterHotkeyCancels() {
        XCTAssertTrue(cancels(keyC, .command, hotkey: .rightCommand, after: 0.1))
    }

    func testPlainLetterAfterWindowDoesNotCancel() {
        XCTAssertFalse(cancels(keyA, .option, hotkey: .rightOption, after: 2))
        XCTAssertFalse(cancels(keyC, .command, hotkey: .rightCommand, after: 0.5))
    }

    func testExtraModifierCancelsAnyTime() {
        XCTAssertTrue(cancels(key4, [.command, .shift], hotkey: .rightCommand, after: 2))
        XCTAssertTrue(cancels(keyA, [.option, .control], hotkey: .leftOption, after: 30))
        XCTAssertTrue(cancels(keyC, [.function, .command], hotkey: .fn, after: 2))
    }

    func testFnFlagIsNotAnExtraModifier() {
        XCTAssertFalse(cancels(leftArrow, [.option, .function, .numericPad], hotkey: .rightOption, after: 2))
        XCTAssertFalse(cancels(keyA, .function, hotkey: .fn, after: 2))
    }

    func testCapsLockIsNotAnExtraModifier() {
        XCTAssertFalse(cancels(keyA, [.option, .capsLock], hotkey: .rightOption, after: 2))
    }

    func testToggleModeAndChordNeverCancel() {
        XCTAssertFalse(cancels(keyC, .command, hotkey: .rightCommand, after: 0.1, holdMode: false))
        XCTAssertFalse(cancels(keyC, [.command, .shift], hotkey: .chord, after: 0.1))
    }

    func testHotkeyOwnKeyAndSyntheticF19NeverCancel() {
        XCTAssertFalse(cancels(HotkeyOption.rightOption.keyCode, .option, hotkey: .rightOption, after: 0.1))
        XCTAssertFalse(cancels(f19, .function, hotkey: .fn, after: 0))
    }
}
