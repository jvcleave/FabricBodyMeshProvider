import Fabric
import Metal
import Satin
import simd

public final class BodyMeshViewCameraNode: BodyMeshIntrinsicCameraNode
{
    public override class var name: String { "Performer Stage Camera" }
    public override class var nodeDescription: String { "Frame motion playback using the capture eye from Performer Stage." }

    private var followsView = false
    private var authoredLens: (fieldOfView: Float, aspect: Float, near: Float, far: Float)?

    public override class func registerPorts(context: Context) -> [(name: String, port: Fabric.Port)]
    {
        [
            (
                "inputCameraLens",
                NodePort<[String: Float]>(
                    name: "Camera Lens", kind: .Inlet, description: "Optional authored perspective lens from Performer Stage"
                )
            ),
            (
                "inputCameraTransform",
                NodePort<simd_float4x4>(
                    name: "Camera Transform", kind: .Inlet, description: "Connect Camera Transform from Performer Stage"
                )
            ),
        ] + super.registerPorts(context: context)
    }

    override func updateProjection()
    {
        guard let lens = authoredLens, let camera = object else
        {
            super.updateProjection()
            return
        }
        // Fit the entire authored aperture when the destination aspect ratio changes.
        let fit = max(1, lens.aspect / viewportAspectRatio)
        camera.near = lens.near
        camera.far = lens.far
        camera.aspect = viewportAspectRatio
        camera.fov = 2 * atan(tan(lens.fieldOfView * .pi / 360) * fit) * 180 / .pi
    }

    public override func execute(
        renderer: GraphRenderer,
        executionInfo: GraphExecutionInfo,
        renderPassDescriptor: MTLRenderPassDescriptor,
        commandBuffer: MTLCommandBuffer
    ) throws
    {
        let lensPort: NodePort<[String: Float]> = port(named: "inputCameraLens")
        if lensPort.valueDidChange
        {
            authoredLens = nil
            if let values = lensPort.value
            {
                guard let fov = values["verticalFieldOfView"], fov > 0, fov < 180,
                      let aspect = values["aspectRatio"], aspect.isFinite, aspect > 0,
                      let near = values["nearClip"], near > 0,
                      let far = values["farClip"], far.isFinite, far > near
                else
                {
                    updateProjection()
                    throw FabricError(.execution(.failed), severity: .recoverable, message: "Invalid authored Camera Lens.")
                }
                authoredLens = (fov, aspect, near, far)
            }
            updateProjection()
        }
        let transformPort: NodePort<simd_float4x4> = port(named: "inputCameraTransform")
        let viewTransform = transformPort.value
        if let viewTransform
        {
            let determinant = simd_determinant(viewTransform)
            guard determinant.isFinite, determinant != 0
            else
            {
                throw FabricError(.execution(.failed), severity: .recoverable, message: "Camera Transform must be finite and invertible.")
            }
        }
        else if followsView
        {
            applyLocalPose()
        }
        try super.execute(
            renderer: renderer,
            executionInfo: executionInfo,
            renderPassDescriptor: renderPassDescriptor,
            commandBuffer: commandBuffer
        )
        if let viewTransform, object?.worldMatrix != viewTransform
        {
            object?.worldMatrix = viewTransform
        }
        followsView = viewTransform != nil
    }
}
