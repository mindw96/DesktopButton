import Combine
import Foundation

@MainActor
final class PopoverSize: ObservableObject {
    static let defaultSize = CGSize(width: 340, height: 440)
    static let minimumSize = CGSize(width: 300, height: 260)
    static let maximumSize = CGSize(width: 960, height: 900)

    @Published private(set) var size: CGSize
    @Published private(set) var resizesFromLeadingEdge = true
    private var preferredSize: CGSize
    private var availableSize: CGSize
    private var drag: (point: CGPoint, size: CGSize, leading: Bool)?
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        availableSize = Self.maximumSize
        let width = defaults.object(forKey: "popoverWidth") as? Double ?? Self.defaultSize.width
        let height = defaults.object(forKey: "popoverHeight") as? Double ?? Self.defaultSize.height
        let restored = Self.clamped(CGSize(width: width, height: height), available: Self.maximumSize)
        preferredSize = restored
        size = restored
    }

    func fit(in available: CGSize, fromLeadingEdge: Bool) {
        availableSize = available
        resizesFromLeadingEdge = fromLeadingEdge
        let fitted = Self.clamped(preferredSize, available: available)
        if size != fitted { size = fitted }
    }

    func resize(to proposed: CGSize) {
        let next = Self.clamped(proposed, available: availableSize)
        if next != size { size = next }
    }

    func beginDrag(at point: CGPoint) {
        drag = (point, size, resizesFromLeadingEdge)
    }

    func drag(to point: CGPoint) {
        guard let drag else { return }
        resize(to: Self.draggedSize(from: drag.size, start: drag.point, current: point,
                                    fromLeadingEdge: drag.leading))
    }

    @discardableResult
    func finishDrag(commit: Bool) -> Bool {
        guard drag != nil else { return false }
        drag = nil
        if commit { save() } else { resize(to: preferredSize) }
        return true
    }

    func save() {
        // Compare with the fitted preference, so a round trip on a small screen preserves each axis.
        let original = Self.clamped(preferredSize, available: availableSize)
        guard size != original else { return }
        if size.width != original.width { preferredSize.width = size.width }
        if size.height != original.height { preferredSize.height = size.height }
        defaults.set(preferredSize.width, forKey: "popoverWidth")
        defaults.set(preferredSize.height, forKey: "popoverHeight")
    }

    static func draggedSize(from size: CGSize, start: CGPoint, current: CGPoint, fromLeadingEdge: Bool) -> CGSize {
        CGSize(width: size.width + (current.x - start.x) * (fromLeadingEdge ? -1 : 1),
               height: size.height - (current.y - start.y))
    }

    static func clamped(_ proposed: CGSize, available: CGSize) -> CGSize {
        func dimension(_ value: CGFloat, available: CGFloat, minimum: CGFloat,
                       maximum: CGFloat, fallback: CGFloat) -> CGFloat {
            let upper = max(1, min(available.isFinite ? available : maximum, maximum))
            return min(max(value.isFinite ? value : fallback, min(minimum, upper)), upper)
        }
        return CGSize(
            width: dimension(proposed.width, available: available.width, minimum: minimumSize.width,
                             maximum: maximumSize.width, fallback: defaultSize.width),
            height: dimension(proposed.height, available: available.height, minimum: minimumSize.height,
                              maximum: maximumSize.height, fallback: defaultSize.height)
        )
    }
}
