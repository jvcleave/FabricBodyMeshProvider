import BodyMeshProviderCore
import Foundation

/// A frame and its archive metadata, carried by Fabric's dictionary-of-float-arrays port.
struct CoMotionFramePayload
{
    typealias Values = [String: ContiguousArray<Float>]

    let frameIndex: Int
    let frameCount: Int
    let frameRate: Float
    let sourceSize: SIMD2<Float>?
    let bvh: CreatorBVHFrame?
    let people: [CoMotionRigPerson]
    let values: Values

    init(frameIndex: Int, archive: CoMotionArchiveReader) throws
    {
        self.frameIndex = frameIndex
        frameCount = archive.frameCount
        frameRate = archive.metadata.encodedFrameRate
        bvh = nil
        let size = archive.metadata.sourceSize
        sourceSize = size

        var fields: Values = [
            "frameIndex": [Float(frameIndex)],
            "frameCount": [Float(frameCount)],
            "frameRate": [frameRate],
            "sourceSize": [size.x, size.y],
        ]
        if archive.formatVersion == CoMotionArchiveFormat.rigFormatVersion
        {
            people = try archive.rigPeople(at: frameIndex)
            fields["formatVersion"] = [Float(CoMotionArchiveFormat.rigFormatVersion)]
            for (index, person) in people.enumerated()
            {
                if let weights = person.faceWeights
                {
                    fields["faceSample"] = [Float(index), weights.x, weights.y, weights.z]
                }
            }
            if let tracks = archive.tracks
            {
                fields["trackingVersion"] = [1]
                for (index, track) in tracks.frames[frameIndex].enumerated()
                {
                    // Dictionary keys retain all 64 ID bits on Fabric's float-array port.
                    fields["track:\(track.id)"] = [Float(index), track.matchedDetection ? 1 : 0]
                }
            }
        }
        else
        {
            let frame = try archive.frameAtIndex(frameIndex)
            let detections: [CoMotionFramePerson]
            if case let .available(framePeople) = frame.status { detections = framePeople }
            else { detections = [] }
            people = detections.map(\.rigPerson)
            // Keep the shape fields that existing v2 graphs receive.
            fields["betas"] = ContiguousArray(detections.lazy.flatMap(\.meshParameters.betas))
            fields["poseFeatures"] = ContiguousArray(detections.lazy.flatMap(\.meshParameters.poseFeature))
        }
        fields["confidence"] = ContiguousArray(people.map(\.confidence))
        fields["skinningTransforms"] = ContiguousArray(people.lazy.flatMap(\.skinningTransforms))
        fields["translations"] = ContiguousArray(people.lazy.flatMap { [$0.translation.x, $0.translation.y, $0.translation.z] })
        values = fields
    }

