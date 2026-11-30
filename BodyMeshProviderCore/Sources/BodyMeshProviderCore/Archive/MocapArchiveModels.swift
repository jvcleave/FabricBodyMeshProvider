import CMData
import Foundation

public enum MocapArchiveFormat
{
    public static let formatVersion: UInt32 = 2
    public static let rigFormatVersion = RigMotionArchiveCodec.version
    public static let meshSchemaVersion: UInt32 = 1
    public static let modelCompatibilityVersion: UInt32 = 2
    public static let smplCompatibilityVersion: UInt32 = 1
    /// Full v2 archives always declare the original eight-person capacity.
    public static let maximumPeoplePerFrame = 8
    public static let maximumRigPeoplePerFrame = CMData.CoMotionArchiveFormat.maximumPeoplePerFrame
    public static let maximumFrameCount = 10_000_000
    public static let maximumDimension = 16_384
    public static let maximumFrameRate: Float = 1_000
    public static let maximumArchiveByteCount = 16 * 1_024 * 1_024 * 1_024

    static let magic: UInt32 = 0x434D5343
    static let headerByteCount = 128
    static let frameRecordVersion: UInt32 = 1
    static let availableStatus: UInt32 = 0
    static let failedStatus: UInt32 = 1
    static let personRecordByteCount = (1 + MocapMeshParameters.totalFloatCount) * 4
}

public typealias MocapArchiveMetadata = CMData.CoMotionArchiveMetadata
public typealias MocapFrameFailureCode = CMData.CoMotionFrameFailureCode

extension CMData.CoMotionArchiveMetadata
{
    public var sourceSize: SIMD2<Float>
    {
        SIMD2(Float(encodedWidth), Float(encodedHeight))
    }
}

public struct MocapRigPerson: Sendable
{
    public let confidence: Float
    public let skinningTransforms: [Float]
    public let translation: SIMD3<Float>
    public let faceWeights: SIMD3<Float>?

    public init(confidence: Float, skinningTransforms: [Float], translation: SIMD3<Float>, faceWeights: SIMD3<Float>? = nil)
    {
        self.confidence = confidence
        self.skinningTransforms = skinningTransforms
        self.translation = translation
        self.faceWeights = faceWeights
    }
}

public struct MocapFramePerson: Equatable, Sendable
{
    public let confidence: Float
    public let meshParameters: MocapMeshParameters

    public init(confidence: Float, meshParameters: MocapMeshParameters)
    {
        self.confidence = confidence
        self.meshParameters = meshParameters
    }

    public var rigPerson: MocapRigPerson
    {
        let translation = meshParameters.translation
        return MocapRigPerson(
            confidence: confidence,
            skinningTransforms: meshParameters.skinningTransforms,
            translation: SIMD3(translation[0], translation[1], translation[2])
        )
    }
}

public enum MocapFrameStatus: Equatable, Sendable
{
    case available([MocapFramePerson])
    case failed(MocapFrameFailureCode)
}

public struct MocapFrame: Equatable, Sendable
{
    public let videoFrameOrdinal: Int
    public let sourceFrameIndex: Int
    public let status: MocapFrameStatus

    public init(
        videoFrameOrdinal: Int,
        sourceFrameIndex: Int,
        status: MocapFrameStatus
    )
    {
        self.videoFrameOrdinal = videoFrameOrdinal
        self.sourceFrameIndex = sourceFrameIndex
        self.status = status
    }
}
