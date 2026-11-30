import Foundation
import simd
import XCTest
@testable import BodyMeshProviderCore

final class MocapMeshReconstructorTests: XCTestCase
{
    func testRejectsInvalidConstantsSize()
    {
        XCTAssertThrowsError(try MocapMeshReconstructor(constantsData: Data()))
        { error in
            XCTAssertEqual(
                error as? MocapMeshReconstructionError,
                .invalidConstantsByteCount(
                    expected: MocapMeshReconstructor.expectedConstantsByteCount,
                    actual: 0
                )
            )
        }
    }

    func testRejectsInvalidConstantsHeader()
    {
        let constantsData = Data(
            repeating: 0,
            count: MocapMeshReconstructor.expectedConstantsByteCount
        )

        XCTAssertThrowsError(
            try MocapMeshReconstructor(constantsData: constantsData)
        )
        { error in
            XCTAssertEqual(
                error as? MocapMeshReconstructionError,
                .invalidConstantsHeader
            )
        }
    }

    func testRejectsNonFiniteConstants()
    {
        var constantsData = makeConstantsDataWithValidHeader()
        replaceUInt32(Float.nan.bitPattern, at: 16, in: &constantsData)

        XCTAssertThrowsError(
            try MocapMeshReconstructor(constantsData: constantsData)
        )
        { error in
            XCTAssertEqual(
                error as? MocapMeshReconstructionError,
                .nonFiniteConstants
            )
        }
    }

    func testRejectsOutOfRangeTriangleIndex()
    {
        var constantsData = makeConstantsDataWithValidHeader()
        let triangleDataOffset = MocapMeshReconstructor.expectedConstantsByteCount
            - MocapMeshReconstructor.triangleCount * 3 * MemoryLayout<UInt32>.size
        replaceUInt32(
            UInt32(MocapMeshReconstructor.vertexCount),
            at: triangleDataOffset,
            in: &constantsData
        )

        XCTAssertThrowsError(
            try MocapMeshReconstructor(constantsData: constantsData)
        )
        { error in
            XCTAssertEqual(
                error as? MocapMeshReconstructionError,
                .invalidTriangleIndex
            )
        }
    }

    func testRejectsInvalidSkinningWeights()
    {
        let constantsData = makeConstantsDataWithValidHeader()

        XCTAssertThrowsError(
            try MocapMeshReconstructor(constantsData: constantsData)
        )
        { error in
            XCTAssertEqual(
                error as? MocapMeshReconstructionError,
                .invalidSkinningWeights
            )
        }
    }

    func testReconstructsIncludedSample() throws
    {
        let constantsURL = repositoryURL
            .appending(path: "LocalAssets")
            .appending(path: "CoMotionMeshConstants.bin")
        let constantsData = try Data(
            contentsOf: constantsURL,
            options: .mappedIfSafe
        )
        let reconstructor = try MocapMeshReconstructor(constantsData: constantsData)
        let sampleDirectoryURL = repositoryURL
            .appending(path: "FabricScenes")
            .appending(path: "947B44F8-C4C3-4666-93B5-73BD71CE231A")
        let archiveReader = try MocapArchiveReader(directoryURL: sampleDirectoryURL)
        var firstPerson: MocapFramePerson?
        for frameIndex in 0 ..< archiveReader.frameCount
        {
            let frame = try archiveReader.frameAtIndex(frameIndex)
            if case let .available(people) = frame.status,
               let detectedPerson = people.first
            {
                firstPerson = detectedPerson
                break
            }
        }
        guard let firstPerson else
        {
            return XCTFail("Expected at least one detected person in the sample")
        }

        let mesh = try reconstructor.reconstructMesh(
            parameters: firstPerson.meshParameters
        )
        XCTAssertEqual(mesh.vertices.count, MocapMeshReconstructor.vertexCount)
        XCTAssertEqual(mesh.localVertices.count, MocapMeshReconstructor.vertexCount)
        XCTAssertEqual(mesh.normals.count, MocapMeshReconstructor.vertexCount)
        XCTAssertEqual(
            mesh.triangleIndices.count,
            MocapMeshReconstructor.triangleCount * 3
        )
        XCTAssertTrue(mesh.vertices.allSatisfy
        { vertex in
            vertex.x.isFinite && vertex.y.isFinite && vertex.z.isFinite
        })
        XCTAssertTrue(mesh.normals.allSatisfy
        { normal in
            abs(simd_length(normal) - 1) < 0.0001
        })

        var workspace = MocapMeshReconstructionWorkspace()
        let renderableMesh = try reconstructor.reconstructMesh(
            parameters: firstPerson.meshParameters,
            workspace: &workspace,
            includeLocalVertices: false
        )
        XCTAssertTrue(renderableMesh.localVertices.isEmpty)
        XCTAssertEqual(renderableMesh.vertices, mesh.vertices)
        XCTAssertEqual(renderableMesh.normals, mesh.normals)

        let repeatedRenderableMesh = try reconstructor.reconstructMesh(
            parameters: firstPerson.meshParameters,
            workspace: &workspace,
            includeLocalVertices: false
        )
        XCTAssertEqual(repeatedRenderableMesh.vertices, renderableMesh.vertices)
        XCTAssertEqual(repeatedRenderableMesh.normals, renderableMesh.normals)

        let zeroSkinningParameters = try MocapMeshParameters(
            betas: firstPerson.meshParameters.betas,
            poseFeature: firstPerson.meshParameters.poseFeature,
            skinningTransforms: [Float](
                repeating: 0,
                count: MocapMeshParameters.skinningTransformCount
            ),
            translation: firstPerson.meshParameters.translation
        )
        XCTAssertThrowsError(
            try reconstructor.reconstructMesh(parameters: zeroSkinningParameters)
        )
        { error in
            XCTAssertEqual(
                error as? MocapMeshReconstructionError,
                .zeroHomogeneousWeight
            )
        }
    }

