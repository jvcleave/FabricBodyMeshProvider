import simd

public struct CreatorMotionBounds: Equatable, Sendable
{
    public var minimum = SIMD3<Float>(repeating: .infinity)
    public var maximum = SIMD3<Float>(repeating: -.infinity)

    public init() {}
    public init(minimum: SIMD3<Float>, maximum: SIMD3<Float>)
    {
        self.minimum = minimum
        self.maximum = maximum
    }

    public var isValid: Bool
    {
        all(minimum .<= maximum) && simd_length(maximum - minimum).isFinite
    }

    mutating func include(_ position: SIMD3<Float>)
    {
        minimum = simd_min(minimum, position)
        maximum = simd_max(maximum, position)
    }
}

public struct CreatorBVHJoint: Equatable, Sendable
{
    public let name: String
    public let parent: Int?
    public let hasPosition: Bool
    public let offset: SIMD3<Float>
    public var travel: CreatorMotionBounds
    public var tracked: CreatorMotionBounds

    public init(name: String, parent: Int?, hasPosition: Bool, offset: SIMD3<Float>,
                travel: CreatorMotionBounds = .init(), tracked: CreatorMotionBounds = .init())
    {
        self.name = name
        self.parent = parent
        self.hasPosition = hasPosition
        self.offset = offset
        self.travel = travel
        self.tracked = tracked
    }
}

public struct CreatorBVHSample: Sendable
{
    public let positions: [SIMD3<Float>]
    public let rotations: [simd_quatf]
    public let anchor: SIMD3<Float>

    public init(positions: [SIMD3<Float>], rotations: [simd_quatf], anchor: SIMD3<Float>)
    {
        self.positions = positions
        self.rotations = rotations
        self.anchor = anchor
    }
}
