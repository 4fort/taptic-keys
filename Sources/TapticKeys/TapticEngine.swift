import Foundation
import Darwin

/// Direct, low-latency wrapper around macOS's private `MultitouchSupport.framework` actuator API.
/// Keeps an open `MTActuatorRef` so per-keystroke calls incur no allocation or lookup overhead.
final class TapticEngine {
    static let supportedActuationIDs: [Int32] = [1, 2, 3, 4, 5, 6, 15, 16]

    enum Profile: String, CaseIterable {
        case subtle = "Subtle Tactile"
        case crisp = "Crisp Click"
        case heavy = "Heavy Thock"
        case custom = "Custom"

        var keyDownID: Int32 {
            switch self {
            case .subtle: return 1
            case .crisp: return 3
            case .heavy: return 6
            case .custom: return 3
            }
        }

        var heavyKeyID: Int32 {
            switch self {
            case .subtle: return 2
            case .crisp: return 6
            case .heavy: return 16
            case .custom: return 6
            }
        }

        var keyUpID: Int32 {
            switch self {
            case .subtle: return 1
            case .crisp: return 1
            case .heavy: return 2
            case .custom: return 1
            }
        }
    }

    private typealias MTDeviceCreateListFn = @convention(c) () -> Unmanaged<CFArray>?
    private typealias MTDeviceCreateDefaultFn = @convention(c) () -> UnsafeMutableRawPointer?
    private typealias MTDeviceGetDeviceIDFn = @convention(c) (UnsafeMutableRawPointer, UnsafeMutablePointer<UInt64>) -> Int32
    private typealias MTActuatorCreateFromDeviceIDFn = @convention(c) (UInt64) -> UnsafeMutableRawPointer?
    private typealias MTActuatorOpenFn = @convention(c) (UnsafeMutableRawPointer) -> Int32
    private typealias MTActuatorCloseFn = @convention(c) (UnsafeMutableRawPointer) -> Int32
    private typealias MTActuatorActuateFn = @convention(c) (UnsafeMutableRawPointer, Int32, UInt32, Float, Float) -> Int32

    private let frameworkHandle: UnsafeMutableRawPointer?
    private let mtDeviceCreateList: MTDeviceCreateListFn?
    private let mtDeviceCreateDefault: MTDeviceCreateDefaultFn?
    private let mtDeviceGetDeviceID: MTDeviceGetDeviceIDFn?
    private let mtActuatorCreateFromDeviceID: MTActuatorCreateFromDeviceIDFn?
    private let mtActuatorOpen: MTActuatorOpenFn?
    private let mtActuatorClose: MTActuatorCloseFn?
    private let mtActuatorActuate: MTActuatorActuateFn?

    private var actuator: UnsafeMutableRawPointer?

    var isAvailable: Bool {
        actuator != nil
    }

    init() {
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        let handle = dlopen(path, RTLD_LAZY)
        self.frameworkHandle = handle

        func loadSymbol<T>(_ name: String) -> T? {
            guard let handle, let sym = dlsym(handle, name) else { return nil }
            return unsafeBitCast(sym, to: T.self)
        }

        self.mtDeviceCreateList = loadSymbol("MTDeviceCreateList")
        self.mtDeviceCreateDefault = loadSymbol("MTDeviceCreateDefault")
        self.mtDeviceGetDeviceID = loadSymbol("MTDeviceGetDeviceID")
        self.mtActuatorCreateFromDeviceID = loadSymbol("MTActuatorCreateFromDeviceID")
        self.mtActuatorOpen = loadSymbol("MTActuatorOpen")
        self.mtActuatorClose = loadSymbol("MTActuatorClose")
        self.mtActuatorActuate = loadSymbol("MTActuatorActuate")

        openActuator()
    }

    deinit {
        closeActuator()
        if let frameworkHandle {
            dlclose(frameworkHandle)
        }
    }

    @discardableResult
    func openActuator() -> Bool {
        closeActuator()

        guard
            let mtDeviceGetDeviceID,
            let mtActuatorCreateFromDeviceID,
            let mtActuatorOpen
        else {
            return false
        }

        if let devicesRef = mtDeviceCreateList?()?.takeRetainedValue() {
            let count = CFArrayGetCount(devicesRef)
            for idx in 0..<count {
                guard let rawDevice = CFArrayGetValueAtIndex(devicesRef, idx) else { continue }
                let device = UnsafeMutableRawPointer(mutating: rawDevice)
                var deviceID: UInt64 = 0
                if mtDeviceGetDeviceID(device, &deviceID) == 0,
                   let created = mtActuatorCreateFromDeviceID(deviceID),
                   mtActuatorOpen(created) == 0 {
                    actuator = created
                    return true
                }
            }
        }

        if let defaultDevice = mtDeviceCreateDefault?() {
            var deviceID: UInt64 = 0
            if mtDeviceGetDeviceID(defaultDevice, &deviceID) == 0,
               let created = mtActuatorCreateFromDeviceID(deviceID),
               mtActuatorOpen(created) == 0 {
                actuator = created
                return true
            }
        }

        return false
    }

    func closeActuator() {
        guard let actuator else { return }
        _ = mtActuatorClose?(actuator)
        Unmanaged<AnyObject>.fromOpaque(actuator).release()
        self.actuator = nil
    }

    @inline(__always)
    func trigger(actuationID: Int32) {
        guard let mtActuatorActuate else { return }

        if actuator == nil, !openActuator() {
            return
        }
        guard let actuator else { return }

        let status = mtActuatorActuate(actuator, actuationID, 0, 0.0, 0.0)
        if status != 0 {
            // Re-open once in case the trackpad device was re-enumerated after sleep.
            if openActuator(), let reopened = self.actuator {
                _ = mtActuatorActuate(reopened, actuationID, 0, 0.0, 0.0)
            }
        }
    }
}
