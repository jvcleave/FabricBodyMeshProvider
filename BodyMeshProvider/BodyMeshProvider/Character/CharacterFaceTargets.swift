import CryptoKit
import Foundation
import MessUSDZImportKit
import simd

/// Bind-space offsets for Creator's canonical HM08 body, in jaw/left/right order.
enum CharacterFaceTargets
{
    private struct Template: Decodable
    {
        let uvSeams: [SIMD2<Int32>]
        let jawOpen: [SIMD4<Int32>]
        let eyeBlinkLeft: [SIMD4<Int32>]
        let eyeBlinkRight: [SIMD4<Int32>]
    }

    private static let records = Result {
        guard let url = Bundle(for: BodyMeshProviderPlugin.self).url(forResource: "HM08FaceUnits", withExtension: "json")
        else { throw CharacterModelError.resources("The HM08 face targets are missing from the plug-in.") }
        return try JSONDecoder().decode(Template.self, from: Data(contentsOf: url))
    }

    static func offsets(_ mesh: USDZMesh, skin: USDZMeshSkin) throws -> [SIMD3<Float>]?
    {
        guard mesh.vertexCount == 14_517, mesh.triangleIndices.count == 80_268, let uv = mesh.textureCoordinates else { return nil }
        // Match connectivity and UV splits before indexing a model with the HM08 targets.
        let topology = mesh.triangleIndices.withUnsafeBytes { SHA256.hash(data: $0) }
        let mapping = uv.withUnsafeBytes { SHA256.hash(data: $0) }
        guard Data(topology).base64EncodedString() == "TCnzGOILh6LA3c42ifoKsoXuOQ/ALl86AXc233cqNmE=",
              Data(mapping).base64EncodedString() == "7qEmKESclYOwGTzT11NMkg38b+g4DXxbRKGcRO3Lkb4=" else { return nil }

        let positions = skin.positions
        let indices = mesh.triangleIndices
        var offsets = [SIMD3<Float>]()
        offsets.reserveCapacity(positions.count * 6)
        let template = try records.get()
        // Creator accumulates normals on the source mesh, before splitting corners at UV seams.
        var welded = Array(positions.indices)
        for seam in template.uvSeams
        {
            let duplicate = Int(seam.x), source = Int(seam.y)
            guard welded.indices.contains(duplicate), welded.indices.contains(source)
            else { throw CharacterModelError.resources("Invalid HM08 face seam.") }
            welded[duplicate] = source
        }
        func normals(_ deformed: [SIMD3<Float>]) -> [SIMD3<Float>]
        {
            var sums = [SIMD3<Float>](repeating: .zero, count: positions.count)
            for offset in stride(from: 0, to: indices.count, by: 3)
            {
                let first = Int(indices[offset]), second = Int(indices[offset + 1]), third = Int(indices[offset + 2])
                let normal = simd_cross(deformed[second] - deformed[first], deformed[third] - deformed[first])
                sums[welded[first]] += normal
                sums[welded[second]] += normal
                sums[welded[third]] += normal
            }
            return sums.map { simd_length_squared($0) > 0 ? simd_normalize($0) : .zero }
        }
        let referenceNormals = normals(positions)
        for channel in [template.jawOpen, template.eyeBlinkLeft, template.eyeBlinkRight]
        {
            var deformed = positions
            for record in channel
            {
                let vertex = Int(record.x)
                guard positions.indices.contains(vertex) else { throw CharacterModelError.resources("Invalid HM08 face vertex.") }
                // Faceunits use thousandths of an MPFB unit here. Creator exports its default scale in meters.
                deformed[vertex] += SIMD3(Float(record.y), Float(record.z), Float(record.w)) * 0.00010676
            }
            let targetNormals = normals(deformed)
            for vertex in positions.indices
            {
                offsets.append(deformed[vertex] - positions[vertex])
                offsets.append(targetNormals[welded[vertex]] - referenceNormals[welded[vertex]])
            }
        }
        return offsets
    }
}
