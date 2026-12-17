import CoreMotion
import Foundation

/// Reads the phone's acceleration 100 times a second and turns it into earth axes (up, north, east), so the
/// result does not depend on how the phone lies. CoreMotion's userAcceleration has gravity removed and is in g.
/// The attitude's rotation matrix turns earth (reference) axes into phone axes, so its transpose turns the phone's
/// reading into earth axes. With the xMagneticNorthZVertical frame, x points to magnetic north, z up and y west.
final class MotionSource {
    private let manager = CMMotionManager()
    private let queue = OperationQueue()
    static let sampleRate = 100.0

    var isAvailable: Bool { manager.isDeviceMotionAvailable }

    func start(_ onSample: @escaping (_ up: Double, _ north: Double, _ east: Double) -> Void) {
        guard manager.isDeviceMotionAvailable else { return }
        queue.maxConcurrentOperationCount = 1
        manager.deviceMotionUpdateInterval = 1 / Self.sampleRate
        manager.startDeviceMotionUpdates(using: .xMagneticNorthZVertical, to: queue) { motion, _ in
            guard let m = motion else { return }
            let g = 9.80665
            let a = m.userAcceleration, r = m.attitude.rotationMatrix
            let north = (a.x * r.m11 + a.y * r.m21 + a.z * r.m31) * g
            let west = (a.x * r.m12 + a.y * r.m22 + a.z * r.m32) * g
            let up = (a.x * r.m13 + a.y * r.m23 + a.z * r.m33) * g
            onSample(up, north, -west)
        }
    }

    func stop() { manager.stopDeviceMotionUpdates() }
}
