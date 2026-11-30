import MessUSDZImportKit
import Metal
import Satin
import simd

final class CharacterModelSkinning
{
    struct Output
    {
        let positions: MTLBuffer
        let normals: MTLBuffer
    }

    private struct Joint
    {
        let positionMatrix: simd_float4x4
        let normalMatrix: simd_float4x4
    }

    private struct BindVertex
    {
        let position: SIMD4<Float>
        let normal: SIMD4<Float>
    }

    private struct Influence
    {
        let joint: UInt32
        let weight: Float
    }

    let bindBounds: Bounds
    private let bindVertices: MTLBuffer
    private let faceTargets: MTLBuffer?
    private let influences: MTLBuffer
    private let layout: SIMD2<UInt32>
    var vertexCount: Int { Int(layout.x) }
    var inputBuffers: [MTLBuffer] { [bindVertices, influences, faceTargets].compactMap { $0 } }

    init(device: MTLDevice, skin: USDZMeshSkin, faceOffsets: [SIMD3<Float>]?) throws
    {
        let vertices = zip(skin.positions, skin.normals).map { position, normal in
            BindVertex(position: SIMD4(position, 1), normal: SIMD4(normal, 0))
        }
        let jointWeights = skin.influences.map { Influence(joint: $0.joint, weight: $0.weight) }
        guard let bindVertices = Self.upload(vertices, device: device),
              let influences = Self.upload(jointWeights, device: device)
        else { throw CharacterModelError.resources("Could not allocate character skinning buffers.") }

        var bounds = skin.positions.withUnsafeBufferPointer { positions in
            computeBoundsFromFloatData(
                positions.baseAddress,
                Int32(MemoryLayout<SIMD3<Float>>.stride / MemoryLayout<Float>.stride),
                Int32(positions.count)
            )
        }
        if let faceOffsets
        {
            guard faceOffsets.count == vertices.count * 6, let buffer = Self.upload(faceOffsets, device: device)
            else { throw CharacterModelError.resources("Could not prepare the character face targets.") }
            faceTargets = buffer
            // All three expression weights are clamped to 0...1 before skinning.
            for vertex in vertices.indices
            {
                let jaw = faceOffsets[vertex * 2]
                let left = faceOffsets[(vertices.count + vertex) * 2]
                let right = faceOffsets[(2 * vertices.count + vertex) * 2]
                let low = simd_min(jaw, .zero) + simd_min(left, .zero) + simd_min(right, .zero)
                let high = simd_max(jaw, .zero) + simd_max(left, .zero) + simd_max(right, .zero)
                bounds.min = simd_min(bounds.min, skin.positions[vertex] + low)
                bounds.max = simd_max(bounds.max, skin.positions[vertex] + high)
            }
        }
        else { faceTargets = nil }
        bindBounds = bounds
        self.bindVertices = bindVertices
        self.influences = influences
        layout = SIMD2(UInt32(vertices.count), UInt32(skin.influencesPerVertex))
    }

    // These immutable bind buffers use shared storage. Read them once when
    // a BVH first needs a framing envelope for this character.
    func accumulateJointRadiiSquared(centers: [SIMD3<Float>], radii: inout [Float])
    {
        let vertices = bindVertices.contents().assumingMemoryBound(to: BindVertex.self)
        let weights = influences.contents().assumingMemoryBound(to: Influence.self)
        let perVertex = Int(layout.y)
        for vertex in 0..<vertexCount
        {
            let point = vertices[vertex].position
            let position = SIMD3(point.x, point.y, point.z)
            for slot in 0..<perVertex
            {
                let influence = weights[vertex * perVertex + slot]
                if influence.weight > 0
                {
                    let joint = Int(influence.joint)
                    radii[joint] = max(radii[joint], simd_distance_squared(position, centers[joint]))
                }
            }
        }
    }

    static func makePipeline(device: MTLDevice) throws -> MTLComputePipelineState
    {
        let bundle = Bundle(for: BodyMeshProviderPlugin.self)
        let library = try device.makeDefaultLibrary(bundle: bundle)
        guard let function = library.makeFunction(name: "skinCharacterSurface")
        else { throw CharacterModelError.resources("Character skinning shader is missing.") }
        return try device.makeComputePipelineState(function: function)
    }

    static func makePalette(_ matrices: [simd_float4x4], allocator: GPUAllocator) throws -> MTLBuffer
    {
        let palette = matrices.map { matrix in
            Joint(positionMatrix: matrix, normalMatrix: simd_transpose(simd_inverse(matrix)))
        }
        return try palette.withUnsafeBytes { bytes in
            let buffer = try allocator.makeBuffer(length: bytes.count, memoryClass: .cpuWrites)
            UnsafeMutableRawBufferPointer(start: buffer.contents(), count: bytes.count).copyMemory(from: bytes)
            return buffer
        }
    }

    func makeOutput(allocator: GPUAllocator) throws -> Output
    {
        let length = vertexCount * MemoryLayout<SIMD4<Float>>.stride
        return try Output(
            positions: allocator.makeBuffer(length: length, memoryClass: .gpuOnly),
            normals: allocator.makeBuffer(length: length, memoryClass: .gpuOnly)
        )
    }

    func encode(
        encoder: MTLComputeCommandEncoder,
        pipeline: MTLComputePipelineState,
        palette: MTLBuffer,
        output: Output,
        faceWeights: SIMD3<Float>
    )
    {
        var surfaceLayout = layout
        encoder.setBuffer(bindVertices, offset: 0, index: 0)
        encoder.setBuffer(influences, offset: 0, index: 1)
        encoder.setBuffer(palette, offset: 0, index: 2)
        encoder.setBuffer(output.positions, offset: 0, index: 3)
        encoder.setBuffer(output.normals, offset: 0, index: 4)
        encoder.setBytes(&surfaceLayout, length: MemoryLayout<SIMD2<UInt32>>.stride, index: 5)
        var weights = faceTargets == nil ? SIMD3<Float>.zero : faceWeights
        encoder.setBuffer(faceTargets ?? bindVertices, offset: 0, index: 6)
        encoder.setBytes(&weights, length: MemoryLayout<SIMD3<Float>>.stride, index: 7)
        encoder.dispatchThreads(
            MTLSize(width: vertexCount, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: pipeline.threadExecutionWidth, height: 1, depth: 1)
        )
    }

    private static func upload<Element>(_ elements: [Element], device: MTLDevice) -> MTLBuffer?
    {
        elements.withUnsafeBytes { bytes in
            guard let source = bytes.baseAddress, bytes.isEmpty == false else { return nil }
            return device.makeBuffer(bytes: source, length: bytes.count, options: .storageModeShared)
        }
    }
}