    init(values: Values) throws
    {
        if values["creatorBVHVersion"] != nil
        {
            guard values["faceSample"] == nil, values["trackingVersion"] == nil, let index = Self.scalar("frameIndex", in: values).flatMap(Int.init(exactly:)),
                  let count = Self.scalar("frameCount", in: values).flatMap(Int.init(exactly:)),
                  (1...240_000).contains(count), (0..<count).contains(index),
                  let rate = Self.scalar("frameRate", in: values), rate.isFinite, rate > 0
            else { throw BodyMeshProviderResourceError.invalidMotionFrame }
            bvh = try CreatorBVHFrame(values: values)
            frameIndex = index
            frameCount = count
            frameRate = rate
            sourceSize = nil
            people = []
            self.values = values
            return
        }
        bvh = nil
        guard let index = Self.scalar("frameIndex", in: values).flatMap({ Int(exactly: $0) }),
              let count = Self.scalar("frameCount", in: values).flatMap({ Int(exactly: $0) }),
              count <= CoMotionArchiveFormat.maximumFrameCount, index >= 0, index < count,
              let rate = Self.scalar("frameRate", in: values),
              rate.isFinite, rate > 0, rate <= CoMotionArchiveFormat.maximumFrameRate,
              let dimensions = values["sourceSize"], dimensions.count == 2,
              dimensions.allSatisfy({ dimension in
                  guard let size = Int(exactly: dimension) else { return false }
                  return size > 0 && size <= CoMotionArchiveFormat.maximumDimension
              }),
              let confidence = values["confidence"],
              confidence.count <= CoMotionArchiveFormat.maximumRigPeoplePerFrame,
              confidence.allSatisfy({ $0.isFinite && $0 >= 0 && $0 <= 1 }),
              let skinningTransforms = values["skinningTransforms"],
              skinningTransforms.count == confidence.count * CoMotionMeshParameters.skinningTransformCount,
              skinningTransforms.allSatisfy(\.isFinite),
              let translations = values["translations"],
              translations.count == confidence.count * CoMotionMeshParameters.translationCount,
              translations.allSatisfy(\.isFinite)
        else { throw BodyMeshProviderResourceError.invalidMotionFrame }

        if let version = values["formatVersion"]
        {
            guard version == [Float(CoMotionArchiveFormat.rigFormatVersion)],
                  values["betas"] == nil, values["poseFeatures"] == nil
            else { throw BodyMeshProviderResourceError.invalidMotionFrame }
        }
        else
        {
            guard confidence.count <= CoMotionArchiveFormat.maximumPeoplePerFrame,
                  let betas = values["betas"], betas.count == confidence.count * CoMotionMeshParameters.betaCount,
                  betas.allSatisfy(\.isFinite),
                  let poseFeatures = values["poseFeatures"], poseFeatures.count == confidence.count * CoMotionMeshParameters.poseFeatureCount,
                  poseFeatures.allSatisfy(\.isFinite)
            else { throw BodyMeshProviderResourceError.invalidMotionFrame }
        }

        if let tracking = values["trackingVersion"]
        {
            guard tracking == [1], values["formatVersion"] != nil else { throw BodyMeshProviderResourceError.invalidMotionFrame }
            var indices = Set<Int>()
            for (key, entry) in values where key.hasPrefix("track:")
            {
                guard let id = UInt64(key.dropFirst(6)), key == "track:\(id)", entry.count == 2,
                      let index = Int(exactly: entry[0]), confidence.indices.contains(index),
                      entry[1] == 0 || entry[1] == 1, indices.insert(index).inserted
                else { throw BodyMeshProviderResourceError.invalidMotionFrame }
            }
            guard indices.count == confidence.count else { throw BodyMeshProviderResourceError.invalidMotionFrame }
        }

        let face = try Self.faceSample(values)
        frameIndex = index
        frameCount = count
        frameRate = rate
        sourceSize = SIMD2(dimensions[0], dimensions[1])
        people = confidence.enumerated().map { personIndex, confidence in
            let translationOffset = personIndex * CoMotionMeshParameters.translationCount
            return CoMotionRigPerson(
                confidence: confidence,
                skinningTransforms: Self.personValues(skinningTransforms, count: CoMotionMeshParameters.skinningTransformCount, index: personIndex),
                translation: SIMD3(translations[translationOffset], translations[translationOffset + 1], translations[translationOffset + 2]),
                faceWeights: personIndex == face?.person ? face?.weights : nil
            )
        }
        self.values = values
    }

    static func faceSample(_ values: Values) throws -> (person: Int, weights: SIMD3<Float>)?
    {
        guard let sample = values["faceSample"] else { return nil }
        guard values["formatVersion"] == [3], values["creatorBVHVersion"] == nil,
              sample.count == 4, let person = Int(exactly: sample[0]),
              values["confidence"]?.indices.contains(person) == true,
              sample.dropFirst().allSatisfy({ (0...1).contains($0) })
        else { throw BodyMeshProviderResourceError.invalidMotionFrame }
        return (person, SIMD3(sample[1], sample[2], sample[3]))
    }

    func people(forTrackID text: String) throws -> [CoMotionRigPerson]
    {
        guard let id = UInt64(text) else { throw BodyMeshProviderResourceError.invalidTrackID }
        guard values["trackingVersion"] == [1] else
        {
            throw BodyMeshProviderResourceError.missingTracks
        }
        guard let entry = values["track:\(id)"] else { return [] }
        return [people[Int(entry[0])]]
    }

    private static func scalar(_ name: String, in values: Values) -> Float?
    {
        guard let field = values[name], field.count == 1 else { return nil }
        return field[0]
    }

    private static func personValues(_ values: ContiguousArray<Float>, count: Int, index: Int) -> [Float]
    {
        let start = index * count
        return Array(values[start ..< start + count])
    }
}
