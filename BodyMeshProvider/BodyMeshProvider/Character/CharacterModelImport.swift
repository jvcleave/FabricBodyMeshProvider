import BodyMeshProviderCore
import Foundation
import MessUSDZImportKit
import simd

struct CharacterModelImport: Sendable
{
    let rig: CoMotionCharacterRig
    let skeleton: USDZSkeleton
    let surfaces: [Surface]
    let images: [String: USDZImage]
    let inspectorTargets: [CharacterInspectorSettings.Target]

    struct Surface: Sendable
    {
        let sourcePath: String
        let visibilityGroupPath: String?
        let geometry: USDZMesh
        let regions: CharacterRegionTopology?
        let faceOffsets: [SIMD3<Float>]?
        let skin: USDZMeshSkin
        let material: USDZMaterial
        let isDoubleSided: Bool
    }

    static func load(_ url: URL) async throws -> CharacterModelImport
    {
        let importer = USDZImporter(
            fileAccess: CharacterModelFiles(),
            limits: USDZImportLimits(
                maximumSourceBytes: 512 * 1024 * 1024,
                maximumVerticesPerMesh: 250_000,
                maximumIndicesPerPart: 1_500_000
            )
        )
        let model = try await importer.importFile(
            url,
            includeMappedSkeletons: true
        )
        let rigPath = "/Human/Rig"
        guard model.sourceMetadata.upAxis == .y,
              model.sourceMetadata.metersPerUnit == 1,
              model.skeletons.count == 1,
              let skeleton = model.skeletons[rigPath],
              skeleton.worldTransform == matrix_identity_float4x4,
              skeleton.coMotionJointMap.version == 1,
              skeleton.coMotionJointMap.sourceIndices.count == skeleton.joints.count
        else { throw CharacterModelError.rig }
        let rig = try CoMotionCharacterRig(joints: zip(skeleton.joints, skeleton.coMotionJointMap.sourceIndices).map { joint, source in
            CoMotionCharacterRig.Joint(
                parent: joint.parent,
                source: source,
                localReference: joint.localReferenceTransform,
                inverseBind: joint.inverseBindTransform
            )
        })

        for issue in model.issues
        {
            // A baked clip belongs to the source USDZ and is deliberately not retained here.
            if issue.disposition == .sceneContentSkipped, issue.sourcePath == skeleton.animationPath,
               case .unsupportedContent("SkelAnimation") = issue.reason
            {
                continue
            }
            throw CharacterModelError.surface(issue.sourcePath, issue.reason.localizedDescription)
        }

        let nodesByID = Dictionary(uniqueKeysWithValues: model.nodes.map { ($0.id, $0) })
        let materialsByPath = Dictionary(uniqueKeysWithValues: model.materials.map { ($0.path, $0) })
        var surfaces: [Surface] = []
        var inspectorTargets: [CharacterInspectorSettings.Target] = []
        var listedMaterials = Set<String>()
        var listedGroups = Set<String>()
        for node in model.nodes where node.parts.isEmpty == false
        {
            var visibilityGroupPath: String?
            var ancestor: USDZNode? = node
            while let current = ancestor, current.isEnabled
            {
                if current.parts.isEmpty, current.sourcePath.hasSuffix("/Nerves")
                {
                    visibilityGroupPath = current.sourcePath
                }
                ancestor = current.parentID.flatMap { nodesByID[$0] }
            }
            guard ancestor == nil else { continue }

            if let visibilityGroupPath, listedGroups.insert(visibilityGroupPath).inserted
            {
                inspectorTargets.append(.init(kind: .groupVisibility, path: visibilityGroupPath, label: "Nerves"))
            }
            let meshLabel = node.name == "body" ? "Body" : node.name
            inspectorTargets.append(.init(kind: .meshVisibility, path: node.sourcePath, label: meshLabel))
            for part in node.parts
            {
                guard let skin = part.skin,
                      skin.skeletonPath == rigPath,
                      skin.positions.count == part.geometry.vertexCount,
                      skin.isValid(jointCount: skeleton.joints.count),
                      part.geometry.triangleIndices.isEmpty == false
                else { throw CharacterModelError.surface(node.sourcePath, "Invalid mapped skin") }

                guard let materialPath = part.materialPath, let material = materialsByPath[materialPath]
                else { throw CharacterModelError.surface(node.sourcePath, "Missing material") }

                if listedMaterials.insert(materialPath).inserted
                {
                    let label = materialPath == node.sourcePath + "_Material" ? meshLabel : material.name
                    inspectorTargets.append(.init(kind: .material, path: materialPath, label: label))
                    inspectorTargets.append(.init(kind: .materialVisibility, path: materialPath, label: label))
                }
                let regions = CharacterRegionTopology(part: part, meshPath: node.sourcePath)
                if let regions { inspectorTargets.append(contentsOf: regions.targets) }
                surfaces.append(Surface(
                    sourcePath: node.sourcePath,
                    visibilityGroupPath: visibilityGroupPath,
                    geometry: part.geometry,
                    regions: regions,
                    faceOffsets: node.sourcePath == "/Human/body" ? try CharacterFaceTargets.offsets(part.geometry, skin: skin) : nil,
                    skin: skin,
                    material: material,
                    isDoubleSided: part.isDoubleSided
                ))
            }
        }
        guard !surfaces.isEmpty
        else { throw CharacterModelError.rig }

        return CharacterModelImport(rig: rig, skeleton: skeleton, surfaces: surfaces, images: model.images, inspectorTargets: inspectorTargets)
    }
}

enum CharacterModelError: LocalizedError
{
    case rig
    case surface(String, String)
    case resources(String)

    var errorDescription: String?
    {
        switch self
        {
            case .rig:
                return "The character requires a visible skinned mesh and a version 1 mapped rig at /Human/Rig in Y-up meters."
            case let .surface(path, reason):
                return "\(path): \(reason)"
            case let .resources(reason):
                return reason
        }
    }
}

private struct CharacterModelFiles: USDZFileAccess
{
    func readData(_ url: URL, maximumBytes: Int) async throws -> Data
    {
        guard let stream = InputStream(url: url) else { throw USDZImportError.sourceUnavailable }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while true
        {
            try Task.checkCancellation()
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count >= 0 else { throw USDZImportError.sourceUnavailable }
            guard count <= maximumBytes - data.count else { throw USDZImportError.capacityExceeded }
            if count == 0 { return data }
            data.append(buffer, count: count)
        }
    }

    func withTemporaryDirectory<Result: Sendable>(
        _ operation: @Sendable (URL) async throws -> Result
    ) async throws -> Result
    {
        let directory = FileManager.default.temporaryDirectory.appending(path: "FabricCharacter-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        return try await operation(directory)
    }
}
