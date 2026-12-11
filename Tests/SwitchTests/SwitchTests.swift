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

    @Test func windowsStopAtTheEnds() {
        var selection = SwitcherSelection(windowCounts: [1, 3])
        selection.moveApp(by: 1)
        selection.moveWindow(by: -1)
        #expect(selection.window == 0)
        selection.moveWindow(by: 1)
        selection.moveWindow(by: 1)
        selection.moveWindow(by: 1)
        #expect(selection.window == 2)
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
    }

    @Test func clickingKeepsWithinTheList() {
        var selection = SwitcherSelection(windowCounts: [1, 3])
        selection.select(app: 1, window: 9)
        #expect(selection.app == 1)
        #expect(selection.window == 2)
        selection.select(app: 5, window: 0)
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

    @Test func aFloatingWindowSnapsToThatHalf() {
        let target = Snapping.target(.left, frame: floating, screens: [laptop], savedFrame: nil)
        #expect(target == CGRect(x: 0, y: 25, width: 720, height: 875))
    }

    @Test func snappingTheOtherWayRestoresTheWindow() {
        let right = Snapping.half(.right, of: laptop)
        let target = Snapping.target(.left, frame: right, screens: [laptop], savedFrame: floating)
        #expect(target == floating)
    }

    @Test func withNothingToRestoreItCrossesToTheOtherHalf() {
        let right = Snapping.half(.right, of: laptop)
        let target = Snapping.target(.left, frame: right, screens: [laptop], savedFrame: nil)
        #expect(target == Snapping.half(.left, of: laptop))
    }

    @Test func snappingAgainMovesToTheNextDisplay() {
        let left = Snapping.half(.left, of: laptop)
        let target = Snapping.target(.left, frame: left, screens: [laptop, external], savedFrame: nil)
        #expect(target == Snapping.half(.right, of: external))
    }

    @Test func snappingAgainWithNoDisplayThatWayStays() {
        let left = Snapping.half(.left, of: laptop)
        #expect(Snapping.target(.left, frame: left, screens: [laptop], savedFrame: nil) == nil)
        let right = Snapping.half(.right, of: laptop)
        #expect(Snapping.target(.right, frame: right, screens: [laptop, external], savedFrame: nil) == nil)
    }

    @Test func aWindowRestoredOnAnotherDisplayKeepsItsSizeThere() {
        // Snapped from the laptop over to the external display, then back out.
        let right = Snapping.half(.right, of: external)
        let target = Snapping.target(.left, frame: right, screens: [laptop, external], savedFrame: floating)
        #expect(target?.size == floating.size)
        #expect(target.map { external.contains($0) } == true)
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

@Suite struct RecentAppsTests {
    @Test func ordersByMostRecentThenLaunchOrder() {
        #expect(RecentApps.sorted([10, 20, 30, 40], by: [30, 10]) == [30, 10, 20, 40])
    }
}
