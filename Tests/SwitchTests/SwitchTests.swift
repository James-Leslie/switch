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

@Suite struct SnappingTests {
    /// A 1440 × 875 usable area below a 25 pt menu bar, in Accessibility's coordinates.
    let laptop = CGRect(x: 0, y: 25, width: 1440, height: 875)
    /// A second display to the laptop's left.
    let external = CGRect(x: -1920, y: -100, width: 1920, height: 1055)
    let floating = CGRect(x: 200, y: 150, width: 800, height: 500)

    @Test func flipsAppKitCoordinatesToAccessibilitys() {
        // A screen above the main one in AppKit (y up) is at negative y in Accessibility (y down).
        let above = Snapping.accessibilityRect(CGRect(x: 0, y: 900, width: 1440, height: 875), mainScreenHeight: 900)
        #expect(above == CGRect(x: 0, y: -875, width: 1440, height: 875))
    }

    @Test func halvesMeetWithNoGap() {
        let area = CGRect(x: 0, y: 25, width: 1441, height: 875)
        let left = Snapping.half(.left, of: area)
        let right = Snapping.half(.right, of: area)
        #expect(left.width == 720)
        #expect(right.minX == left.maxX)
        #expect(right.maxX == area.maxX)
    }

    private func move(_ side: SnapSide, from frame: CGRect, on screens: [CGRect], saved: CGRect? = nil) -> Snapping.Move? {
        Snapping.move(side, frame: frame, screens: screens, savedFrame: saved)
    }

    @Test func aFloatingWindowSnapsToThatHalfAndIsKept() {
        let move = move(.left, from: floating, on: [laptop])
        #expect(move?.frame == CGRect(x: 0, y: 25, width: 720, height: 875))
        #expect(move?.savedFrame == floating)
    }

    @Test func snappingTheOtherWayRestoresTheWindow() {
        let move = move(.left, from: Snapping.half(.right, of: laptop), on: [laptop], saved: floating)
        #expect(move == .init(frame: floating, savedFrame: nil))
    }

    @Test func withNothingToRestoreItCrossesToTheOtherHalf() {
        let move = move(.left, from: Snapping.half(.right, of: laptop), on: [laptop])
        #expect(move?.frame == Snapping.half(.left, of: laptop))
        #expect(move?.savedFrame == nil)
    }

    @Test func snappingAgainMovesToTheNextDisplayAndStaysRestorable() {
        let move = move(.left, from: Snapping.half(.left, of: laptop), on: [laptop, external], saved: floating)
        #expect(move?.frame == Snapping.half(.right, of: external))
        #expect(move?.savedFrame == floating)
    }

    @Test func snappingAgainWithOneDisplayStays() {
        #expect(move(.left, from: Snapping.half(.left, of: laptop), on: [laptop]) == nil)
        #expect(move(.right, from: Snapping.half(.right, of: laptop), on: [laptop]) == nil)
    }

    /// The external display is to the laptop's left; going right from the laptop comes
    /// round to it.
    @Test func snappingAgainPastTheLastDisplayGoesRoundToTheFirst() {
        let move = move(.right, from: Snapping.half(.right, of: laptop), on: [laptop, external])
        #expect(move?.frame == Snapping.half(.left, of: external))
    }

    /// Displays one above the other have no left or right between them, and still take turns.
    @Test func snappingAgainMovesBetweenDisplaysStackedOneAboveTheOther() {
        let above = CGRect(x: 0, y: 30, width: 5120, height: 1410)
        let below = CGRect(x: 0, y: 1472, width: 1512, height: 950)
        for side in [SnapSide.left, .right] {
            let down = move(side, from: Snapping.half(side, of: above), on: [above, below])
            #expect(down?.frame == Snapping.half(side.opposite, of: below))
            let up = move(side, from: Snapping.half(side, of: below), on: [above, below])
            #expect(up?.frame == Snapping.half(side.opposite, of: above))
        }
    }

    @Test func displaysAreTakenFromLeftToRight() {
        let left = CGRect(x: -1000, y: 0, width: 1000, height: 800)
        let middle = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let right = CGRect(x: 1000, y: 0, width: 1000, height: 800)
        let screens = [middle, right, left]
        #expect(Snapping.neighbour(of: 0, toThe: .left, in: screens) == 2)
        #expect(Snapping.neighbour(of: 0, toThe: .right, in: screens) == 1)
        #expect(Snapping.neighbour(of: 1, toThe: .right, in: screens) == 2)
        #expect(Snapping.neighbour(of: 2, toThe: .left, in: screens) == 1)
    }

