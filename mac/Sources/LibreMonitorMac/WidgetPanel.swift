import AppKit
import SwiftUI

/// The floating widget window: borderless, transparent, always on top, joins every Space, draggable from its background.
final class WidgetPanel: NSPanel {
    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 172),
            styleMask: [.borderless, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: false)

        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        acceptsMouseMovedEvents = true // for the resize cursor near the edges
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        minSize = NSSize(width: 224, height: 148)
        maxSize = NSSize(width: 900, height: 640)
    }

    /// Called with the vertical scroll amount when the wheel or trackpad scrolls over the widget.
    var onScroll: ((CGFloat) -> Void)?

    override func scrollWheel(with event: NSEvent) {
        onScroll?(event.scrollingDeltaY)
    }

    /// Where the current left-button press started, until it either turns into a drag or ends.
    private var pressLocation: NSPoint?

    /// Which sides a press near the edge is resizing, with the frame and pointer (in screen coordinates) it started from.
    private var resizing: (edges: Edges, frame: NSRect, mouse: NSPoint)?

    /// A drag that is moving the window, with the window origin and pointer (in screen coordinates) it started from.
    private var moving: (origin: NSPoint, mouse: NSPoint)?

    /// Whether the pointer is showing a resize cursor that we set.
    private var showingResizeCursor = false

    /// The sides of the window a press or the pointer is near.
    struct Edges: OptionSet {
        let rawValue: Int
        static let left = Edges(rawValue: 1)
        static let right = Edges(rawValue: 2)
        static let bottom = Edges(rawValue: 4)
        static let top = Edges(rawValue: 8)
    }

    /// How far in from each side a press resizes instead of moving the window: wide enough to find without hunting
    /// for it. Corners get a larger band, so they are easy to catch.
    private static let edgeBand: CGFloat = 10
    private static let cornerBand: CGFloat = 22

    /// The visible close button in the top-left corner: its centre, measured from that corner, and a radius a little
    /// larger than the drawn circle (see `WidgetView.closeButton`). It overlaps the edge band, and a press on it must
    /// always reach the button. Only the circle is kept out: the rest of the corner still resizes.
    private static let closeButtonCentre = CGPoint(x: 15, y: 14)
    private static let closeButtonRadius: CGFloat = 8.5

    /// The sides near a point in window coordinates; empty in the middle of the widget.
    func edges(at point: NSPoint) -> Edges {
        let size = frame.size
        let fromCloseButton = hypot(point.x - Self.closeButtonCentre.x, (size.height - point.y) - Self.closeButtonCentre.y)
        if fromCloseButton <= Self.closeButtonRadius { return [] }

        var near: Edges = []
        if point.x <= Self.edgeBand { near.insert(.left) }
        if point.x >= size.width - Self.edgeBand { near.insert(.right) }
        if point.y <= Self.edgeBand { near.insert(.bottom) }
        if point.y >= size.height - Self.edgeBand { near.insert(.top) }

        // Close to a corner on one side: take the other side too, so a corner resizes both ways.
        let nearLeftOrRight = point.x <= Self.cornerBand || point.x >= size.width - Self.cornerBand
        let nearBottomOrTop = point.y <= Self.cornerBand || point.y >= size.height - Self.cornerBand
        if !near.isEmpty && nearLeftOrRight && nearBottomOrTop {
            near.insert(point.x <= Self.cornerBand ? .left : .right)
            near.insert(point.y <= Self.cornerBand ? .bottom : .top)
        }
        return near
    }

    /// The new frame for a resize from `start` with the pointer moved by `delta`, kept within the minimum and maximum
    /// size. The opposite sides stay where they were.
    static func resized(_ start: NSRect, edges: Edges, by delta: NSPoint, min: NSSize, max: NSSize) -> NSRect {
        var width = start.width
        var height = start.height
        if edges.contains(.right) { width += delta.x }
        if edges.contains(.left) { width -= delta.x }
        if edges.contains(.top) { height += delta.y }
        if edges.contains(.bottom) { height -= delta.y }
        width = Swift.min(Swift.max(width, min.width), max.width)
        height = Swift.min(Swift.max(height, min.height), max.height)

        let x = edges.contains(.left) ? start.maxX - width : start.minX
        let y = edges.contains(.bottom) ? start.maxY - height : start.minY
        return NSRect(x: x, y: y, width: width, height: height).integral
    }

    private static func cursor(for edges: Edges) -> NSCursor {
        if #available(macOS 15.0, *) {
            let position: NSCursor.FrameResizePosition
            switch (edges.contains(.left), edges.contains(.right), edges.contains(.bottom), edges.contains(.top)) {
            case (true, _, true, _): position = .bottomLeft
            case (true, _, _, true): position = .topLeft
            case (_, true, true, _): position = .bottomRight
            case (_, true, _, true): position = .topRight
            case (true, _, _, _): position = .left
            case (_, true, _, _): position = .right
            case (_, _, true, _): position = .bottom
            default: position = .top
            }
            return .frameResize(position: position, directions: .all)
        }
        return edges.isDisjoint(with: [.left, .right]) ? .resizeUpDown : .resizeLeftRight
    }

    /// Moves the window when the mouse is dragged anywhere on it, and resizes it when the drag starts at an edge.
    ///
    /// Both are done here, following the pointer, rather than left to the system. `isMovableByWindowBackground` stopped
    /// working on macOS 27 (the SwiftUI content claims every press, so AppKit never sees any of it as background),
    /// `performDrag` was ignored at times, and the system's own edge resizing of a borderless window only caught some
    /// sides. A press that does not move still reaches the content, so clicks, double-clicks and the context menu
    /// behave as before.
    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            let near = edges(at: event.locationInWindow)
            if !near.isEmpty {
                resizing = (near, frame, NSEvent.mouseLocation)
                return // an edge press is ours alone: the content must not see it as a click
            }
            pressLocation = event.locationInWindow
        case .leftMouseDragged:
            if let resize = resizing {
                let mouse = NSEvent.mouseLocation
                let delta = NSPoint(x: mouse.x - resize.mouse.x, y: mouse.y - resize.mouse.y)
                setFrame(Self.resized(resize.frame, edges: resize.edges, by: delta, min: minSize, max: maxSize), display: true)
                return
            }
            if moving == nil, let start = pressLocation,
               hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) >= 3 {
                // Measured from the press, so the first few points of movement are not lost.
                let mouse = NSEvent.mouseLocation
                let moved = NSPoint(x: event.locationInWindow.x - start.x, y: event.locationInWindow.y - start.y)
                moving = (frame.origin, NSPoint(x: mouse.x - moved.x, y: mouse.y - moved.y))
            }
            if let move = moving {
                let mouse = NSEvent.mouseLocation
                setFrameOrigin(NSPoint(x: move.origin.x + mouse.x - move.mouse.x, y: move.origin.y + mouse.y - move.mouse.y))
                return
            }
        case .leftMouseUp:
            pressLocation = nil
            moving = nil // the release still goes to the content, so nothing there is left half-pressed
            if resizing != nil {
                resizing = nil
                return
            }
        case .mouseMoved, .mouseEntered, .mouseExited, .cursorUpdate:
            super.sendEvent(event)
            // After the content has set its own cursor, so the resize arrows win near an edge.
            updateResizeCursor(at: event.locationInWindow)
            return
        default:
            break
        }
        super.sendEvent(event)
    }

    private func updateResizeCursor(at point: NSPoint) {
        guard resizing == nil else { return }
        let near = edges(at: point)
        if !near.isEmpty {
            Self.cursor(for: near).set()
            showingResizeCursor = true
        } else if showingResizeCursor {
            NSCursor.arrow.set()
            showingResizeCursor = false
        }
    }

    // A key window receives mouse-moved events, which the graph's hover readout needs.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    private static let cornerRadius: CGFloat = 16

    /// A blur that follows the card's rounded shape.
    ///
    /// A blur behind the window is drawn by the window server, so a layer corner radius does not clip it: the
    /// square blur and the square shadow would show around the rounded card. A stretchable mask image is the
    /// supported way to round it, and the shadow is recomputed whenever the layout changes so it follows the mask.
    private final class RoundedBlurView: NSVisualEffectView {
        override func layout() {
            super.layout()
            window?.invalidateShadow()
        }
    }

    private static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    /// Native blur behind the SwiftUI content, rounded to match the card shape.
    static func makeContent(rootView: some View) -> NSView {
        let container = NSView()
        let effect = RoundedBlurView()
        effect.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(effect)
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.maskImage = roundedMask(radius: cornerRadius)

        let hosting = NSHostingView(rootView: rootView)
        hosting.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(hosting)
        NSLayoutConstraint.activate([
            effect.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            effect.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            effect.topAnchor.constraint(equalTo: container.topAnchor),
            effect.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            hosting.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: container.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        return container
    }

    /// Shows or hides the blurred card behind the content, and the window shadow. With no card at all the shadow is
    /// turned off too: it would outline the text.
    func setCardVisible(_ visible: Bool, shadow: Bool) {
        contentView?.subviews.compactMap { $0 as? NSVisualEffectView }.forEach { $0.isHidden = !visible }
        hasShadow = shadow
        invalidateShadow()
    }
}
