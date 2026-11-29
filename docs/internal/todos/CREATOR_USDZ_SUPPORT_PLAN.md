# New Features scene and Creator USDZ support

Build `New Features.fabric` from the [Character Switching example](../../../FabricScenes/Character%20Switching/Character%20Switching.fabric). One **CoMotion Data** node plays a group recording. **Body Mesh View** poses one instance of the selected USDZ for each accepted detection. Publish **Character Index**, **Maximum Bodies**, and a face color wired to a Fabric material. Open on a frame with several visible faces, through the source camera authored for the recording.

## Sample inputs

Use the four exports in `~/Desktop/SAMPLE_DATA` for local verification. Keep scene references portable when packaging the example.

| File | Role and observed contents |
| --- | --- |
| `frames.bin` | Sole motion source. The compact v3 header declares 48 people, 4,320 frames, 1920 × 1080 and 23.976 fps. Frame 167 has five poses at confidence 0.18 or higher. The recording peaks at 20 on frame 4074, all above that threshold. Frame numbers here are zero-based. |
| `Estella.usdz` | Character A. The body has 21 authored region subsets, including Face (`skin.face`), Neck, and separate ears. Use the adjacent regions to check exactly which triangles receive the material. |
| `Estella2.usdz` | Character B. This export also has a mapped rig and the 21 regions, plus a Skeleton mesh and a Nerves group. Check its appearance in Fabric. If the outer surfaces look alike, use the existing inspector visibility controls to make the anatomy visible on B. |
| `BLACKPINK - 'How You Like That' DANCE PERFORMANCE VIDEO 04 - Mocap Scene.usdz` | Camera source. The stage contains a perspective camera at `/MocapScene/SourceCamera` with authored transform, lens, clipping and 1920 × 1080 source resolution. The stage and archive share the same frame rate and frame range. |

## 1. Play and swap the group

Keep **CMCaptureKit** as the compact v3 reader. The plug-in currently pins 0.1.1. The earlier standalone reader probe decoded the 20-pose frame using revision `6de4c09`. Tag 0.1.2 also predates that change. Use the verified revision as the initial pin in the core package and Xcode resolution, then check it through the plug-in. Keep the full v2 reader at its original eight-person contract. [Candidate reader](https://github.com/jvcleave/CMCaptureKit/commit/6de4c09ecbabb04bcded04e670a24d9edcaf76d9)

- Accept both eight- and 48-capacity compact v3 archives. Carry each frame through **CoMotion Data**, shared-frame validation, the **Maximum Bodies** control, and character selection without truncating it at eight. Preserve old scenes' saved limits and confidence settings.
- Character USDZ imports now allow 512 MiB of source data. A 78.8 MiB character rendered with v2 and v3 motion. Estella2 (67,601,278 bytes) still reports an import capacity error. Its Nerves_brain and Nerves_peripheral meshes contain 161,249 and 102,800 source points respectively, above the importer’s 100,000-vertex limit per mesh. Evaluate geometry and decoded-memory limits with this rig before using it for the group swap.
- Connect Estella to **Character A** and Estella2 to **Character B**. At frame 4074, set **Maximum Bodies** to 48 and **Confidence** to 0.18. Verify that 20 instances take distinct recorded poses. Switch A/B/A while paused, then during playback. Each switch should preserve the frame, performer positions, and group placement.
- Exercise the actual capacity boundary with a small generated 48-pose frame. Check an eight-capacity v3 archive, full v2 playback and rejection of a frame whose pose count exceeds the archive’s declared capacity. The supplied recording covers the 20-person rendering case.

## 2. Assign a material to Face

Use the shared USDZ importer's validated `creatorRegions` triangle membership. The prior importer probe at `0b5728c3` read Estella's rig and 21 regions. Extend **Character Inspector** to identify the target by mesh path and stable region ID. Keep the assignment on the character reference and draw the selected triangles using the same posed vertices as the rest of the mesh. Preserve whole-mesh and material-binding controls for existing scenes. [Creator region contract](https://github.com/jvcleave/MessCharacterCreator/blob/7a29ea3b144f9019828622f4ebbdbb78911e6d99/docs/internal/architecture/EXPORT_FORMATS.md#usdz-material-regions)

Wire a Physical Material to A's **Face** input and publish its color. Verify all visible A faces change together while the neck, ears and clothing retain their materials. B keeps its own appearance when selected. Switch back to A, clear and reconnect the material, then save and reopen to check the override and its restoration.

## 3. Frame the performance with the USDZ camera

Read the camera from the BLACKPINK stage independently of the selected character. The previous plan described a working-tree **Body Mesh USDZ Camera** prototype. The merged plug-in has the source-framed **Body Mesh View Camera**. Start by checking which camera metadata the shared importer can expose without preparing the baked performers. Its earlier full-scene import measured about 1.1 GiB peak resident memory. [Importer probe and prototype notes](https://github.com/jvcleave/FabricBodyMeshProvider/blob/0a93bed5f91f906ab692938f7b7372628d3e65d8/docs/internal/todos/CREATOR_USDZ_SUPPORT_PLAN.md)

Apply the authored projection and placement in Fabric's coordinate system. Compare the framing of the same performers with the source stage at 1920 × 1080. Check center and edge performers while seeking and switching A/B. This comparison should catch applying a capture-to-scene offset twice. The camera should hold its shot across each character swap.

## 4. Assemble and verify the example

Place one motion source, two character references, A's face inspector and material, one Body Mesh View, the USDZ camera and scene lighting in the graph. Use frame 167 as the first candidate for the opening shot. Choose the starting frame and visible body count in the Editor so the faces and distinct poses read clearly. Keep the 20-person peak accessible on the same timeline.

Run the [core tests](../../../README.md#tests), build the plug-in, and verify the graph in the workspace's Xcode Editor. Play, pause, seek backward and export a representative frame. Reopen the scene with its assets relocated together and check the published controls, pose, face boundary and camera in preview and export. Confirm existing [character examples](../../../README.md#use-in-fabric) still open. Keep the Desktop exports local during development and use reviewed distributable assets for the published example.

## Separate follow-ups

Direct playback of baked USDZ performers, per-performer casting and tracking, materials on USD groups such as Nerves, and soundtrack playback can follow independently. The [earlier plan](https://github.com/jvcleave/FabricBodyMeshProvider/blob/0a93bed5f91f906ab692938f7b7372628d3e65d8/docs/internal/todos/CREATOR_USDZ_SUPPORT_PLAN.md) records the importer measurements, one-frame visibility fixture and proposed coverage for those features.
