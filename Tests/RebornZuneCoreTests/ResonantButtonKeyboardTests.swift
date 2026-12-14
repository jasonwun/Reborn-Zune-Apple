import AppKit
import SwiftUI
import XCTest
@testable import RebornZuneCore

@MainActor
final class ResonantButtonKeyboardTests: XCTestCase {
    private var window: NSWindow?

    override func tearDown() async throws {
        window?.orderOut(nil)
        window?.contentViewController = nil
        window = nil
    }

    func testFocusedButtonActivatesOnceOnSpace() {
        var activationCount = 0
        host(ResonantButton("Play album", variant: .primary) { activationCount += 1 })
        focusButton()

        sendKey(keyCode: 49, characters: " ")

        XCTAssertEqual(activationCount, 1)
    }

    func testFocusedButtonActivatesOnceOnReturn() {
        var activationCount = 0
        host(ResonantButton("Play album", variant: .primary) { activationCount += 1 })
        focusButton()

        sendKey(keyCode: 36, characters: "\r")

        XCTAssertEqual(activationCount, 1)
    }

    func testDisabledButtonDoesNotActivateOnSpaceOrReturn() {
        var activationCount = 0
        host(
            ResonantButton("Create", variant: .primary) { activationCount += 1 }
                .disabled(true)
        )
        focusButton()

        sendKey(keyCode: 49, characters: " ")
        sendKey(keyCode: 36, characters: "\r")

        XCTAssertEqual(activationCount, 0)
    }

    func testFocusedDefaultActionButtonActivatesOnceOnReturn() {
        var activationCount = 0
        host(
            ResonantButton("Create", variant: .primary) { activationCount += 1 }
                .keyboardShortcut(.defaultAction)
        )
        focusButton()

        sendKey(keyCode: 36, characters: "\r")

        XCTAssertEqual(activationCount, 1)
    }

    func testPlaylistNameFieldReturnSubmitsOnce() {
        var submittedNames: [String] = []
        host(MacPlaylistNameSheet(
            title: "CREATE PLAYLIST",
            confirmation: "Create",
            initialName: "Keyboard",
            onCancel: {},
            onConfirm: { submittedNames.append($0) }
        ))

        sendKey(keyCode: 36, characters: "\r")

        XCTAssertEqual(submittedNames, ["Keyboard"])
    }

    private func host<Content: View>(_ content: Content) {
        let controller = NSHostingController(rootView: content)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 240),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = controller
        window.orderFrontRegardless()
        window.makeKey()
        window.makeFirstResponder(controller.view)
        controller.view.layoutSubtreeIfNeeded()
        self.window = window
    }

    private func focusButton() {
        sendKey(keyCode: 48, characters: "\t")
    }

    private func sendKey(keyCode: UInt16, characters: String) {
        guard let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window?.windowNumber ?? 0,
            context: nil,
            characters: characters,
            charactersIgnoringModifiers: characters,
            isARepeat: false,
            keyCode: keyCode
        ) else {
            return XCTFail("Could not create key event")
        }
        NSApp.sendEvent(event)
    }
}
