import CMData
import CryptoKit
import Foundation

/// Creator's v1 companion stores one five-byte record per pose frame.
struct CoMotionFaceTrack: Decodable, Sendable
{
    private let version: Int
    private let captureID: UUID
    private let generation: UUID
    private let archiveDigest: Data
    private let samples: Data
    private let trackedFrameCount: Int
    private let pairedFrameCount: Int

    init(
        file: URL,
        size: Int,
        poses: Data,
        metadata: CoMotionArchiveMetadata,
        count: Int,
        peopleCount: (Int) throws -> Int
    ) throws
    {
        let invalid = CoMotionArchiveReaderError.invalidHeader("face-track.plist does not match this recording.")
        guard size <= count * 5 + 4096 else { throw invalid }
        self = try PropertyListDecoder().decode(Self.self, from: Data(contentsOf: file))
        guard version == 1, captureID == metadata.videoSourceID, generation == metadata.encodedArtifactGeneration,
              samples.count == count * 5, archiveDigest == Data(SHA256.hash(data: poses)) else { throw invalid }
        var tracked = 0
        var paired = 0
        for frame in 0..<count
        {
            let offset = frame * 5
            let flags = samples[offset]
            let detection = Int(samples[offset + 4])
            guard flags < 16 else { throw invalid }
            if detection > 0, detection > (try peopleCount(frame)) { throw invalid }
            if flags > 8
            {
                tracked += 1
                if detection > 0 { paired += 1 }
            }
        }
        guard tracked == trackedFrameCount, paired == pairedFrameCount else { throw invalid }
    }

    func sample(_ frame: Int) -> (person: Int, weights: SIMD3<Float>)?
    {
        let offset = frame * 5
        let detection = Int(samples[offset + 4])
        guard detection > 0 else { return nil }
        // Creator includes held/releasing weights even between fresh measurements.
        let weights = SIMD3(Float(samples[offset + 1]), Float(samples[offset + 2]), Float(samples[offset + 3])) / 255
        return (detection - 1, weights)
    }
}
