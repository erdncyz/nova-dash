import Foundation

/// Size of one course tile in world points.
public let TILE: Double = 48
/// Fixed simulation step. Physics always advances in these units, whatever the frame rate.
public let STEP: Double = 1.0 / 120.0

public enum Phys {
    public static let runSpeed = 340.0
    public static let accelGround = 3200.0
    public static let accelAir = 2200.0
    public static let gravity = 1850.0
    public static let lowGravityFactor = 0.42
    public static let jumpVel = 740.0
    public static let wallJumpVel = 700.0
    public static let wallSlideMax = 170.0
    public static let glideMax = 230.0
    public static let maxFall = 1100.0
    public static let coyote = 0.09
    public static let jumpBuffer = 0.13
    public static let boostPadTime = 1.0
    public static let boostPadMult = 1.45
    public static let cometTime = 2.5
    public static let cometMult = 1.6
    public static let stunTime = 1.3
    public static let bombRadius = 520.0
    public static let iceRadius = 440.0
    public static let iceTime = 2.6
    public static let timeFreezeTime = 2.2
    public static let shieldTime = 8.0
    public static let respawnDelay = 0.5
    public static let bodyW = 30.0
    public static let bodyH = 40.0
    public static let bounceVel = 1020.0
    public static let slowMul = 0.55
    public static let waterGravity = 0.28
    public static let waterMaxFall = 230.0
    public static let swimVel = 470.0
    public static let swimCd = 0.22
    public static let waterSpeed = 0.82
    public static let windUpMax = 620.0
}

/// Small deterministic generator, so courses are identical on every device.
public struct RNG {
    private var state: UInt32
    public init(_ seed: Int) { state = UInt32(truncatingIfNeeded: seed) }
    public mutating func next() -> Double {
        state = state &* 1_664_525 &+ 1_013_904_223
        return Double(state) / 4_294_967_296
    }
    /// Uniform integer in `a...b`.
    public mutating func int(_ a: Int, _ b: Int) -> Int { a + Int(floor(next() * Double(b - a + 1))) }
}
