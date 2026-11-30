import BodyMeshProviderCore
import MessUSDZImportKit
import Satin
import simd

/// Bind the scene-aligned BVH rest axes to the selected Human's USD bind axes.
struct CharacterBVHRig
{
    struct Binding
    {
        let parent: Int?
        let source: Int
        let carrier: Int?
        let offset: SIMD3<Float>
        let basis: simd_quatf
        let inverseParentBasis: simd_quatf
        let inverseBind: simd_float4x4
    }

    let layout: [CreatorBVHJoint]
    let bindings: [Binding]
    let travel: Bounds
    let tracked: Bounds

    init(layout: [CreatorBVHJoint], skeleton: USDZSkeleton, skinRadii: [Float]) throws
    {
        let incompatible = CreatorBVHError("The BVH hierarchy does not match the selected character at /Human/Rig.")
        let byName = Dictionary(grouping: layout.indices, by: { index in
            String(decoding: layout[index].name.utf8.map { byte -> UInt8 in
                switch byte
                {
                    case 48...57, 65...90, 97...122: return byte
                    default: return 95
                }
            }, as: UTF8.self)
        })
        let binds = skeleton.joints.map { $0.inverseBindTransform.inverse }
        var bindings: [Binding] = []
        var used = Set<Int>()
        var offsetErrors: [Float] = []
        var travel = createBounds()
        var tracked = createBounds()
        for (index, joint) in skeleton.joints.enumerated()
        {
            let prefix = "j\(index)_"
            guard let leaf = joint.path.split(separator: "/").last, leaf.hasPrefix(prefix),
                  let matches = byName[String(leaf.dropFirst(prefix.count))], matches.count == 1,
                  let source = matches.first, used.insert(source).inserted else { throw incompatible }
            let expected = joint.parent.map { bindings[$0].source }
            var carrier: Int?
            if layout[source].parent != expected
            {
                guard let helper = layout[source].parent, used.insert(helper).inserted else { throw incompatible }
                let translationName = layout[source].name + "_Translation"
                let node = layout[helper]
                guard node.name.hasPrefix(translationName), node.name.dropFirst(translationName.count).allSatisfy({ $0 == "_" }),
                      node.hasPosition, node.parent == expected else { throw incompatible }
                carrier = helper
            }
            let parentBind = joint.parent.map { binds[$0] } ?? matrix_identity_float4x4
            let delta = binds[index].columns.3 - parentBind.columns.3
            let offset: SIMD3<Float> = joint.parent == nil ? .zero : SIMD3(delta.x, delta.y, delta.z)
            bindings.append(Binding(parent: joint.parent, source: source, carrier: carrier, offset: offset,
                                    basis: simd_normalize(simd_quatf(binds[index])),
                                    inverseParentBasis: simd_normalize(simd_quatf(parentBind)).inverse,
                                    inverseBind: joint.inverseBindTransform))

            // Length changes accumulate down the chain. Add each weighted vertex's
            // bind radius so these bounds enclose the skinned surface through every pose.
            let deviation = (joint.parent.map { offsetErrors[$0] } ?? 0) + simd_distance(offset, layout[source].offset)
            offsetErrors.append(deviation)
            if skinRadii[index] >= 0
            {
                let radius = SIMD3<Float>(repeating: deviation + skinRadii[index])
                let path = layout[source].travel
                let follow = layout[source].tracked
                travel = mergeBounds(travel, Bounds(min: path.minimum - radius, max: path.maximum + radius))
                tracked = mergeBounds(tracked, Bounds(min: follow.minimum - radius, max: follow.maximum + radius))
            }
        }
        guard used.count == layout.count, simd_length(travel.max - travel.min).isFinite,
              simd_length(tracked.max - tracked.min).isFinite else { throw incompatible }
        self.layout = layout
        self.bindings = bindings
        self.travel = travel
        self.tracked = tracked
    }

    func palette(_ sample: CreatorBVHSample) -> [simd_float4x4]
    {
        var worlds: [simd_float4x4] = []
        var palette: [simd_float4x4] = []
        for binding in bindings
        {
            var offset = binding.offset + sample.positions[binding.source]
            var turn = sample.rotations[binding.source]
            if let carrier = binding.carrier
            {
                let carrierTurn = sample.rotations[carrier]
                offset = sample.positions[carrier] + carrierTurn.act(offset)
                turn = carrierTurn * turn
            }
            var local = simd_float4x4(binding.inverseParentBasis * turn * binding.basis)
            local.columns.3 = SIMD4(binding.inverseParentBasis.act(offset), 1)
            let world = binding.parent.map { worlds[$0] * local } ?? local
            worlds.append(world)
            palette.append(world * binding.inverseBind)
        }
        return palette
    }
}
