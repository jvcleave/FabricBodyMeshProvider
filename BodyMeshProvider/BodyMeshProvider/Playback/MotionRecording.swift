import BodyMeshProviderCore
import Foundation

enum MotionRecording
{
    case coMotion(CoMotionArchiveReader)
    case bvh(CreatorBVHMotion, header: CoMotionFramePayload.Values)

    init(url: URL) throws
    {
        if url.pathExtension.lowercased() == "bvh"
        {
            let motion = try BodyMeshProviderResources.waitForSource { try CreatorBVHMotion.open(url) }
            self = .bvh(motion, header: CreatorBVHFrame.header(motion))
        }
        else
        {
            self = .coMotion(try BodyMeshProviderResources.motionArchive(url, includeTracks: true, includeFace: true))
        }
    }

    var sourceSize: SIMD2<Float>?
    {
        if case let .coMotion(archive) = self { return archive.metadata.sourceSize }
        return nil
    }

    func frameIndex(time: TimeInterval, loop: Bool) -> Int
    {
        switch self
        {
            case let .coMotion(archive): return archive.frameIndex(time: time, loop: loop)
            case let .bvh(motion, _):
                return CoMotionArchiveReader.frameIndex(time: time, loop: loop, frameRate: motion.frameRate, frameCount: motion.frameCount)
        }
    }

    func values(frameIndex: Int) throws -> CoMotionFramePayload.Values
    {
        switch self
        {
            case let .coMotion(archive): return try CoMotionFramePayload(frameIndex: frameIndex, archive: archive).values
            case let .bvh(motion, header):
                return try CreatorBVHFrame.encode(sample: motion.sample(frameIndex), index: frameIndex, header: header)
        }
    }
}
