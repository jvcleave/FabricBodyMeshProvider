import BodyMeshProviderCore
import Foundation
import simd

/// Self-contained shared poses also work through a Sub Graph or a saved dictionary.
struct CreatorBVHFrame
{
    typealias Values = CoMotionFramePayload.Values
    let layout: [CreatorBVHJoint]
    let sample: CreatorBVHSample

    static func header(_ motion: CreatorBVHMotion) -> Values
    {
        let names = motion.layout.map(\.name).joined(separator: "\n")
        var hierarchy: ContiguousArray<Float> = []
        for joint in motion.layout
        {
            hierarchy.append(contentsOf: [Float(joint.parent ?? -1), joint.hasPosition ? 1 : 0])
            for vector in [joint.offset, joint.travel.minimum, joint.travel.maximum, joint.tracked.minimum, joint.tracked.maximum]
            {
                hierarchy.append(contentsOf: [vector.x, vector.y, vector.z])
            }
        }
        return ["creatorBVHVersion": [1], "frameCount": [Float(motion.frameCount)], "frameRate": [Float(motion.frameRate)],
                "jointNames": ContiguousArray(names.utf8.map(Float.init)), "jointHierarchy": hierarchy]
    }

    static func encode(sample: CreatorBVHSample, index: Int, header: Values) -> Values
    {
        var values = header
        values["frameIndex"] = [Float(index)]
        values["trackingPosition"] = [sample.anchor.x, sample.anchor.y, sample.anchor.z]
        var channels: ContiguousArray<Float> = []
        for (position, rotation) in zip(sample.positions, sample.rotations)
        {
            let turn = rotation.vector
            channels.append(contentsOf: [position.x, position.y, position.z, turn.x, turn.y, turn.z, turn.w])
        }
        values["jointPose"] = channels
        return values
    }

    init(values: Values) throws
    {
        let invalid = BodyMeshProviderResourceError.invalidMotionFrame
        guard values["creatorBVHVersion"] == [1], values["formatVersion"] == nil,
              let bytes = values["jointNames"], !bytes.isEmpty,
              let hierarchy = values["jointHierarchy"], let pose = values["jointPose"],
              let tracking = values["trackingPosition"], tracking.count == 3,
              tracking.allSatisfy(\.isFinite)
        else { throw invalid }
        let utf8 = try bytes.map { value in
            guard let byte = UInt8(exactly: value) else { throw invalid }
            return byte
        }
        guard let names = String(bytes: utf8, encoding: .utf8)?.components(separatedBy: "\n"),
              (1...256).contains(names.count), Set(names).count == names.count, !names.contains(""),
              hierarchy.count == names.count * 17, pose.count == names.count * 7,
              hierarchy.allSatisfy(\.isFinite), pose.allSatisfy(\.isFinite)
        else { throw invalid }
        func vector(_ array: ContiguousArray<Float>, _ start: Int) -> SIMD3<Float>
        {
            SIMD3(array[start], array[start + 1], array[start + 2])
        }
        var joints: [CreatorBVHJoint] = []
        var positions: [SIMD3<Float>] = []
        var turns: [simd_quatf] = []
        for (index, name) in names.enumerated()
        {
            let base = index * 17
            let channels = index * 7
            guard let parent = Int(exactly: hierarchy[base]), index == 0 ? parent == -1 : (0..<index).contains(parent),
                  [0, 1].contains(hierarchy[base + 1]) else { throw invalid }
            let travel = CreatorMotionBounds(minimum: vector(hierarchy, base + 5), maximum: vector(hierarchy, base + 8))
            let tracked = CreatorMotionBounds(minimum: vector(hierarchy, base + 11), maximum: vector(hierarchy, base + 14))
            let turn = simd_quatf(ix: pose[channels + 3], iy: pose[channels + 4], iz: pose[channels + 5], r: pose[channels + 6])
            guard travel.isValid, tracked.isValid, abs(simd_length_squared(turn.vector) - 1) < 0.001 else { throw invalid }
            joints.append(CreatorBVHJoint(name: name, parent: parent < 0 ? nil : parent, hasPosition: hierarchy[base + 1] == 1,
                                          offset: vector(hierarchy, base + 2), travel: travel, tracked: tracked))
            turns.append(turn)
            positions.append(vector(pose, channels))
        }
        layout = joints
        sample = CreatorBVHSample(positions: positions, rotations: turns, anchor: vector(tracking, 0))
    }
}