    func testPackedJointInfluencesReproduceCPUReconstruction() throws
    {
        let constantsURL = repositoryURL.appending(path: "LocalAssets/CoMotionMeshConstants.bin")
        let reconstructor = try MocapMeshReconstructor(
            constantsData: Data(contentsOf: constantsURL, options: .mappedIfSafe)
        )
        let archive = try MocapArchiveReader(
            directoryURL: repositoryURL.appending(path: "FabricScenes/947B44F8-C4C3-4666-93B5-73BD71CE231A")
        )
        guard case let .available(people) = try archive.frameAtIndex(559).status,
              let person = people.first
        else { return XCTFail("Expected an available body in the included archive") }

        let parameters = person.meshParameters
        let mesh = try reconstructor.makeSkinningMesh()
        var workspace = MocapBlendShapeWorkspace()
        let positions = reconstructor.blendShapePositions(parameters: parameters, workspace: &workspace)
        let reference = try reconstructor.reconstructMesh(parameters: parameters)
        let translation = SIMD3(parameters.translation[0], parameters.translation[1], parameters.translation[2])
        var maxPositionError: Float = 0
        var maxNormalError: Float = 0
        for vertexIndex in reference.vertices.indices
        {
            let offset = vertexIndex * 3
            let position = SIMD4(positions[offset], positions[offset + 1], positions[offset + 2], 1)
            let normal = SIMD4(mesh.canonicalNormals[vertexIndex], 0)
            var skinnedPosition = SIMD4<Float>.zero
            var skinnedNormal = SIMD4<Float>.zero
            for influence in 0 ..< 4
            {
                let joint = Int(mesh.jointIndices[vertexIndex][influence])
                let weight = mesh.jointWeights[vertexIndex][influence]
                let transform = parameters.skinningTransforms[(joint * 16) ..< ((joint + 1) * 16)]
                for row in 0 ..< 4
                {
                    let start = transform.startIndex + row * 4
                    let values = SIMD4(transform[start], transform[start + 1], transform[start + 2], transform[start + 3])
                    skinnedPosition[row] += weight * simd_dot(values, position)
                    skinnedNormal[row] += weight * simd_dot(values, normal)
                }
            }
            let reconstructedPosition = simd_make_float3(skinnedPosition) / skinnedPosition.w + translation
            let reconstructedNormal = simd_normalize(simd_make_float3(skinnedNormal))
            maxPositionError = max(maxPositionError, simd_distance(reconstructedPosition, reference.vertices[vertexIndex]))
            maxNormalError = max(maxNormalError, simd_distance(reconstructedNormal, reference.normals[vertexIndex]))
        }
        XCTAssertEqual(mesh.triangleIndices, reference.triangleIndices)
        XCTAssertLessThan(maxPositionError, 0.0001)
        XCTAssertLessThan(maxNormalError, 0.0001)
    }

    private func makeConstantsDataWithValidHeader() -> Data
    {
        var constantsData = Data(
            repeating: 0,
            count: MocapMeshReconstructor.expectedConstantsByteCount
        )
        replaceUInt32(0x434D5348, at: 0, in: &constantsData)
        replaceUInt32(1, at: 4, in: &constantsData)
        replaceUInt32(
            UInt32(MocapMeshReconstructor.vertexCount),
            at: 8,
            in: &constantsData
        )
        replaceUInt32(
            UInt32(MocapMeshReconstructor.triangleCount),
            at: 12,
            in: &constantsData
        )
        return constantsData
    }

    private var repositoryURL: URL
    {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func replaceUInt32(
        _ value: UInt32,
        at offset: Int,
        in data: inout Data
    )
    {
        var littleEndianValue = value.littleEndian
        withUnsafeBytes(of: &littleEndianValue)
        { bytes in
            data.replaceSubrange(offset ..< offset + 4, with: bytes)
        }
    }
}
