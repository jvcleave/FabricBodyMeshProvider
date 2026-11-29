# New Features scene and Creator USDZ support

Build `New Features.fabric` from the [Character Switching example](../../../FabricScenes/Character%20Switching/Character%20Switching.fabric). One **Mocap Data** node plays a group recording. **Performer Stage** poses one instance of the selected USDZ for each accepted detection. Publish **Character Index**, **Maximum Bodies**, and a face color wired to a Fabric material. Open on a frame with several visible faces, through the source camera authored for the recording.

## Sample inputs

Use the four exports in `~/Desktop/SAMPLE_DATA` for local verification. Keep scene references portable when packaging the example.

| File | Role and observed contents |
| --- | --- |
| `frames.bin` | Sole motion source. The compact v3 header declares capacity for 48 people, 4,320 frames, 1920 × 1080 and 23.976 fps. At frame 167, five of six detections exceed the stage’s 0.18 confidence threshold for this example. The recording peaks at 20 on frame 4074, all above that threshold. Frame numbers here are zero-based. |
| `Estella.usdz` | Character A. The body has 21 authored region subsets, including Face (`skin.face`), Neck, and separate ears. Use the adjacent regions to check exactly which triangles receive the material. |
| `Estella2.usdz` | Character B. This export also has a mapped rig and the 21 regions, plus a Skeleton mesh and a Nerves group. If the outer surfaces look alike, give B its own inspector and copy the outer-mesh visibility settings from the [Nerves Visibility example](../../../FabricScenes/Nerves%20Visibility.fabric) to reveal the anatomy. |
| `BLACKPINK - 'How You Like That' DANCE PERFORMANCE VIDEO 04 - Mocap Scene.usdz` | Camera source. The stage contains a perspective camera at `/MocapScene/SourceCamera` with authored transform, lens, clipping and 1920 × 1080 source resolution. The stage and archive share the same frame rate and frame range. |

## 1. Play and swap the group

