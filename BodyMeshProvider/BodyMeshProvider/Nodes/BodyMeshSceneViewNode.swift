import Fabric
import Foundation
import Metal
import Satin
import SwiftUI
import os
import simd

public final class BodyMeshSceneViewNode: ObjectNode<Object>
{
    public override class var name: String { "Performer Stage" }
    public override class var nodeType: Node.NodeType { .Object(objectType: .Mesh) }
    public override class var nodeDescription: String { "Place and pose a selected USDZ character using shared mocap frames." }

    private struct CharacterSlot
    {
        let url: URL
        let overrides: CharacterOverrides
    }

    private struct PreparedModel
    {
        let source: CharacterModelSource
        let renderable: Result<CharacterModelRenderable, any Error>
    }

    private lazy var captureSpace = Object(context: context, label: "Body Mesh Capture Space")
    private lazy var sceneObject: Object = {
        let root = Object(context: context, label: Self.name)
        root.add(captureSpace)
        return root
    }()

    // The editor publishes a selection. Only the graph evaluation thread loads and applies it.
    private let cameraSettings = OSAllocatedUnfairLock(initialState: (value: PerformerStageSettings(), revision: UInt64(0)))
    private var attemptedCameraURL: URL?
    private var attemptedCameraRevision: UInt64?
    private var sourceCamera: StageSourceCamera?

    private var characterDirectory: URL?
    private var characters: [CharacterSlot?] = []
    private var preparedModels: [URL: PreparedModel] = [:]
    private var activeModel: CharacterModelRenderable?
    private var motionFrame: CoMotionFramePayload?
    private var didReadMotionFrame = false
    private var lastSelection: BodyMeshFrameSelection?
    private var boundingBox: Mesh?

    public override var object: Object? { sceneObject }

    public required init(context: Context)
    {
        super.init(context: context)
    }

    public required init(from decoder: Decoder) throws
    {
        let saved = try PerformerStageSettings(from: decoder)
        cameraSettings.withLock { $0.value = saved }
        try super.init(from: decoder)
    }

    public override var settings: (any NodeSettings)?
    {
        cameraSettings.withLock { $0.value }.forSaving(relativeTo: graph?.fileReferenceBaseURL)
    }

    public override func apply(_ settings: any NodeSettings)
    {
        guard let saved = settings as? PerformerStageSettings else { return }
        cameraSettings.withLock {
            $0.value = saved
            $0.revision &+= 1
        }
        markDirty()
    }

    public override func providesSettingsView() -> Bool { true }
    public override var settingsSize: SettingsViewSize { .Medium }

    public override func settingsView() -> AnyView
    {
        performOnMainSync {
            let directory = graph?.fileReferenceBaseURL
            let saved = cameraSettings.withLock { $0.value }
            return AnyView(PerformerStageSettingsView(
                cameraURL: saved.resolvedURL(relativeTo: directory),
                storesAbsolutePath: saved.storeAbsoluteCameraPath == true,
                selectCamera: { [weak self] url in
                    guard let self else { return }
                    var saved = cameraSettings.withLock { $0.value }
                    saved.sourceCameraUSDZ = url
                    setSettings(saved.forSaving(relativeTo: graph?.fileReferenceBaseURL))
                },
                setPathStorage: { [weak self] absolute in
                    guard let self else { return }
                    var saved = cameraSettings.withLock { $0.value }
                    saved.sourceCameraUSDZ = saved.resolvedURL(relativeTo: graph?.fileReferenceBaseURL)
                    saved.storeAbsoluteCameraPath = absolute
                    setSettings(saved.forSaving(relativeTo: graph?.fileReferenceBaseURL))
                }
            ))
        }
    }

