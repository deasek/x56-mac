import Foundation
import IOKit.hid
import X56Core
import os

nonisolated let log = Logger(subsystem: "pl.upcode.x56", category: "system")

/// Reads both halves of the X-56 and sets their colour. The devices are shared, never seized: a game may read them at the same time.
public final class Sticks {
    public private(set) var state: ControlState = [:]
    public private(set) var connected: Set<Device> = []
    /// A new report came, or a device went away.
    public var onChange: () -> Void = {}
    /// A device was plugged in and its lights can be set.
    public var onLightsReady: (Device) -> Void = { _ in }

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private var ports: [Port] = []
    private let lightQueue = DispatchQueue(label: "x56 lights")

    /// Each half shows itself twice: once with its controls, once with its settings.
    private final class Port {
        let hid: IOHIDDevice
        let device: Device
        let isControls: Bool
        unowned let owner: Sticks
        static let size = 64
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: size)
        init(hid: IOHIDDevice, device: Device, isControls: Bool, owner: Sticks) {
            (self.hid, self.device, self.isControls, self.owner) = (hid, device, isControls, owner)
        }
        // `buffer` lives as long as the program: IOKit may still write into it while a device goes away, and that is 64 bytes per plugging in.
    }

    public init() {}

    public func start() {
        let matching = Device.allCases.map { [kIOHIDVendorIDKey: Device.vendorID, kIOHIDProductIDKey: $0.productID] }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matching as CFArray)
        let me = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, Self.came, me)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, Self.went, me)
        // Common modes: keys keep working while a menu is open.
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }

    // The callbacks come on the main run loop, where they were scheduled.
    private nonisolated static let came: IOHIDDeviceCallback = { me, _, _, hid in
        nonisolated(unsafe) let (me, hid) = (me, hid)
        MainActor.assumeIsolated { Unmanaged<Sticks>.fromOpaque(me!).takeUnretainedValue().add(hid) }
    }
    private nonisolated static let went: IOHIDDeviceCallback = { me, _, _, hid in
        nonisolated(unsafe) let (me, hid) = (me, hid)
        MainActor.assumeIsolated { Unmanaged<Sticks>.fromOpaque(me!).takeUnretainedValue().remove(hid) }
    }
    private nonisolated static let report: IOHIDReportCallback = { port, _, _, _, _, bytes, count in
        nonisolated(unsafe) let (port, bytes) = (port, bytes)
        MainActor.assumeIsolated {
            let port = Unmanaged<Port>.fromOpaque(port!).takeUnretainedValue()
            port.owner.read(port.device, Array(UnsafeBufferPointer(start: bytes, count: count)))
        }
    }

    private func add(_ hid: IOHIDDevice) {
        func number(_ key: String) -> Int { IOHIDDeviceGetProperty(hid, key as CFString) as? Int ?? 0 }
        guard let device = Device(vendorID: number(kIOHIDVendorIDKey), productID: number(kIOHIDProductIDKey)) else { return }
        let isControls = number(kIOHIDPrimaryUsagePageKey) == kHIDPage_GenericDesktop
        guard isControls || number(kIOHIDMaxFeatureReportSizeKey) >= 64 else { return }
        let result = IOHIDDeviceOpen(hid, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else {
            log.error("Cannot open the \(device.rawValue, privacy: .public): \(String(result, radix: 16), privacy: .public)")
            return
        }
        let port = Port(hid: hid, device: device, isControls: isControls, owner: self)
        ports.append(port)
        if isControls {
            IOHIDDeviceRegisterInputReportCallback(hid, port.buffer, Port.size, Self.report, Unmanaged.passUnretained(port).toOpaque())
            connected.insert(device)
            onChange()
        } else { onLightsReady(device) }
    }

    private func remove(_ hid: IOHIDDevice) {
        guard let n = ports.firstIndex(where: { CFEqual($0.hid, hid) }) else { return }
        let port = ports.remove(at: n)
        IOHIDDeviceRegisterInputReportCallback(hid, port.buffer, Port.size, nil, nil)
        IOHIDDeviceClose(hid, IOOptionBits(kIOHIDOptionsTypeNone))
        guard port.isControls else { return }
        connected.remove(port.device)
        state = state.filter { Control.byID[$0.key]?.device != port.device }
        onChange()
    }

    private func read(_ device: Device, _ bytes: [UInt8]) {
        guard let new = ReportDecoder.decode(device, bytes) else { return }
        state.merge(new) { $1 }
        onChange()
    }

    /// Shows a colour until the device is unplugged. Nothing is saved in the device. See `LightColour.report` for what must never be sent.
    public func setLight(_ colour: LightColour, on device: Device) {
        guard let port = ports.first(where: { $0.device == device && !$0.isControls }) else { return }
        nonisolated(unsafe) let hid = port.hid
        lightQueue.async {
            let bytes = colour.report
            let result = IOHIDDeviceSetReport(hid, kIOHIDReportTypeFeature, CFIndex(LightColour.reportID), bytes, bytes.count)
            if result != kIOReturnSuccess { log.error("The \(device.rawValue, privacy: .public) did not take its colour: \(String(result, radix: 16), privacy: .public)") }
        }
    }
    /// Waits until the last colour has gone out.
    public func finishLights() { lightQueue.sync {} }
}
