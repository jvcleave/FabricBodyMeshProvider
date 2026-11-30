# Body Mesh Provider for Fabric

Record motion in **MessCharacterCreator** and play it back in [Fabric](https://github.com/Fabric-Project/Fabric) on macOS with **Body Mesh Provider**. Animate a rigged USDZ character from a BVH take, cast different models on individual dancers in a CoMotion recording, or send animated body geometry to Fabric’s Mesh node.

## Play the first example

1. In Fabric Editor with the plug-in installed, open [Character-sample.fabric](FabricScenes/Character-sample.fabric) and play the graph. The bundled **Default Human** follows a 24-second CoMotion recording. The model, recording, light, and camera are included.
2. Open **Performer → Settings → Choose Character Model** and select a mapped Human USDZ exported from MessCharacterCreator. The new character follows the same recording. **Use Default Human** restores the original model.
3. To try two models, open [Character Switching.fabric](FabricScenes/Character%20Switching/Character%20Switching.fabric). Both models are included. Change **Frames per Character** in **Published** to set how often they swap while the motion continues.

For installation, see [Build and install](#build-and-install). For inlet types, defaults, ranges, and output values, see the [node port reference](Documentation/NodePorts.md).

## Use your own recording

<a id="mocap-data"></a>

### Motion Data

Add **Motion Data** from **Utility**, open **Settings → Choose Motion Recording**, and select your export. One **Motion Frame** outlet can drive several Performers or stages in sync.

| Motion source | What you can do in Fabric |
| --- | --- |
| MessCharacterCreator Motion Clip Session (`.bvh`) | Animate one mapped Human with the take’s joint motion and root travel. The target keeps its own bone lengths. |
| Compact CoMotion v3 (`.messcapture`, a folder containing `frames.bin`, or the pose `.bin` file) | Play a group recording. Compact archives have capacity for 8 or 48 people per frame. A matching `tracks.bin` beside `frames.bin` lets you follow individuals by ID. |
| Full CoMotion v2 (`.bin` or a folder containing `frames.bin`) | Animate characters from the recorded poses, or reproduce the recorded body shapes with **Body Mesh Provider**. Full archives hold up to 8 people per frame. |

Playback follows graph time. Use **Loop** and **Playback Rate** on Motion Data, or connect a time source in seconds to **Time** for scrubbing or synchronization. A connected **Time** sets the playback position directly. Older graphs reopen their **Mocap Data** nodes as **Motion Data**.

### Face Controls

For a capture recorded with **Capture Face** enabled in MessCharacterCreator, keep `face-track.plist` beside its original `frames.bin`. Motion Data reads the recorded jaw opening and independent left and right blinks. Connect **Motion Frame** directly to **Performer** or **Performer Stage** for playback at recorded strength, or insert **Face Controls** from **Utility** to adjust it.

**Jaw Strength** scales mouth opening. **Blink Strength** scales each eyelid's own measurement, preserving winks. Both start at **1×** and accept **0×–3×**. At **0×** that channel returns to the model's resting expression. The result stops at the fully authored expression. Both inlets can be published or driven by other Fabric nodes, including while paused.

The face stays with its matched body when the stage sorts, filters, or casts people. Frames without a matched face use the resting expression. The plug-in supplies the three Faceunits 01 targets for **Default Human** and mapped characters using its HM08 body topology and UV layout, including **Otis**. Other body topologies play skeletal motion. The targets are by [Mika Suominen](https://www.makehumancommunity.org/assets/assetpacks/faceunits01.html), distributed under [CC0](https://creativecommons.org/publicdomain/zero/1.0/).

### Performer

For one character, connect **Motion Data → Motion Frame** to **Performer → Motion Frame**. Add a light for the character’s materials and choose a camera for the shot. Performer starts with Default Human. Its **Settings** lets you select another character or open a CoMotion archive directly. Use Motion Data for BVH clips.

Performer accepts mapped MessCharacterCreator Human USDZs, including exports containing only visible skinned parts, such as Rebecca’s skeleton and wings. A character file can be up to 512 MiB, with up to 250,000 vertices per mesh and 1,500,000 triangle indices per mesh part. Default Human uses the MakeHuman Community’s MPFB base mesh and GameEngine rig. [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/)

### Performer Stage

Use **Performer Stage** to place a group, switch its character, or assign a model to a specific person.

1. Connect **Performer → Character** to the stage’s **Character A**. Turn off **Visible** on the source Performer so only the stage draws that model.
2. Connect **Motion Data → Motion Frame** to the stage’s **Motion Frame**. For a CoMotion group, raise **Maximum Bodies** from its default of 1 and adjust **Confidence** to choose which detections to draw.
3. To switch models, connect a second Performer to **Character B**, with its standalone **Visible** off as well. **Character Index** selects A at `0` or B at `1`. Every selected person on that stage wears the active model.

To cast two dancers at once, use **two stages sharing the same Motion Data**. Give each stage its own character and enter the dancer’s decimal **Track ID**. Motion Data checks that the recording’s `tracks.bin` belongs to its `frames.bin`. A stage draws its assigned character whenever that track is present and passes **Confidence**. Leave **Track ID** blank for group playback. IDs belong to the recording.

### Performer Stage Camera

| Shot | Wiring and settings |
| --- | --- |
| CoMotion capture framing | Connect **Performer Stage → Camera Transform** and **Motion Data → Source Size** to the matching inlets on **Performer Stage Camera**. |
| Camera from a MessCharacterCreator MOCAP SCENE USDZ | In **Performer Stage → Settings → Choose Source Camera USDZ…**, select the scene exported for this recording. Connect the stage’s **Camera Transform** and **Camera Lens** to the camera. Fabric uses the exported placement, field of view, and clipping range. |
| BVH take | Connect the stage’s **Camera Lens** to **Performer Stage Camera**. **Auto** or **Frame All** holds a fixed shot covering the whole path. **Follow Character** follows the pelvis. Both modes account for the models in A and B. |

### Character Inspector

Insert **Character Inspector** between a Performer’s **Character** output and a stage slot. With the graph running, **Performer → Settings → Add Character Inspector** wires it into a single direct stage connection. You can also add the inspector from **Utility** and wire it yourself.

In the inspector’s **Settings**, select a mesh or material to expose a visibility inlet. **Group Nerves** exposes one toggle for the whole nervous system on models that contain it. Under **Material Regions**, expand a mesh and select a region such as **Face**. Connect a Fabric material to the resulting **Face Material** inlet to change just those triangles. Each stage slot can have its own inspector, even when both slots use the same USDZ.

### Body Mesh Provider

To work with Fabric geometry, add **Body Mesh Provider** from **Geometry** and use **Settings → Choose Asset Folder** to select a folder containing `frames.bin`. Connect **Geometry** to Fabric’s **Mesh** node and attach a material. **Confidence** and **Maximum Bodies** control which bodies are combined in the output. **Detected Bodies**, **Output Bodies**, and **Current Frame** show what the node is drawing.

Full v2 recordings reconstruct the recorded shape and pose. Use a Satin material that supports skinning for GPU rendering. Compact v3 recordings pose Default Human and publish its deformed geometry. [Geometry ports](Documentation/NodePorts.md#body-mesh-provider)

### Body Mesh Intrinsic Camera

For a geometry graph, connect the provider’s **Source Size** to **Body Mesh Intrinsic Camera → Source Size**. This camera uses the recording dimensions to reproduce the capture framing when the viewport changes. Older scenes may use **Body Mesh View Group** to move this camera, geometry, and lights together.

![Four body meshes framed by Body Mesh Intrinsic Camera](Documentation/Images/body-mesh-provider-four-body-camera.png)

<a id="use-in-fabric"></a>

## Example scenes

### Scenes with assets included

| Scene | Try it |
| --- | --- |
| [Character sample](FabricScenes/Character-sample.fabric) | Play Default Human against the included CoMotion archive, then select another character. |
| [Character Switching](FabricScenes/Character%20Switching/Character%20Switching.fabric) | Switch two models on one recording. In **Published**, **Camera View** selects a following or fixed camera. |
| [Character Inspector](FabricScenes/Character%20Inspector.fabric) | Set **Character Index** to `1` for the inspected model. Toggle **Gun Visible** or change **Body Color**. Select `0` for the authored model. |
| [Geometry sample](FabricScenes/Sample.fabric) | Follow the **Geometry** wire into a Fabric Mesh and try a different material. |
| [Camera sample](FabricScenes/Camera-sample.fabric) | See how **Source Size** drives the intrinsic camera. To recreate the four-body image above, unpack the [four-performer archive](https://github.com/jvcleave/FabricBodyMeshProvider/releases/download/1.0/C00F9E45-6C83-4760-A700-BBF2A37D0380.zip) and select its folder on Body Mesh Provider. |

### Scenes that use your local exports

The following graphs are included in [FabricScenes](FabricScenes). Place the named assets beside the graph or in the indicated subfolder. For the two BLACKPINK examples, the camera file is `BLACKPINK - 'How You Like That' DANCE PERFORMANCE VIDEO 04 - Mocap Scene.usdz`.

#### Face Capture Strength sample

[Face Capture Strength](FabricScenes/Face%20Capture%20Strength.fabric) loops seconds **6–11** of the supplied face capture on Default Human. In **Published**, try **Jaw Strength** at **1.5** and **Blink Strength** at **1**, or pause and move one slider. The stage uses the camera from the matching Mocap Scene USDZ.

Place the original `frames.bin`, `face-track.plist`, and `Right Wing Watch - Kenneth Copeland healed viewers of the coronavirus through 02 - Mocap Scene.usdz` in `Face Capture Assets/` beside the graph. To try your own recording, choose it on Motion Data and select its matching source camera in Performer Stage Settings.

#### BLACKPINK Tracked Duet sample

[BLACKPINK Tracked Duet](FabricScenes/BLACKPINK%20Tracked%20Duet.fabric) loops 16 seconds starting 72 seconds into the recording. Teal Otis follows track **9** and winged Rebecca follows track **19**, even when the dancers change order in the pose data. Pause and change **Rebecca Track ID** to **14** in **Published** to see the same model take another dancer’s pose.

Place the matching `frames.bin` and `tracks.bin`, `Otis.usdz`, `Rebecca 01.usdz`, and the camera USDZ in `Tracked Duet Assets/`.

#### Otis BVH Playback sample

[Otis BVH Playback](FabricScenes/Otis%20BVH%20Playback.fabric) shows the take’s root travel through a fixed orthographic camera. Place `Otis.usdz` and `Motion Clip Session 19.bvh` beside the graph. **Full Turn (seconds)** starts at zero so you can see the facing direction from the take.

#### Otis Region Map sample

[Otis Region Map](FabricScenes/Otis%20Region%20Map.fabric) assigns a different material to each of Otis’s 22 body regions. Open **Region Map** to see the named materials wired to the inspector. **Color Cycle (seconds)** controls the palette and **Full Turn (seconds)** controls the rotation. Place `Otis.usdz` beside the graph.

#### New Features sample

[New Features](FabricScenes/New%20Features.fabric) switches the whole group between Estella and Estella2 every 600 rendered frames. Change **Frames per Character** to adjust that interval or **Face Color** to recolor Estella’s faces. Place `frames.bin`, `Estella.usdz`, `Estella2.usdz`, and the camera USDZ in `New Features Assets/`.

#### Nerves Visibility sample

[Nerves Visibility](FabricScenes/Nerves%20Visibility.fabric) exposes **Nerves Visible** and **Skeleton Visible** as separate published controls. Place `Estella2.usdz` beside the graph. It uses the motion archive included in `Character Switching/`.

### Asset paths

Keep a scene and its asset folders together when moving them. With **Store Absolute Path** off, the plug-in saves relative references to assets inside the scene directory. Assets elsewhere use absolute paths. Enable **Store Absolute Path** to keep pointing to a fixed location when you move the scene.

## Build and install

The plug-in targets Apple silicon and macOS 15.6 or newer. Building requires Xcode with a Swift 6.2 or newer toolchain and read access to the private MessUSDZImportKit and CMCaptureKit packages. The [JVC Fabric Plug-ins workspace](https://github.com/jvcleave/JVC_FABRIC_PLUGINS#clone-and-build) pins compatible revisions and builds Fabric Editor with the plug-ins embedded.

To build Body Mesh Provider on its own, keep the compatible `Fabric/` and `BodyMeshProvider/` checkouts beside each other, or pass `FABRIC_SOURCE_ROOT` to `xcodebuild` as a build setting. Run this command from the plug-in repository root.

```sh
xcodebuild \
  -project BodyMeshProvider/BodyMeshProvider.xcodeproj \
  -scheme BodyMeshProvider \
  -configuration Debug \
  -destination 'platform=macOS' \
  build
```

The standalone build installs an ad-hoc signed bundle at `~/Library/Application Support/Fabric/Plugins/BodyMeshProvider.fabricplugin`. Build Fabric Editor in the same configuration and restart it to discover the plug-in.

### Tests

Run the core package tests from the plug-in repository root. They exercise the included recording and any additional archives you place in [SampleData](SampleData/README.md).

```sh
swift test --package-path BodyMeshProviderCore
```

For archive contracts, implementation plans, and renderer verification, see the [internal documentation index](docs/internal/INTERNAL_DOCUMENTATION.md).
