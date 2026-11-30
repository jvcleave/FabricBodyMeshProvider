import Foundation
import MessUSDZImportKit
import simd

struct StageSourceCamera
{
    let captureToStage: simd_float4x4
    let lens: [String: Float]

    init(url: URL) throws
    {
        let source = try BodyMeshProviderResources.waitForSource {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            return try await USDLayerReader.mocapSourceCamera(sourceURL: url)
        }
        guard case let .perspective(fieldOfView) = source.camera.projection
        else { throw CharacterModelError.resources("The source camera must use a perspective projection.") }
        captureToStage = source.camera.worldTransform
        lens = [
            "verticalFieldOfView": fieldOfView,
            "aspectRatio": source.camera.aspectRatio,
            "nearClip": source.camera.nearClipMeters,
            "farClip": source.camera.farClipMeters,
            "sourceWidth": Float(source.resolution.x),
            "sourceHeight": Float(source.resolution.y),
        ]
    }
}
