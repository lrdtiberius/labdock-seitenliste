import Foundation

enum DockSide: String, CaseIterable, Codable {
    case left, right

    var title: String { self == .left ? "Links" : "Rechts" }
}

enum DockAlignment: String, CaseIterable, Codable {
    case top, center, bottom

    var title: String {
        switch self {
        case .top: "Oben"
        case .center: "Mittig"
        case .bottom: "Unten"
        }
    }
}

struct DockPreferences: Codable, Equatable {
    static let primaryDisplay = "primary"
    static let allDisplays = "all"
    static let iconSizes: ClosedRange<Double> = 28...72
    static let opacities: ClosedRange<Double> = 0.40...1
    static let spacings: ClosedRange<Double> = 2...20
    static let edgeInsets: ClosedRange<Double> = 8...72

    var side: DockSide = .left
    var alignment: DockAlignment = .center
    var display = primaryDisplay
    var iconSize = 46.0
    var opacity = 0.94
    var spacing = 6.0
    var edgeInset = 14.0
    var autoHide = false
    var showInFullScreen = false
    var isEnabled = true

    var dimensions: DockDimensions {
        DockDimensions(iconSize: CGFloat(iconSize), spacing: CGFloat(spacing))
    }

    mutating func clampDimensions() {
        iconSize = min(max(iconSize, Self.iconSizes.lowerBound), Self.iconSizes.upperBound)
        opacity = min(max(opacity, Self.opacities.lowerBound), Self.opacities.upperBound)
        spacing = min(max(spacing, Self.spacings.lowerBound), Self.spacings.upperBound)
        edgeInset = min(max(edgeInset, Self.edgeInsets.lowerBound), Self.edgeInsets.upperBound)
    }
}

struct DockDimensions {
    static let padding: CGFloat = 8
    static let footerHeight: CGFloat = 30
    static let footerGap: CGFloat = 7
    static let scrollbarSpace: CGFloat = 14

    let iconSize: CGFloat
    let spacing: CGFloat

    var panelWidth: CGFloat { iconSize + 34 }
    var rowHeight: CGFloat { iconSize + 10 }
    var rowStride: CGFloat { rowHeight + spacing }

    func appsHeight(_ count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        return CGFloat(count) * rowStride - spacing
    }

    func panelHeight(_ count: Int) -> CGFloat {
        let footer = count > 0 ? Self.footerHeight + Self.footerGap : Self.footerHeight
        return appsHeight(count) + footer + 2 * Self.padding
    }

    func insertionIndex(at y: CGFloat, count: Int) -> Int {
        (0..<count).first { y < CGFloat($0) * rowStride + rowHeight / 2 } ?? count
    }
}

struct DockLayout {
    static let sharedEdgeInset: CGFloat = 28
    static let topBottomInset: CGFloat = 10

    let panel: CGRect
    let handle: CGRect
    let activationZone: CGRect
    let holdZone: CGRect

    init(screen: CGRect, visible: CGRect, neighbors: [CGRect], preferences: DockPreferences, count: Int) {
        let sharesEdge = neighbors.contains { other in
            let verticalOverlap = min(screen.maxY, other.maxY) - max(screen.minY, other.minY)
            guard verticalOverlap > 0 else { return false }
            switch preferences.side {
            case .left:
                return other.minX < screen.minX && other.maxX >= screen.minX - 1
            case .right:
                return other.maxX > screen.maxX && other.minX <= screen.maxX + 1
            }
        }
        let inset = CGFloat(preferences.edgeInset)
        let dimensions = preferences.dimensions
        let contentHeight = dimensions.panelHeight(count)
        let height = min(contentHeight, max(1, visible.height - 2 * Self.topBottomInset))
        let scrollbarSpace = contentHeight > height ? DockDimensions.scrollbarSpace : 0
        let width = min(dimensions.panelWidth + scrollbarSpace, visible.width)
        let x: CGFloat
        switch preferences.side {
        case .left:
            let left = max(visible.minX + inset, screen.minX + (sharesEdge ? Self.sharedEdgeInset : 0))
            x = min(left, visible.maxX - width)
        case .right:
            let right = min(visible.maxX - inset, screen.maxX - (sharesEdge ? Self.sharedEdgeInset : 0))
            x = max(right - width, visible.minX)
        }
        let y: CGFloat
        switch preferences.alignment {
        case .top: y = visible.maxY - height - Self.topBottomInset
        case .center: y = visible.midY - height / 2
        case .bottom: y = visible.minY + Self.topBottomInset
        }
        let rail = CGRect(x: x.rounded(), y: y.rounded(), width: width, height: height)
        let gripWidth: CGFloat = 5
        let gripHeight = min(42, height)
        let gripX = preferences.side == .left ? rail.minX : rail.maxX - gripWidth
        let grip = CGRect(x: gripX, y: (rail.midY - gripHeight / 2).rounded(), width: gripWidth, height: gripHeight)
        panel = rail
        handle = grip
        activationZone = grip.insetBy(dx: -9, dy: -5).intersection(screen)
        holdZone = rail.insetBy(dx: -6, dy: -6).intersection(screen)
    }
}

struct DockRevealState {
    static let revealDelay: TimeInterval = 0.22
    static let hideDelay: TimeInterval = 0.48

    private(set) var isVisible = false
    private var transitionStarted: TimeInterval?

    mutating func update(at time: TimeInterval, nearHandle: Bool, nearPanel: Bool, interacting: Bool) {
        let canTransition = isVisible ? !nearPanel && !interacting : nearHandle
        guard canTransition else {
            transitionStarted = nil
            return
        }
        let start = transitionStarted ?? time
        transitionStarted = start
        let delay = isVisible ? Self.hideDelay : Self.revealDelay
        if time - start >= delay {
            isVisible.toggle()
            transitionStarted = nil
        }
    }
}