The core package and Xcode resolve CMCaptureKit at `6de4c09`. Compact v3 archives can declare eight or 48 people per frame. Full v2 archives and their shared frames retain the eight-person limit. Mocap Data sends all detections on **Mocap Frame**. The stage filters them using its **Confidence** and **Maximum Bodies** inputs. [Compact archive reader](https://github.com/jvcleave/CMCaptureKit/commit/6de4c09ecbabb04bcded04e670a24d9edcaf76d9)

| Verification in the Debug Fabric renderer | Result |
| --- | --- |
| Desktop recording, **Maximum Bodies** 48, **Confidence** 0.18 | The stage drew five Estella instances at frame 167. At frame 4074 it drew 20 distinct recorded poses at their recorded placements with both Estella and Estella2. |
| Character switching | Switching A/B/A at frame 4074 reproduced A’s original pixels. On the next two frames, switching to B and back to A drew 18 and 17 instances. Reducing **Maximum Bodies** to eight at the peak drew eight. |
| Capacity and compatibility | A generated compact v3 frame drew all 48 instances. The core reader rejected counts above each declared capacity. The stage rejected shared frames containing nine v2 or 49 v3 detections. Existing full v2 and eight-capacity v3 samples still rendered. |

Estella2 uses 594,541 vertices and 1,133,065 triangles across the model. Its largest part, `Nerves_brain`, has 161,249 vertices and 966,786 triangle indices. The group checks used the existing [character import limits](../../../README.md#performer).

## 2. Assign a material to Face

**Character Inspector** currently offers mesh and Nerves group visibility, plus visibility and replacement materials for USD material bindings. The plug-in pins MessUSDZImportKit at `bd7649db`. The prior importer probe at `0b5728c3` read Estella’s rig and 21 regions. Verify a region-capable importer revision with the plug-in, then carry its validated `creatorRegions` triangle membership into the character import. [Creator region contract](https://github.com/jvcleave/MessCharacterCreator/blob/7a29ea3b144f9019828622f4ebbdbb78911e6d99/docs/internal/architecture/EXPORT_FORMATS.md#usdz-material-regions)

Add a region material inlet to A’s inspector keyed by mesh path and stable region ID (`/Human/body`, `skin.face` for Estella). Carry the override on the inspector’s **Character** output. Draw the Face triangles once, using the same posed vertices as the rest of the body. Retain existing mesh visibility and material-binding overrides.

Wire a **Physical Material** to the new Face inlet and publish its **Base Color** as **Face Color**. Verify all visible A faces change together while the neck, ears and clothing retain their materials. Switch to B and check its own appearance. Switch back to A, disconnect the material to restore the underlying assignment, then reconnect, save and reopen. The [Character Inspector example](../../../FabricScenes/Character%20Inspector.fabric) shows the existing whole-material wiring.

## 3. Frame the performance with the USDZ camera

**Performer Stage Camera** currently takes **Camera Transform** from the stage and derives its projection from **Source Size** on Mocap Data. Use that wiring to check group playback while developing authored-camera support. The **Body Mesh USDZ Camera** described in the earlier plan was a prototype. [Stage camera ports](../../../README.md#performer-stage-camera) · [Importer probe and prototype notes](https://github.com/jvcleave/FabricBodyMeshProvider/blob/0a93bed5f91f906ab692938f7b7372628d3e65d8/docs/internal/todos/CREATOR_USDZ_SUPPORT_PLAN.md)

Read `/MocapScene/SourceCamera` from the BLACKPINK USDZ independently of either Performer. Verify the importer can return the transform, lens, clipping range and source resolution without preparing the baked performers. The earlier full-scene import measured about 1.1 GiB peak resident memory. Apply the authored projection and placement in Fabric’s coordinate system, with the capture-to-scene transform applied once. Compare center and edge performers against the source stage at 1920 × 1080 while seeking and switching A/B. The camera should hold its shot across each character swap.

## 4. Assemble and verify the example

Adapt a copy of **Character Switching**. Its two saved character sources reopen as **Performer** nodes with standalone **Visible** off and their **Character** wires intact. Select Estella and Estella2 on those nodes. For newly added Performers, turn **Visible** off. Leave each Performer’s motion archive unset and its **Mocap Frame** inlet unconnected so only the stage draws the group. [Performer settings](../../../README.md#performer)

| Source | Destination in the new scene |
| --- | --- |
| Estella Performer · **Character** | A’s **Character Inspector** → **Performer Stage · Character A** |
| Estella2 Performer · **Character** | **Performer Stage · Character B**, through B’s inspector if using anatomy visibility |
| **Mocap Data** · **Mocap Frame** from `frames.bin` | **Performer Stage · Mocap Frame** |

Disconnect the example’s frame-driven switch from the stage’s **Character Index** and publish that inlet for manual A/B selection. Publish **Maximum Bodies** on the stage and **Face Color** on A’s material. Keep the scene lighting and select the authored USDZ camera for the opening shot. Start with frame 167 and choose a visible body count that makes the faces and poses easy to read. Keep the 20-person peak accessible on the same timeline.

Run the [core tests](../../../README.md#tests), build the plug-in, and verify the graph in the workspace's Xcode Editor. Play, pause, seek backward and export a representative frame. Reopen the scene with its assets relocated together and check the published controls, pose, face boundary and camera in preview and export. Confirm existing [character examples](../../../README.md#use-in-fabric) still open. Keep the Desktop exports local during development and use reviewed distributable assets for the published example.

## Separate follow-ups

Direct playback of baked USDZ performers, per-performer casting and tracking, materials on USD groups such as Nerves, and soundtrack playback can follow independently. The [earlier plan](https://github.com/jvcleave/FabricBodyMeshProvider/blob/0a93bed5f91f906ab692938f7b7372628d3e65d8/docs/internal/todos/CREATOR_USDZ_SUPPORT_PLAN.md) records the importer measurements, one-frame visibility fixture and proposed coverage for those features.
