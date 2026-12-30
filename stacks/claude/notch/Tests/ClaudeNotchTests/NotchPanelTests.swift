import AppKit
import Testing
@testable import ClaudeNotch

@MainActor
struct NotchPanelTests {
    /// Below the menu bar, the panel still draws but the bar takes every click on the pin and gear.
    @Test func sitsAboveTheMenuBar() {
        let panel = NotchPanel(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100))
        #expect(panel.level.rawValue > NSWindow.Level.mainMenu.rawValue)
        #expect(panel.level.rawValue < NSWindow.Level.popUpMenu.rawValue)
    }
}
