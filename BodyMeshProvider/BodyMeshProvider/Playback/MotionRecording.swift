import BodyMeshProviderCore
import Foundation

enum MotionRecording
{
    case archive(MocapArchiveReader)
    case bvh(CreatorBVHMotion, header: MocapFramePayload.Values)

    init(url: URL) throws
    {
        if url.pathExtension.lowercased() == "bvh"
        {
            let motion = try BodyMeshProviderResources.waitForSource { try CreatorBVHMotion.open(url) }
            self = .bvh(motion, header: CreatorBVHFrame.header(motion))
        }
        else
        {
            self = .archive(try BodyMeshProviderResources.motionArchive(url, includeTracks: true, includeFace: true))
        }
    }

    var sourceSize: SIMD2<Float>?
    {
        if case let .archive(archive) = self { return archive.metadata.sourceSize }
        return nil
    }

    func frameIndex(time: TimeInterval, loop: Bool) -> Int
    {
        switch self
        {
            case let .archive(archive): return archive.frameIndex(time: time, loop: loop)
            case let .bvh(motion, _):
                return MocapArchiveReader.frameIndex(time: time, loop: loop, frameRate: motion.frameRate, frameCount: motion.frameCount)
        }
    }

    func values(frameIndex: Int) throws -> MocapFramePayload.Values
    {
        switch self
        {
            case let .archive(archive): return try MocapFramePayload(frameIndex: frameIndex, archive: archive).values
            case let .bvh(motion, header):
                return try CreatorBVHFrame.encode(sample: motion.sample(frameIndex), index: frameIndex, header: header)
        }
    }
}