    @Test func aWindowRestoredOnAnotherDisplayKeepsItsSizeThere() {
        // Snapped from the laptop over to the external display, then back out.
        let move = move(.left, from: Snapping.half(.right, of: external), on: [laptop, external], saved: floating)
        #expect(move?.frame.size == floating.size)
        #expect(move.map { external.contains($0.frame) } == true)
        #expect(move?.savedFrame == nil)
    }

    @Test func fillingTakesTheWholeScreenAndFillingAgainRestores() {
        let fill = Snapping.fill(frame: floating, screens: [laptop], savedFrame: nil)
        #expect(fill == .init(frame: laptop, savedFrame: floating))
        let back = Snapping.fill(frame: laptop, screens: [laptop], savedFrame: floating)
        #expect(back == .init(frame: floating, savedFrame: nil))
        #expect(Snapping.fill(frame: laptop, screens: [laptop], savedFrame: nil) == nil)
    }

    /// Through halves and fills alike, the frame from before the first snap is the one kept.
    @Test func movingBetweenAHalfAndFillingKeepsTheOriginalFrame() {
        let fromHalf = Snapping.fill(frame: Snapping.half(.left, of: laptop), screens: [laptop], savedFrame: floating)
        #expect(fromHalf == .init(frame: laptop, savedFrame: floating))
        let toHalf = move(.right, from: laptop, on: [laptop], saved: floating)
        #expect(toHalf?.frame == Snapping.half(.right, of: laptop))
        #expect(toHalf?.savedFrame == floating)
    }

    /// Going into a half leaves the other half of that screen to offer; anything else doesn't.
    @Test func onlyAWindowGoingIntoAHalfLeavesSpaceBesideIt() {
        #expect(move(.left, from: floating, on: [laptop])?.spaceBeside == Snapping.half(.right, of: laptop))
        #expect(move(.right, from: Snapping.half(.left, of: laptop), on: [laptop])?.spaceBeside
            == Snapping.half(.left, of: laptop))
        let across = move(.left, from: Snapping.half(.left, of: laptop), on: [laptop, external], saved: floating)
        #expect(across?.spaceBeside == Snapping.half(.left, of: external))

        let restored = move(.left, from: Snapping.half(.right, of: laptop), on: [laptop], saved: floating)
        #expect(restored?.spaceBeside == nil)
        #expect(Snapping.fill(frame: floating, screens: [laptop], savedFrame: nil)?.spaceBeside == nil)
    }

    @Test func aWindowChosenForTheSpaceGoesThereAndCanGoBack() {
        let space = Snapping.half(.right, of: laptop)
        let move = Snapping.place(frame: floating, in: space, screens: [laptop, external], savedFrame: nil)
        #expect(move == .init(frame: space, savedFrame: floating))
        // One that was snapped somewhere else keeps the frame from before that.
        let snapped = Snapping.half(.left, of: external)
        let moved = Snapping.place(frame: snapped, in: space, screens: [laptop, external], savedFrame: floating)
        #expect(moved == .init(frame: space, savedFrame: floating))
    }

    @Test func windowsThatFallShortOfTheHalfStillCountAsSnapped() {
        // Terminal sizes itself in whole characters and lines.
        let half = Snapping.half(.left, of: laptop)
        let terminal = CGRect(x: half.minX, y: half.minY, width: half.width - 6, height: half.height - 14)
        #expect(Snapping.isSnapped(terminal, to: half))
        #expect(!Snapping.isSnapped(floating, to: half))
    }

    @Test func aWindowBelongsToTheScreenHoldingMostOfIt() {
        let straddling = CGRect(x: -300, y: 100, width: 800, height: 400)
        #expect(Snapping.screenIndex(for: straddling, in: [laptop, external]) == 0)
        let offScreen = CGRect(x: -5000, y: 100, width: 100, height: 100)
        #expect(Snapping.screenIndex(for: offScreen, in: [laptop, external]) == 1)
    }
}

@Suite struct GridSelectionTests {
    /// Five things, three across: a full row, and a row of two.
    @Test func arrowsStepThroughInOrderAndStopAtTheEnds() {
        var selection = GridSelection(count: 5, columns: 3)
        selection.move(across: -1)
        #expect(selection.index == 0)
        for _ in 0..<3 { selection.move(across: 1) }
        #expect(selection.index == 3)
        for _ in 0..<3 { selection.move(across: 1) }
        #expect(selection.index == 4)
    }

    @Test func upAndDownMoveARow() {
        var selection = GridSelection(count: 5, columns: 3)
        selection.move(across: 1)
        selection.move(down: 1)
        #expect(selection.index == 4)
        selection.move(down: 1)
        #expect(selection.index == 4)
        selection.move(down: -1)
        #expect(selection.index == 1)
        selection.move(down: -1)
        #expect(selection.index == 1)
    }

