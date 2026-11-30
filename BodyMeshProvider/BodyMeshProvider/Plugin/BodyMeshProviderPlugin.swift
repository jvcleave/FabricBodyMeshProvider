import Fabric
import Foundation

/// Entry point discovered when Fabric loads the plug-in bundle.
public final class BodyMeshProviderPlugin: NSObject, FabricPlugin
{
    public static func pluginDidLoad(bundle: Bundle) {}

    public static func pluginWillUnload() {}

    public static func additionalNodeClasses() -> [Node.Type]
    {
        [
            BodyMeshProviderNode.self,
            BodyMeshCharacterNode.self,
            BodyMeshIntrinsicCameraNode.self,
            CoMotionDataNode.self,
            FaceControlsNode.self,
            BodyMeshViewNode.self,
            BodyMeshCharacterAssetNode.self,
            CharacterInspectorNode.self,
            BodyMeshSceneViewNode.self,
            BodyMeshViewCameraNode.self,
        ]
    }
}
