import SwiftUI
import UniformTypeIdentifiers

struct CharacterModelSettingsView: View
{
    let settings: CharacterModelSettings
    let usesDefaultHuman: Bool
    let addInspector: (() -> Void)?
    let selectModel: (URL?) -> Void
    let selectArchive: (URL?) -> Void
    let setModelPathStorage: (Bool) -> Void
    let setArchivePathStorage: (Bool) -> Void

    var body: some View
    {
        Form
        {
            CharacterModelSettingsSection(
                modelURL: settings.characterModelURL,
                usesDefaultHuman: usesDefaultHuman,
                storesAbsolutePath: settings.storeAbsoluteModelPath == true,
                selectModel: selectModel,
                setPathStorage: setModelPathStorage
            )
            Button("Add Character Inspector", systemImage: "slider.horizontal.3") { addInspector?() }
                .disabled(addInspector == nil)
            MotionArchiveSettingsSection(
                archiveURL: settings.motionArchiveURL,
                storesAbsolutePath: settings.storeAbsoluteArchivePath == true,
                selectArchive: selectArchive,
                setPathStorage: setArchivePathStorage
            )
        }
        .formStyle(.grouped)
    }
}

struct CharacterModelSettingsSection: View
{
    @State var modelURL: URL?
    @State var usesDefaultHuman: Bool
    let storesAbsolutePath: Bool
    let selectModel: (URL?) -> Void
    let setPathStorage: (Bool) -> Void

    @State private var isChoosingModel = false

    var body: some View
    {
        Section("Character Model")
        {
            Text(modelURL?.lastPathComponent ?? (usesDefaultHuman ? "Default Human" : "No model selected"))
            Button("Choose Character Model", systemImage: "folder")
            {
                isChoosingModel = true
            }
            if modelURL != nil || !usesDefaultHuman
            {
                Button(
                    "Use Default Human",
                    systemImage: "person"
                )
                {
                    modelURL = nil
                    usesDefaultHuman = true
                    selectModel(nil)
                }
            }
            StoreAbsolutePathToggle(isOn: storesAbsolutePath, update: setPathStorage)
        }
        .fileImporter(isPresented: $isChoosingModel, allowedContentTypes: [.usdz]) { result in
            if case let .success(url) = result
            {
                let selectedURL = url.standardizedFileURL
                modelURL = selectedURL
                selectModel(selectedURL)
            }
        }
    }
}

struct StoreAbsolutePathToggle: View
{
    @State var isOn: Bool
    let update: (Bool) -> Void

    var body: some View
    {
        Toggle("Store Absolute Path", isOn: Binding(
            get: { isOn },
            set: { newValue in
                isOn = newValue
                update(newValue)
            }
        ))
        .help("Keep pointing to this location when the scene moves.")
    }
}