    public override class func registerPorts(context: Context) -> [(name: String, port: Fabric.Port)]
    {
        let objectPorts = super.registerPorts(context: context)
        for (name, port) in objectPorts where name == "inputOrientation"
        {
            (port.parameter as? Float4Parameter)?.value = BodyMeshIntrinsicCameraNode.defaultOrientation
        }
        return [
            (
                "inputCharacterA",
                NodePort<PortValue>(name: "Character A", kind: .Inlet, description: "Character asset or inspector output for index 0")
            ),
            (
                "inputCharacterB",
                NodePort<PortValue>(name: "Character B", kind: .Inlet, description: "Character asset or inspector output for index 1")
            ),
            (
                "inputCharacterIndex",
                ParameterPort(parameter: IntParameter("Character Index", 0, 0, 1, .inputfield, "Index of the model to draw"))
            ),
            (
                "inputTrackID",
                ParameterPort(parameter: StringParameter(
                    "Track ID", "", .inputfield, "Draw the selected CoMotion track. Leave empty to draw the group."
                ))
            ),
            (
                "inputCoMotionFrame",
                NodePort<CoMotionFramePayload.Values>(
                    name: "Motion Frame", kind: .Inlet, description: "Detections and pose parameters from Motion Data"
                )
            ),
            (
                "inputCameraDistance",
                ParameterPort(parameter: FloatParameter(
                    "Camera Distance", 0, .inputfield, "Distance from the capture eye to the view pivot in scene units"
                ))
            ),
            (
                "inputDrawBoundingBox",
                ParameterPort(parameter: BoolParameter(
                    "Draw Bounding Box", false, .toggle, "Draw the bounds of the visible posed character"
                ))
            ),
            (
                "outputCameraLens",
                NodePort<[String: Float]>(
                    name: "Camera Lens", kind: .Outlet, description: "Authored CoMotion lens or full-clip and follow bounds for BVH framing"
                )
            ),
            (
                "outputCameraTransform",
                NodePort<simd_float4x4>(
                    name: "Camera Transform", kind: .Outlet, description: "World transform of the capture eye"
                )
            ),
        ] + BodyMeshPlaybackPorts.selectionInputs() + objectPorts
    }

    public override func stopExecution(renderer: GraphRenderer) throws
    {
        attemptedCameraURL = nil
        attemptedCameraRevision = nil
        sourceCamera = nil
        captureSpace.removeAll()
        characterDirectory = nil
        characters.removeAll()
        preparedModels.removeAll()
        activeModel = nil
        motionFrame = nil
        didReadMotionFrame = false
        lastSelection = nil
        boundingBox = nil
        try super.stopExecution(renderer: renderer)
    }