    @Test func downOntoAShortRowGoesToItsLast() {
        var selection = GridSelection(count: 5, columns: 3)
        selection.move(across: 2)
        selection.move(down: 1)
        #expect(selection.index == 4)
    }

    @Test func anEmptyGridStaysPut() {
        var selection = GridSelection(count: 0, columns: 3)
        selection.move(across: 1)
        selection.move(down: 1)
        #expect(selection.index == 0)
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
            let held = Shortcuts.shortcuts(whileSwitching: switching, snapKeys: .command)
            #expect(action(kVK_Tab, cmdKey, in: held) == .switcher(.nextApp))
            #expect(action(kVK_Tab, cmdKey | shiftKey, in: held) == .switcher(.previousApp))
        }
    }

    @Test func commandArrowsSnapUntilTheSwitcherOpens() {
        let idle = Shortcuts.shortcuts(whileSwitching: false, snapKeys: .command)
        #expect(action(kVK_LeftArrow, cmdKey, in: idle) == .snap(.left))
        #expect(action(kVK_RightArrow, cmdKey, in: idle) == .snap(.right))
        #expect(action(kVK_UpArrow, cmdKey, in: idle) == .fill)

        let switching = Shortcuts.shortcuts(whileSwitching: true, snapKeys: .command)
        #expect(action(kVK_LeftArrow, cmdKey, in: switching) == .switcher(.previousApp))
        #expect(action(kVK_RightArrow, cmdKey, in: switching) == .switcher(.nextApp))
        #expect(action(kVK_UpArrow, cmdKey, in: switching) == .switcher(.previousWindow))
        #expect(action(kVK_DownArrow, cmdKey, in: switching) == .switcher(.nextWindow))
        #expect(action(kVK_Return, cmdKey, in: switching) == .switcher(.commit))
        #expect(action(kVK_Escape, cmdKey, in: switching) == .switcher(.cancel))
    }

    /// Outside the switcher, only ⌘Tab and the three snap keys are taken from other apps.
    @Test func nothingElseIsHeldWhileIdle() {
        #expect(Shortcuts.shortcuts(whileSwitching: false, snapKeys: .command).count == 5)
        #expect(Shortcuts.shortcuts(whileSwitching: false, snapKeys: .controlOption).count == 5)
    }

    /// With the other snap keys chosen, ⌘ and the arrows go on moving through text.
    @Test func theOtherSnapKeysLeaveCommandArrowsToTheApp() {
        let idle = Shortcuts.shortcuts(whileSwitching: false, snapKeys: .controlOption)
        #expect(action(kVK_LeftArrow, cmdKey, in: idle) == nil)
        #expect(action(kVK_LeftArrow, controlKey | optionKey, in: idle) == .snap(.left))
        #expect(action(kVK_RightArrow, controlKey | optionKey, in: idle) == .snap(.right))
        #expect(action(kVK_UpArrow, cmdKey, in: idle) == nil)
        #expect(action(kVK_UpArrow, controlKey | optionKey, in: idle) == .fill)
    }

    @Test func theSwitchersKeysWorkWithShiftStillDown() {
        let switching = Shortcuts.shortcuts(whileSwitching: true, snapKeys: .command)
        #expect(action(kVK_DownArrow, cmdKey | shiftKey, in: switching) == .switcher(.nextWindow))
        #expect(action(kVK_Escape, cmdKey | shiftKey, in: switching) == .switcher(.cancel))
    }

    /// ⌘Q and ⌘H must not reach the app in front while the switcher is open: one is for the
    /// selected app, and the other does nothing.
    @Test func quitAndHideAreKeptFromTheAppInFrontWhileSwitching() {
        let switching = Shortcuts.shortcuts(whileSwitching: true, snapKeys: .command)
        #expect(action(kVK_ANSI_Q, cmdKey, in: switching) == .switcher(.quit))
        #expect(action(kVK_ANSI_H, cmdKey, in: switching) == .nothing)
        let idle = Shortcuts.shortcuts(whileSwitching: false, snapKeys: .command)
        #expect(action(kVK_ANSI_Q, cmdKey, in: idle) == nil)
    }

    @Test func noKeyIsHeldTwice() {
        for switching in [false, true] {
            for snapKeys in SnapKeys.allCases {
                let held = Shortcuts.shortcuts(whileSwitching: switching, snapKeys: snapKeys)
                let combos = Set(held.map { "\($0.key)+\($0.modifiers)" })
                #expect(combos.count == held.count)
            }
        }
    }
}
