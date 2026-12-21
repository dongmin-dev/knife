import AppKit
import Testing

func layout(
    bottom: CGFloat = 64, top: CGFloat = 33, side: CGFloat = 0, safeBottom: CGFloat = 0,
    tile: CGFloat = 44, autoHide: Bool = true, edge: String = "bottom", display: CGDirectDisplayID = 1,
    width: CGFloat = 1512, origin: CGPoint = .zero
) -> DockLayout {
    let frame = CGRect(origin: origin, size: CGSize(width: width, height: 982))
    return DockLayout(
        display: display, frame: frame,
        visibleFrame: CGRect(x: origin.x, y: origin.y + bottom, width: width - side, height: 982 - top - bottom),
        safeBottom: safeBottom, autoHide: autoHide, edge: edge, tileSize: tile
    )
}

struct DockLayoutTests {
    @Test func recognizesMissionControlGap() {
        let before = layout()
        let after = layout(bottom: 0)
        #expect(before.visibleFrame.height == 885)
        #expect(after.visibleFrame.height == 949)
        #expect(before.hasGap)
        #expect(after.recovered(from: before))
        #expect(!after.hasGap)
    }

    @Test func accountsForCrowdedDocksAndSecondaryScreens() {
        #expect(layout(bottom: 45, tile: 100).hasGap)
        #expect(layout(bottom: 32, tile: 16).hasGap)
        let origin = CGPoint(x: -1512, y: -320)
        let gap = layout(origin: origin)
        #expect(gap.hasGap)
        #expect(layout(bottom: 1, origin: origin).recovered(from: gap))
    }

    @Test func rejectsOrdinaryReservedSpace() {
        let normal = [
            layout(bottom: 0), layout(bottom: 2), layout(bottom: 20), layout(bottom: 115),
            layout(autoHide: false), layout(edge: "left"), layout(edge: "right"),
            layout(safeBottom: 64), layout(top: 0), layout(top: 96), layout(side: 32), layout(width: 480),
        ]
        for screen in normal { #expect(!screen.hasGap) }
    }

    @Test func aChangedConfigurationDoesNotCountAsARepair() {
        let other = [
            layout(), layout(bottom: 12), layout(bottom: 0, display: 2), layout(bottom: 0, tile: 64),
            layout(bottom: 0, top: 24), layout(bottom: 0, autoHide: false), layout(bottom: 0, edge: "left"),
            layout(bottom: 0, width: 1920), layout(bottom: 0, safeBottom: 40),
        ]
        for screen in other { #expect(!screen.recovered(from: layout())) }
    }
}
