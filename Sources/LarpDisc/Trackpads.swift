import Foundation

/// Raw multitouch from every connected trackpad, through Apple's private
/// MultitouchSupport framework. Undocumented, so macOS updates may break it.
struct Finger { var id: Int32; var x: Float; var y: Float }   // 0...1, y points up

final class Pad {
    let ref: UnsafeMutableRawPointer
    let builtIn: Bool
    let width: Float, height: Float   // millimetres
    init(ref: UnsafeMutableRawPointer, builtIn: Bool, width: Float, height: Float) {
        self.ref = ref; self.builtIn = builtIn; self.width = width; self.height = height
    }
}

private typealias Ref = UnsafeMutableRawPointer
private typealias FrameCallback = @convention(c) (Ref?, Ref?, Int32, Double, Int32) -> Int32

private enum MT {
    static let lib = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
    static func sym<T>(_ name: String, _ type: T.Type) -> T? {
        guard let lib, let p = dlsym(lib, name) else { return nil }
        return unsafeBitCast(p, to: type)
    }
    static let list = sym("MTDeviceCreateList", (@convention(c) () -> Unmanaged<CFArray>?).self)
    static let register = sym("MTRegisterContactFrameCallback", (@convention(c) (Ref, FrameCallback) -> Void).self)
    static let unregister = sym("MTUnregisterContactFrameCallback", (@convention(c) (Ref, FrameCallback) -> Void).self)
    static let start = sym("MTDeviceStart", (@convention(c) (Ref, Int32) -> Int32).self)
    static let stop = sym("MTDeviceStop", (@convention(c) (Ref) -> Int32).self)
    static let builtIn = sym("MTDeviceIsBuiltIn", (@convention(c) (Ref) -> Bool).self)
    static let size = sym("MTDeviceGetSensorSurfaceDimensions",
        (@convention(c) (Ref, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32).self)
}

private let frameCallback: FrameCallback = { device, touches, count, _, _ in
    guard let device else { return 0 }
    var fingers: [Finger] = []
    if let touches {
        for i in 0..<Int(count) {
            let t = touches + i * 96                       // sizeof(MTTouch)
            let state = t.load(fromByteOffset: 20, as: UInt32.self)
            guard state == 3 || state == 4 else { continue } // making contact / touching
            fingers.append(Finger(id: t.load(fromByteOffset: 16, as: Int32.self),
                                  x: t.load(fromByteOffset: 32, as: Float.self),
                                  y: t.load(fromByteOffset: 36, as: Float.self)))
        }
    }
    Trackpads.shared.frame(device, fingers)
    return 0
}

final class Trackpads {
    static let shared = Trackpads()
    /// Called on the multitouch thread.
    var onFrame: ((Pad, [Finger]) -> Void)?
    private let lock = NSLock()
    private var active: [Pad] = []
    private var keepAlive: CFArray?

    var pads: [Pad] { lock.withLock { active } }

    fileprivate func frame(_ ref: UnsafeMutableRawPointer, _ fingers: [Finger]) {
        guard let pad = pads.first(where: { $0.ref == ref }) else { return }
        onFrame?(pad, fingers)
    }

    private func scan() -> ([Pad], CFArray?) {
        guard let array = MT.list?()?.takeRetainedValue() else { return ([], nil) }
        var found: [Pad] = []
        for i in 0..<CFArrayGetCount(array) {
            guard let p = CFArrayGetValueAtIndex(array, i) else { continue }
            let ref = UnsafeMutableRawPointer(mutating: p)
            var w: Int32 = 0, h: Int32 = 0
            _ = MT.size?(ref, &w, &h)
            // Leaves out Magic Mouse and Touch Bar, which show up in the same list.
            guard w > 8000, h > 4500 else { continue }
            found.append(Pad(ref: ref, builtIn: MT.builtIn?(ref) ?? false,
                             width: Float(w) / 100, height: Float(h) / 100))
        }
        return (Trackpads.choose(found), array)
    }

    /// Two external trackpads beat the built-in one. Otherwise built-in is deck A.
    static func choose(_ found: [Pad]) -> [Pad] {
        let external = found.filter { !$0.builtIn }
        return external.count >= 2 ? Array(external.prefix(2)) : found.filter(\.builtIn) + external
    }

    /// Picks up pads that were plugged in or removed. Returns true when the set changed.
    @discardableResult func refresh() -> Bool {
        let (found, array) = scan()
        let old = pads
        guard found.map(\.builtIn) != old.map(\.builtIn) else { return false }
        for p in old { MT.unregister?(p.ref, frameCallback); _ = MT.stop?(p.ref) }
        let previous = keepAlive
        lock.withLock { active = found }
        keepAlive = array
        _ = previous
        for p in found { MT.register?(p.ref, frameCallback); _ = MT.start?(p.ref, 0) }
        return true
    }
}
