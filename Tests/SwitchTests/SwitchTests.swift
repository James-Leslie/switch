import Carbon.HIToolbox
import CoreGraphics
import Testing
@testable import Switch

@Suite struct SwitcherSelectionTests {
    @Test func tabSelectsTheAppUsedBeforeThisOne() {
        var selection = SwitcherSelection(windowCounts: [1, 3, 2])
        selection.moveApp(by: 1)
        #expect(selection.app == 1)
        #expect(selection.window == 0)
    }

    @Test func shiftTabSelectsTheLeastRecentApp() {
        var selection = SwitcherSelection(windowCounts: [1, 3, 2])
        selection.moveApp(by: -1)
        #expect(selection.app == 2)
    }

    @Test func appsWrapRoundBothWays() {
        var selection = SwitcherSelection(windowCounts: [1, 1, 1])
        selection.moveApp(by: 1)
        selection.moveApp(by: 1)
        selection.moveApp(by: 1)
        #expect(selection.app == 0)
        selection.moveApp(by: -1)
        #expect(selection.app == 2)
    }

    @Test func windowsGoRoundBothWays() {
        var selection = SwitcherSelection(windowCounts: [1, 3])
        selection.moveApp(by: 1)
        selection.moveWindow(by: -1)
        #expect(selection.window == 2)
        selection.moveWindow(by: 1)
        #expect(selection.window == 0)
        selection.moveWindow(by: 1)
        #expect(selection.window == 1)
    }

    /// The preview is for choosing between windows: it shows from the first ↑ or ↓, even on
    /// an app with one window, and goes when another app is selected.
    @Test func aWindowIsBeingChosenFromTheFirstArrowUntilTheAppChanges() {
        var selection = SwitcherSelection(windowCounts: [1, 3])
        #expect(!selection.isChoosingWindow)
        selection.moveWindow(by: 1)
        #expect(selection.isChoosingWindow)
        #expect(selection.window == 0)
        selection.moveApp(by: 1)
        #expect(!selection.isChoosingWindow)
    }

    @Test func movingToAnotherAppSelectsItsFrontWindow() {
        var selection = SwitcherSelection(windowCounts: [1, 3, 2])
        selection.moveApp(by: 1)
        selection.moveWindow(by: 2)
        selection.moveApp(by: 1)
        #expect(selection.app == 2)
        #expect(selection.window == 0)
    }

    @Test func anAppWithoutWindowsStaysOnNone() {
        var selection = SwitcherSelection(windowCounts: [0])
        selection.moveWindow(by: 1)
        #expect(selection.window == 0)
        #expect(!selection.isChoosingWindow)
    }

    @Test func whenAnAppQuitsTheSelectionStaysWithItsApp() {
        var selection = SwitcherSelection(windowCounts: [1, 3, 2, 1])
        selection.moveApp(by: 2)
        selection.moveWindow(by: 1)
        // One before it in the row: the same app is selected, one place along.
        selection.removeApp(at: 0)
        #expect(selection.windowCounts == [3, 2, 1])
        #expect(selection.app == 1)
        #expect(selection.window == 1)
        #expect(selection.isChoosingWindow)
        // One after it: nothing moves.
        selection.removeApp(at: 2)
        #expect(selection.app == 1)
        #expect(selection.window == 1)
    }

    @Test func whenTheSelectedAppQuitsTheNextTakesItsPlace() {
        var selection = SwitcherSelection(windowCounts: [1, 3, 2])
        selection.moveApp(by: 1)
        selection.moveWindow(by: 2)
        selection.removeApp(at: 1)
        #expect(selection.app == 1)
        #expect(selection.window == 0)
        #expect(!selection.isChoosingWindow)
        // The last in the row has nothing after it, so the one before is selected.
        selection.removeApp(at: 1)
        #expect(selection.app == 0)
    }

    @Test func closingAWindowSelectsTheOneThatTakesItsPlace() {
        var selection = SwitcherSelection(windowCounts: [1, 3])
        selection.moveApp(by: 1)
        selection.moveWindow(by: 2)
        selection.setWindowCount(2, ofApp: 1)
        #expect(selection.window == 1)
        #expect(selection.isChoosingWindow)
        // Another app's windows closing changes nothing here.
        selection.setWindowCount(0, ofApp: 0)
        #expect(selection.window == 1)
        // With its last window closed, there is nothing left to choose between.
        selection.setWindowCount(0, ofApp: 1)
        #expect(selection.window == 0)
        #expect(!selection.isChoosingWindow)
    }

    @Test func clickingAnAppSelectsItsFrontWindow() {
        var selection = SwitcherSelection(windowCounts: [3, 3])
        selection.moveWindow(by: 2)
        selection.select(app: 1)
        #expect(selection.app == 1)
        #expect(selection.window == 0)
        selection.select(app: 5)
        #expect(selection.app == 1)
    }
}

