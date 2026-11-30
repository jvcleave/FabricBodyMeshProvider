import MessUSDZImportKit
import Satin

/// The importer verifies the topology hash and each region's triangle ordinals.
struct CharacterRegionTopology: Sendable
{
    let targets: [CharacterInspectorSettings.Target]
    private let triangleIndices: [UInt32]
    private let regionByTriangle: [Int?]

    init?(
        part: USDZMeshPart,
        meshPath: String
    )
    {
        guard !part.regions.isEmpty else { return nil }

        triangleIndices = part.geometry.triangleIndices
        var membership = [Int?](repeating: nil, count: triangleIndices.count / 3)
        for (regionIndex, region) in part.regions.enumerated()
        {
            for ordinal in region.triangleOrdinals
            {
                // An overlapping selection has no unique material. Keep the authored surface.
                guard membership.indices.contains(ordinal), membership[ordinal] == nil else { return nil }
                membership[ordinal] = regionIndex
            }
        }
        regionByTriangle = membership
        targets = part.regions.map {
            CharacterInspectorSettings.Target(
                kind: .regionMaterial,
                path: meshPath,
                label: $0.displayName,
                regionID: $0.id
            )
        }
    }

    struct DrawRange
    {
        let targetID: String?
        let elements: ElementBuffer
    }

    /// All bodies reuse these indices. Only a change to the set of overridden regions repartitions the mesh.
    func drawRanges(activeIDs: Set<String>) -> [DrawRange]
    {
        guard !activeIDs.isEmpty else { return [] }
        let affected = targets.map { activeIDs.contains($0.id) }
        var groups = [[UInt32]](repeating: [], count: targets.count + 1)
        let remainder = targets.count
        for (ordinal, region) in regionByTriangle.enumerated()
        {
            let group: Int
            if let region, affected[region] { group = region } else { group = remainder }
            let first = ordinal * 3
            groups[group].append(contentsOf: triangleIndices[first ..< first + 3])
        }
        return groups.enumerated().compactMap { group, indices in
            guard !indices.isEmpty else { return nil }
            let targetID = group == remainder ? nil : targets[group].id
            return DrawRange(
                targetID: targetID,
                elements: CharacterModelGeometry.Topology.makeElements(indices)
            )
        }
    }
}
