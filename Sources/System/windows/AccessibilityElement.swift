import ApplicationServices

/// A typed view of one Accessibility element.
@MainActor
public struct AccessibilityElement {
    public let raw: AXUIElement

    public init(_ raw: AXUIElement) {
        self.raw = raw
    }

    public static func app(_ pid: pid_t) -> AccessibilityElement {
        AccessibilityElement(AXUIElementCreateApplication(pid))
    }

    public static func at(_ point: CGPoint) -> AccessibilityElement? {
        var hit: AXUIElement?
        AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &hit)
        return hit.map(AccessibilityElement.init)
    }

    public var role: String? { value(kAXRoleAttribute) }
    public var subrole: String? { value(kAXSubroleAttribute) }
    public var parent: AccessibilityElement? { element(kAXParentAttribute) }
    public var children: [AccessibilityElement] { elements(kAXChildrenAttribute) }

    public var pid: pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(raw, &pid) == .success ? pid : nil
    }

    public var frame: CGRect? {
        var origin = CGPoint.zero, size = CGSize.zero
        guard let position: AXValue = value(kAXPositionAttribute), let extent: AXValue = value(kAXSizeAttribute),
              AXValueGetValue(position, .cgPoint, &origin), AXValueGetValue(extent, .cgSize, &size)
        else { return nil }
        return CGRect(origin: origin, size: size)
    }

    public func value<Value>(_ attribute: String) -> Value? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(raw, attribute as CFString, &result) == .success else { return nil }
        return result as? Value
    }

    public func element(_ attribute: String) -> AccessibilityElement? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(raw, attribute as CFString, &result) == .success,
              let result, CFGetTypeID(result) == AXUIElementGetTypeID() else { return nil }
        return AccessibilityElement(unsafeDowncast(result, to: AXUIElement.self))
    }

    public func elements(_ attribute: String) -> [AccessibilityElement] {
        let raw: [AXUIElement]? = value(attribute)
        return (raw ?? []).map(AccessibilityElement.init)
    }

    public func isSettable(_ attribute: String) -> Bool {
        var settable: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(raw, attribute as CFString, &settable) == .success && settable.boolValue
    }

    @discardableResult
    public func set(_ attribute: String, to value: CFTypeRef) -> Bool {
        AXUIElementSetAttributeValue(raw, attribute as CFString, value) == .success
    }

    @discardableResult
    public func set(position: CGPoint) -> Bool {
        var position = position
        return AXValueCreate(.cgPoint, &position).map { set(kAXPositionAttribute, to: $0) } ?? false
    }

    @discardableResult
    public func set(size: CGSize) -> Bool {
        var size = size
        return AXValueCreate(.cgSize, &size).map { set(kAXSizeAttribute, to: $0) } ?? false
    }
}
