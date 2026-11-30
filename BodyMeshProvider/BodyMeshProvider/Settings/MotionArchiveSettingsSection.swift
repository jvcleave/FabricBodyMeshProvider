import SwiftUI
import UniformTypeIdentifiers

struct MotionArchiveSettingsSection: View
{
    var acceptsBVH = false
    @State var archiveURL: URL?
    let storesAbsolutePath: Bool
    let selectArchive: (URL?) -> Void
    let setPathStorage: (Bool) -> Void

    @State private var isChoosingArchive = false

    var body: some View
    {
        Section(acceptsBVH ? "Motion Recording" : "Motion Archive")
        {
            if let archiveURL { Text(archiveURL.lastPathComponent) }
            Button(acceptsBVH ? "Choose Motion Recording" : "Choose Motion Archive", systemImage: "folder")
            {
                isChoosingArchive = true
            }
            if archiveURL != nil
            {
                Button(acceptsBVH ? "Clear Motion Recording" : "Clear Motion Archive", systemImage: "xmark.circle")
                {
                    archiveURL = nil
                    selectArchive(nil)
                }
            }
            StoreAbsolutePathToggle(isOn: storesAbsolutePath, update: setPathStorage)
        }
        .fileImporter(
            isPresented: $isChoosingArchive,
            allowedContentTypes: [
                .folder,
                UTType(filenameExtension: "messcapture", conformingTo: .package) ?? .package,
                UTType(filenameExtension: "bin") ?? .data,
            ] + (acceptsBVH ? [UTType(filenameExtension: "bvh") ?? .data] : [])
        ) { result in
            if case let .success(url) = result
            {
                let selectedURL = url.standardizedFileURL
                archiveURL = selectedURL
                selectArchive(selectedURL)
            }
        }
    }
}
