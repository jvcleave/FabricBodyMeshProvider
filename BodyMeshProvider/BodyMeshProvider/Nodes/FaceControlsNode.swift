import Fabric
import Metal
import Satin
import simd

public final class FaceControlsNode: Node
{
    public override class var name: String { "Face Controls" }
    public override class var nodeType: Node.NodeType { .Utility }
    public override class var nodeExecutionMode: Node.ExecutionMode { .Processor }
    public override class var nodeTimeMode: Node.TimeMode { .None }
    public override class var nodeDescription: String { "Adjust the recorded performer's jaw opening and blink strength." }

    public override class func registerPorts(context: Context) -> [(name: String, port: Fabric.Port)]
    {
        super.registerPorts(context: context) + [
            ("inputMotionFrame", NodePort<CoMotionFramePayload.Values>(name: "Motion Frame", kind: .Inlet, description: "Frame from Motion Data")),
            ("inputJawStrength", ParameterPort(parameter: FloatParameter("Jaw Strength", 1, 0, 3, .slider, "Multiplier for recorded jaw opening"))),
            ("inputBlinkStrength", ParameterPort(parameter: FloatParameter("Blink Strength", 1, 0, 3, .slider, "Multiplier for both independent eyelids"))),
            ("outputMotionFrame", NodePort<CoMotionFramePayload.Values>(name: "Motion Frame", kind: .Outlet, description: "Frame with adjusted facial motion")),
        ]
    }

    public override func execute(
        renderer: GraphRenderer,
        executionInfo: GraphExecutionInfo,
        renderPassDescriptor: MTLRenderPassDescriptor,
        commandBuffer: MTLCommandBuffer
    ) throws
    {
        let input: NodePort<CoMotionFramePayload.Values> = port(named: "inputMotionFrame")
        let output: NodePort<CoMotionFramePayload.Values> = port(named: "outputMotionFrame")
        let jaw: ParameterPort<Float> = port(named: "inputJawStrength")
        let blink: ParameterPort<Float> = port(named: "inputBlinkStrength")
        guard var frame = input.value else { output.send(nil); return }
        do
        {
            if let face = try CoMotionFramePayload.faceSample(frame)
            {
                let jawGain = jaw.value ?? 1
                let blinkGain = blink.value ?? 1
                guard jawGain.isFinite, blinkGain.isFinite else { throw BodyMeshProviderResourceError.invalidMotionFrame }
                let gains = simd_clamp(SIMD3(jawGain, blinkGain, blinkGain), .zero, SIMD3(repeating: 3))
                let scaled = simd_min(face.weights * gains, SIMD3(repeating: 1))
                frame["faceSample"] = [Float(face.person), scaled.x, scaled.y, scaled.z]
            }
            output.send(frame)
        }
        catch
        {
            output.send(nil)
            throw FabricError(.execution(.failed), severity: .recoverable, message: error.localizedDescription, underlyingError: error)
        }
    }
}