@Suite struct WindowOrderTests {
    @Test func windowsKeepTheirPlacesWhenTheAppReordersThem() {
        // Bringing windows forward changes the order an app lists them in. After one closes,
        // the rest stay where the switcher had them, and a new one goes last.
        #expect(Switcher.keepingOrder(of: [1, 2, 3, 4], in: [4, 1, 5, 3], same: ==) == [1, 3, 4, 5])
        #expect(Switcher.keepingOrder(of: [], in: [2, 1], same: ==) == [2, 1])
        #expect(Switcher.keepingOrder(of: [1, 2], in: [], same: ==).isEmpty)
    }
}

@Suite struct RecentAppsTests {
    @Test func ordersByMostRecentThenLaunchOrder() {
        #expect(RecentApps.sorted([10, 20, 30, 40], by: [30, 10]) == [30, 10, 20, 40])
    }
}

@Suite struct ShortcutsTests {
    private func action(_ key: Int, _ modifiers: Int, in shortcuts: [Shortcuts.Shortcut]) -> Shortcuts.Action? {
        shortcuts.first { $0.key == key && $0.modifiers == modifiers }?.action
    }

    @Test func commandTabIsAlwaysHeld() {
        for switching in [false, true] {
            let held = Shortcuts.shortcuts(whileSwitching: switching)
            #expect(action(kVK_Tab, cmdKey, in: held) == .switcher(.nextApp))
            #expect(action(kVK_Tab, cmdKey | shiftKey, in: held) == .switcher(.previousApp))
        }
    }

    /// Outside the switcher, ⌘Tab is all that is taken from other apps.
    @Test func nothingElseIsHeldWhileIdle() {
        #expect(Shortcuts.shortcuts(whileSwitching: false).map(\.key) == [kVK_Tab, kVK_Tab])
    }

    @Test func theSwitcherHoldsItsOtherKeysWhileItIsOpen() {
        let switching = Shortcuts.shortcuts(whileSwitching: true)
        #expect(action(kVK_LeftArrow, cmdKey, in: switching) == .switcher(.previousApp))
        #expect(action(kVK_RightArrow, cmdKey, in: switching) == .switcher(.nextApp))
        #expect(action(kVK_UpArrow, cmdKey, in: switching) == .switcher(.previousWindow))
        #expect(action(kVK_DownArrow, cmdKey, in: switching) == .switcher(.nextWindow))
        #expect(action(kVK_Return, cmdKey, in: switching) == .switcher(.commit))
        #expect(action(kVK_Escape, cmdKey, in: switching) == .switcher(.cancel))
    }

    @Test func theSwitchersKeysWorkWithShiftStillDown() {
        let switching = Shortcuts.shortcuts(whileSwitching: true)
        #expect(action(kVK_DownArrow, cmdKey | shiftKey, in: switching) == .switcher(.nextWindow))
        #expect(action(kVK_Escape, cmdKey | shiftKey, in: switching) == .switcher(.cancel))
    }

    /// ⌘Q and ⌘H must not reach the app in front while the switcher is open: one is for the
    /// selected app, and the other does nothing.
    @Test func quitAndHideAreKeptFromTheAppInFrontWhileSwitching() {
        let switching = Shortcuts.shortcuts(whileSwitching: true)
        #expect(action(kVK_ANSI_Q, cmdKey, in: switching) == .switcher(.quit))
        #expect(action(kVK_ANSI_H, cmdKey, in: switching) == .nothing)
        #expect(action(kVK_ANSI_Q, cmdKey, in: Shortcuts.shortcuts(whileSwitching: false)) == nil)
    }

    @Test func noKeyIsHeldTwice() {
        for switching in [false, true] {
            let held = Shortcuts.shortcuts(whileSwitching: switching)
            let combos = Set(held.map { "\($0.key)+\($0.modifiers)" })
            #expect(combos.count == held.count)
        }
    }
}

@Suite struct HintTests {
    typealias Hint = SwitcherView.Hint

    @Test func anAppWithSeveralWindowsShowsTheArrows() {
        #expect(SwitcherView.hints(windowCount: 3, canQuit: true, isChoosingWindow: false)
            == [Hint(keys: ["↑", "↓"], action: "Windows"), Hint(keys: ["Q"], action: "Quit")])
    }

    @Test func anAppWithOneWindowHasNoneToGoRound() {
        #expect(SwitcherView.hints(windowCount: 1, canQuit: true, isChoosingWindow: false)
            == [Hint(keys: ["Q"], action: "Quit")])
    }

    @Test func qClosesTheWindowBeingPreviewed() {
        #expect(SwitcherView.hints(windowCount: 2, canQuit: true, isChoosingWindow: true)
            == [Hint(keys: ["↑", "↓"], action: "Windows"), Hint(keys: ["Q"], action: "Close Window")])
    }

    @Test func finderIsNotOfferedToQuit() {
        #expect(SwitcherView.hints(windowCount: 1, canQuit: false, isChoosingWindow: false).isEmpty)
        #expect(SwitcherView.hints(windowCount: 1, canQuit: false, isChoosingWindow: true)
            == [Hint(keys: ["Q"], action: "Close Window")])
    }
}
