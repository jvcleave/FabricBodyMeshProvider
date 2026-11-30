import Fabric
import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct PerformerStageSettings: NodeSettings
{
    var sourceCameraUSDZ: URL?
    var storeAbsoluteCameraPath: Bool?

    func resolvedURL(relativeTo directory: URL?) -> URL?
    {
        BodyMeshProviderResources.resolveFileURL(sourceCameraUSDZ, relativeTo: directory)
    }

    func forSaving(relativeTo directory: URL?) -> Self
    {
        var saved = self
        saved.sourceCameraUSDZ = BodyMeshProviderResources.fileURLForSaving(
            sourceCameraUSDZ,
            relativeTo: directory,
            storeAbsolutePath: storeAbsoluteCameraPath == true
        )
        return saved
    }
}

struct PerformerStageSettingsView: View
{
    @State var cameraURL: URL?
    let storesAbsolutePath: Bool
    let selectCamera: (URL?) -> Void
    let setPathStorage: (Bool) -> Void
    @State private var isChoosingCamera = false

    var body: some View
    {
        Form
        {
            Section("Source Camera")
            {
                if let cameraURL { Text(cameraURL.lastPathComponent) }
                Button("Choose Source Camera USDZ…") { isChoosingCamera = true }
                if cameraURL != nil
                {
                    Button("Use Capture Camera")
                    {
                        cameraURL = nil
                        selectCamera(nil)
                    }
                    StoreAbsolutePathToggle(isOn: storesAbsolutePath, update: setPathStorage)
                }
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $isChoosingCamera, allowedContentTypes: [.usdz]) { result in
            if case let .success(url) = result
            {
                cameraURL = url.standardizedFileURL
                selectCamera(cameraURL)
            }
        }
    }
}
