import Fabric
import Satin

/// Saved asset nodes supplied a model reference without drawing a standalone character.
public final class BodyMeshCharacterAssetNode: BodyMeshCharacterNode
{
    override class var defaultsToStandalone: Bool { false }

    public override class func registerPorts(context: Context) -> [(name: String, port: Fabric.Port)]
    {
        let ports = super.registerPorts(context: context)
        for (name, port) in ports where name == "inputVisible"
        {
            (port.parameter as? BoolParameter)?.value = false
        }
        return ports
    }
}