    public override func execute(
        renderer: GraphRenderer,
        executionInfo: GraphExecutionInfo,
        renderPassDescriptor: MTLRenderPassDescriptor,
        commandBuffer: MTLCommandBuffer
    ) throws
    {
        let distancePort: ParameterPort<Float> = port(named: "inputCameraDistance")
        let distance = distancePort.value ?? 0
        let position = inputPosition.value ?? .zero
        let scale = inputScale.value ?? .one
        let orientationLength = simd_length_squared(inputOrientation.value ?? BodyMeshIntrinsicCameraNode.defaultOrientation)
        guard distance.isFinite, distance >= 0, position.x.isFinite, position.y.isFinite, position.z.isFinite,
              scale.x.isFinite, scale.y.isFinite, scale.z.isFinite, scale.x > 0, scale.y > 0, scale.z > 0,
              orientationLength.isFinite, orientationLength > 0
        else
        {
            throw FabricError(
                .execution(.failed),
                severity: .recoverable,
                message: "Performer Stage requires a finite position, valid orientation, positive scale, and nonnegative camera distance."
            )
        }
        _ = evaluate(object: sceneObject, atTime: executionInfo.timing.time)
        let request = cameraSettings.withLock { $0 }
        let url = request.value.resolvedURL(relativeTo: graph?.fileReferenceBaseURL)
        var cameraError: Error?
        let cameraChanged = url != attemptedCameraURL || request.revision != attemptedCameraRevision
        if cameraChanged
        {
            let loaded = Result { try url.map(StageSourceCamera.init) }
            guard cameraSettings.withLock({ $0.revision == request.revision }) else { return }
            attemptedCameraURL = url
            attemptedCameraRevision = request.revision
            switch loaded
            {
                case let .success(camera): sourceCamera = camera
                case let .failure(error):
                    sourceCamera = nil
                    cameraError = error
            }
        }
        let lens: NodePort<[String: Float]> = port(named: "outputCameraLens")
        let cameraTransform: NodePort<simd_float4x4> = port(named: "outputCameraTransform")
        let loadError = prepareModels()
        selectModel()
        defer { updateBoundingBox() }
        do
        {
            try updateMotionFrame()
            let bvh = motionFrame?.bvh
            var placement = matrix_identity_float4x4
            if bvh == nil
            {
                placement = sourceCamera?.captureToStage ?? matrix_identity_float4x4
                placement.columns.3.z += distance
            }
            if captureSpace.localMatrix != placement { captureSpace.localMatrix = placement }
            cameraTransform.send(captureSpace.worldMatrix)
            if let bvh, let activeModel
            {
                // Frame both compatible slots so swapping characters never moves the camera.
                let selected = try activeModel.binding(bvh)
                var travel = selected.travel
                var tracked = selected.tracked
                for prepared in preparedModels.values
                {
                    guard case let .success(model) = prepared.renderable, model !== activeModel,
                          let binding = try? model.binding(bvh) else { continue }
                    travel = mergeBounds(travel, binding.travel)
                    tracked = mergeBounds(tracked, binding.tracked)
                }
                let anchor = bvh.sample.anchor
                tracked.min += anchor
                tracked.max += anchor
                lens.send(StageMotionFraming(travel: transformBounds(travel, captureSpace.worldMatrix),
                                             tracked: transformBounds(tracked, captureSpace.worldMatrix)).values)
            }
            else
            {
                lens.send(bvh == nil ? sourceCamera?.lens : nil)
            }
            if let activeModel, let motionFrame
            {
                let selection = BodyMeshFrameSelection(node: self, frameIndex: motionFrame.frameIndex)
                let trackPort: ParameterPort<String> = port(named: "inputTrackID")
                if lastSelection != selection || trackPort.valueDidChange
                {
                    let trackID = trackPort.value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    if let bvh, trackID.isEmpty { try activeModel.prepare(bvh) }
                    else
                    {
                        let people = trackID.isEmpty ? motionFrame.people : try motionFrame.people(forTrackID: trackID)
                        try activeModel.prepare(selection.select(people, confidence: \.confidence))
                    }
                    lastSelection = selection
                }
                try activeModel.encode(commandBuffer: commandBuffer)
            }
        }
        catch
        {
            lens.send(nil)
            activeModel?.clear()
            lastSelection = nil
            throw FabricError(.execution(.failed), severity: .recoverable, message: error.localizedDescription, underlyingError: error)
        }
        if let loadError = (motionFrame?.bvh == nil ? cameraError : nil) ?? loadError
        {
            throw FabricError(
                .execution(.failed), severity: .recoverable, message: loadError.localizedDescription, underlyingError: loadError
            )
        }
    }

    private func prepareModels() -> (any Error)?
    {
        let characterA: NodePort<PortValue> = port(named: "inputCharacterA")
        let characterB: NodePort<PortValue> = port(named: "inputCharacterB")
        let directory = graph?.fileReferenceBaseURL
        guard characters.isEmpty || characterDirectory != directory || characterA.valueDidChange || characterB.valueDidChange
        else { return nil }
        characterDirectory = directory

        var loadError: (any Error)?
        characters = [characterA.value, characterB.value].map { value in
            do
            {
                guard let reference = try CharacterReference(value: value) else { return nil }
                return CharacterSlot(url: try reference.fileURL(relativeTo: directory), overrides: reference.overrides)
            }
            catch
            {
                if loadError == nil { loadError = error }
                return nil
            }
        }
        let requestedURLs = Set(characters.compactMap { $0?.url })
        guard requestedURLs != Set(preparedModels.keys) else { return loadError }
        for url in preparedModels.keys where !requestedURLs.contains(url)
        {
            if let prepared = preparedModels.removeValue(forKey: url), case let .success(model) = prepared.renderable
            {
                captureSpace.remove(model.object)
            }
        }

        for case let character? in characters where preparedModels[character.url] == nil
        {
            let source = CharacterModelSource.source(for: character.url)
            let prepared = Result { try CharacterModelRenderable(context: context, model: source.load()) }
            preparedModels[character.url] = PreparedModel(source: source, renderable: prepared)
            switch prepared
            {
                case .success(let model):
                    model.object.visible = false
                    captureSpace.add(model.object)
                case .failure(let error):
                    if loadError == nil { loadError = error }
            }
        }
        return loadError
    }

    private func selectModel()
    {
        let indexPort: ParameterPort<Int> = port(named: "inputCharacterIndex")
        let index = indexPort.value ?? 0
        let character = characters.indices.contains(index) ? characters[index] : nil
        let model = character.flatMap { try? preparedModels[$0.url]?.renderable.get() }
        if activeModel !== model
        {
            activeModel?.object.visible = false
            activeModel = model
            lastSelection = nil
        }
        if let character { model?.setOverrides(character.overrides) }
    }

    private func updateMotionFrame() throws
    {
        let input: NodePort<CoMotionFramePayload.Values> = port(named: "inputCoMotionFrame")
        guard !didReadMotionFrame || input.valueDidChange else { return }
        didReadMotionFrame = true
        motionFrame = nil
        lastSelection = nil
        if let values = input.value, !values.isEmpty
        {
            motionFrame = try CoMotionFramePayload(values: values)
        }
        else
        {
            activeModel?.clear()
        }
    }

    private func updateBoundingBox()
    {
        let draw: ParameterPort<Bool> = port(named: "inputDrawBoundingBox")
        guard draw.value == true, sceneObject.visible, let bounds = activeModel?.captureBounds
        else
        {
            boundingBox?.visible = false
            return
        }
        let size = bounds.max - bounds.min
        guard size.x.isFinite, size.y.isFinite, size.z.isFinite, size.x > 0, size.y > 0, size.z > 0
        else
        {
            boundingBox?.visible = false
            return
        }

        let mesh: Mesh
        if let boundingBox { mesh = boundingBox }
        else
        {
            mesh = makeBoundingBox()
            captureSpace.add(mesh)
            boundingBox = mesh
        }
        let center = bounds.min + 0.5 * size
        if mesh.position != center { mesh.position = center }
        if mesh.scale != size { mesh.scale = size }
        mesh.visible = true
    }

    private func makeBoundingBox() -> Mesh
    {
        let corners: [SIMD3<Float>] = [
            [-0.5, -0.5, -0.5], [0.5, -0.5, -0.5], [0.5, 0.5, -0.5], [-0.5, 0.5, -0.5],
            [-0.5, -0.5, 0.5], [0.5, -0.5, 0.5], [0.5, 0.5, 0.5], [-0.5, 0.5, 0.5],
        ]
        let indices = [0, 1, 1, 2, 2, 3, 3, 0, 4, 5, 5, 6, 6, 7, 7, 4, 0, 4, 1, 5, 2, 6, 3, 7]
        let geometry = Geometry(context: context, primitiveType: .line)
        geometry.addAttribute(Float3BufferAttribute(defaultValue: .zero, data: indices.map { corners[$0] }), for: .Position)
        let material = BasicColorMaterial(context: context, color: [0.2, 0.9, 1, 1])
        material.depthWriteEnabled = false
        let mesh = Mesh(context: context, label: "Body Mesh Bounding Box", geometry: geometry, material: material)
        mesh.castShadow = false
        return mesh
    }
}
