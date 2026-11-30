# Node port reference

Port names match the labels in Fabric Editor. Start with the [plug-in guide](../README.md) for graph wiring and example scenes.

## Motion Data

| Port | Direction | Fabric type | Default or requirement | Description |
| --- | --- | --- | --- | --- |
| `Time` | Input | `Float` | Graph time when unconnected | Selects an archive frame by time in seconds. A connection sets the playback time directly. |
| `Loop` | Input | `Bool` | `true` | Wraps playback. Turn it off to hold the first or last frame outside the archive's range. |
| `Playback Rate` | Input | `Float` | `1` | Multiplies graph-time playback when `Time` is unconnected. Negative values play in reverse. |
| `Motion Frame` | Output | `Dictionary of Array of Float` | — | Carries a CoMotion detection frame or a Creator BVH joint pose and its motion metadata. |
| `Source Size` | Output | `Vector 2` | — | CoMotion source width and height. Empty for BVH. |

For a compact recording with a matching `tracks.bin`, the **Motion Frame** dictionary includes `trackingVersion` with value `[1]`. Each `track:<decimal ID>` key maps to a two-element array containing the zero-based pose index in this frame and a detection-match flag (0 or 1). The key preserves the full 64-bit track ID.

When a compact frame has a matched recorded face, `faceSample` contains the zero-based pose index, jaw opening, left blink, and right blink. The three weights range from 0 to 1. A frame without a paired face omits the field.

## Face Controls

| Port | Direction | Fabric type | Default | Description |
| --- | --- | --- | --- | --- |
| `Motion Frame` | Input | `Dictionary of Array of Float` | Connect Motion Data | Accepts the full motion frame. |
| `Jaw Strength` | Input | `Float` | `1` (range `0...3`) | Multiplies the recorded jaw weight. |
| `Blink Strength` | Input | `Float` | `1` (range `0...3`) | Multiplies each recorded eyelid weight independently. |
| `Motion Frame` | Output | `Dictionary of Array of Float` | — | Carries the same poses, identity, and timing, with adjusted facial weights clamped to 0–1. Body-only and BVH frames pass through. |

## Performer

| Port | Direction | Fabric type | Default or requirement | Description |
| --- | --- | --- | --- | --- |
| `Character` | Output | `String` | Bundled Default Human or selected USDZ | Supplies the model reference to Character Inspector or Performer Stage. |
| `Motion Frame` | Input | `Dictionary of Array of Float` | Optional | Receives a shared frame from Motion Data and uses it as the motion source. |
| `Time` | Input | `Float` | Graph time when unconnected | Selects a local archive frame by time in seconds. |
| `Loop` | Input | `Bool` | `true` | Wraps local archive playback. Turn it off to hold the endpoint poses. |
| `Playback Rate` | Input | `Float` | `1` | Multiplies graph-time playback for the local archive when `Time` is unconnected. |
| `Confidence` | Input | `Float` | `0.2` (range `0.05...1`) | Filters detections by confidence. |
| `Maximum Bodies` | Input | `Int` | `1` (range `1...48`) | Limits the character instances to the highest-confidence detections. |
| `Visible` | Input | `Bool` | `true` | Shows or hides the character and all its instances. |
| `Render Order` | Input | `Int` | `0` | Inherited Fabric input, reserved on this node. |
| `Position` | Input | `Vector 3` | `(0, 0, 0)` | Places the character in world units. |
| `Scale` | Input | `Vector 3` | `(1, 1, 1)` | Scales the character along each axis. |
| `Orientation` | Input | `Vector 4` | `(0, 0, 0, 1)` | Orients the character using an `(x, y, z, w)` quaternion. |
| `Detected Bodies` | Output | `Int` | — | Number of detections in the current motion frame before filtering. |
| `Output Bodies` | Output | `Int` | — | Number of detections used to pose character instances. |
| `Current Frame` | Output | `Int` | — | Zero-based index of the selected motion frame. |
| `Frame Rate` | Output | `Float` | — | Encoded frame rate of the active motion source. |
| `Frame Count` | Output | `Int` | — | Total frame count of the active motion source. |
| `Duration` | Output | `Float` | — | Duration of the active motion source in seconds. |
| `Frame Available` | Output | `Bool` | — | True when `Output Bodies` is greater than zero. |
| `Source Size` | Output | `Vector 2` | — | Encoded source width and height. Connect it to Body Mesh Intrinsic Camera. |

## Character Inspector

| Port | Direction | Fabric type | Default or requirement | Description |
| --- | --- | --- | --- | --- |
| `Character` | Input | `Virtual` | Connect a Character output | Accepts a USDZ file reference from an asset or the result of another inspector. |
| `<Mesh> Visible` | Input | `Bool` | `true` (expose in Settings) | Controls every surface on the selected mesh. |
| `Nerves Visible` | Input | `Bool` | `true` (expose in Settings) | Controls the meshes under the selected USD Nerves group. |
| `<Material> Material Visible` | Input | `Bool` | `true` (expose in Settings) | Controls every surface bound to the selected USD material. A surface draws when its group, mesh and material are all visible. |
| `<Material> Material` | Input | `Material` | Expose in Settings, then wire a Fabric material | Replaces the material on every surface bound to the selected USD material. An empty inlet uses the incoming character's material choice. |
| `<Region> Material` | Input | `Material` | Expose a region in Settings, then wire a Fabric material | Replaces the material on the selected region’s triangles. The scene identifies the region by mesh path and stable region ID. |
| `Character` | Output | `Virtual` | — | Sends the USDZ reference and its overrides to Performer Stage or another inspector. |

## Performer Stage

| Port | Direction | Fabric type | Default or requirement | Description |
| --- | --- | --- | --- | --- |
| `Character A` | Input | `Virtual` | Connect a Character output for index `0` | Accepts a USDZ file reference from an asset or a character with inspector overrides. |
| `Character B` | Input | `Virtual` | Connect a Character output for index `1` | Optional second character slot with the same accepted values as `Character A`. |
| `Character Index` | Input | `Int` | `0` (range `0...1`) | Selects `Character A` at `0` or `Character B` at `1`. |
| `Track ID` | Input | `String` | Empty for the group | Selects one persistent CoMotion track by its decimal ID. |
| `Motion Frame` | Input | `Dictionary of Array of Float` | Connect Motion Data | Supplies the detections and poses for the selected character. |
| `Camera Distance` | Input | `Float` | `0` (nonnegative) | Sets the distance from the capture eye to the view pivot in scene units. |
| `Draw Bounding Box` | Input | `Bool` | `false` | Draws the posed bounds of the visible character meshes. |
| `Confidence` | Input | `Float` | `0.2` (range `0.05...1`) | Filters detections from the incoming frame by confidence. |
| `Maximum Bodies` | Input | `Int` | `1` (range `1...48`) | Limits the character instances to the highest-confidence detections. |
| `Visible` | Input | `Bool` | `true` | Shows or hides the view in the scene. |
| `Render Order` | Input | `Int` | `0` | Inherited Fabric input, reserved on this node. |
| `Position` | Input | `Vector 3` | `(0, 0, 0)` | Places the view pivot in world units. |
| `Scale` | Input | `Vector 3` | `(1, 1, 1)` | Scales the view along each axis. Each factor must be positive. |
| `Orientation` | Input | `Vector 4` | `(0, 0, 0, 1)` | Orients the view using an `(x, y, z, w)` quaternion. |
| `Camera Lens` | Output | `Dictionary of Float` | Authored CoMotion camera or a BVH take | Sends vertical field of view in degrees, aperture aspect ratio, near and far clipping distances in meters, and source pixel width and height for CoMotion, or world-space path and follow bounds for BVH. |
| `Camera Transform` | Output | `Transform` | — | World transform of the capture eye. Connect it to Performer Stage Camera to follow the view. |

## Performer Stage Camera

| Port | Direction | Fabric type | Default or requirement | Description |
| --- | --- | --- | --- | --- |
| `Framing` | Input | `String` | `Auto` | For BVH, choose **Frame All** or **Follow Character**. CoMotion uses capture framing. |
| `Camera Lens` | Input | `Dictionary of Float` | Optional | Uses the stage’s authored CoMotion lens or BVH framing bounds. |
| `Camera Transform` | Input | `Transform` | Optional | Sets the camera's world transform from Performer Stage. With CoMotion, an empty inlet uses the camera's local pose. BVH framing uses the bounds from Camera Lens. |
| `Source Size` | Input | `Vector 2` | `(1920, 1080)` | Encoded source width and height used to calculate the field of view. |
| `Orientation` | Input | `Vector 4` | `(0, 0, 0, 1)` | Local camera orientation as an `(x, y, z, w)` quaternion. |
| `Scale` | Input | `Vector 3` | `(1, 1, 1)` | Local camera scale along each axis. |
| `Position` | Input | `Vector 3` | `(0, 0, 0)` | Local camera position in world units. |
| `Visible` | Input | `Bool` | `true` | Sets the camera object's visibility flag. Fabric selects the active camera by scene order. |
| `Render Order` | Input | `Int` | `0` | Inherited Fabric input, reserved on this node. |

## Body Mesh Provider

| Port | Direction | Fabric type | Default or requirement | Description |
| --- | --- | --- | --- | --- |
| `Time` | Input | `Float` | Graph time when unconnected | Playback position in seconds. When connected, this value is authoritative and `Playback Rate` is ignored. |
| `Loop` | Input | `Bool` | `true` | Wraps playback to the beginning when it reaches the end of the asset. When disabled, playback holds the first or last frame. |
| `Playback Rate` | Input | `Float` | `1` | Multiplies graph-time playback speed when `Time` is unconnected. Use values below `1` for slower playback, values above `1` for faster playback, or a negative value to play in reverse. |
| `Confidence` | Input | `Float` | `0.2` (range `0.05...1`) | Minimum confidence required for a detected body to be included. |
| `Maximum Bodies` | Input | `Int` | `1` (range `1...48`) | Maximum number of highest-confidence bodies merged into the geometry. |
| `Primitive` | Input | `String` | `Triangle` | Selects `Point`, `Line`, `Line Strip`, `Triangle`, or `Triangle Strip`. |
| `Geometry` | Output | `Geometry` | — | Selected bodies merged into one indexed Satin geometry. Connect this to Fabric's Mesh node. |
| `Detected Bodies` | Output | `Int` | — | Number of bodies stored in the current frame before confidence filtering. |
| `Output Bodies` | Output | `Int` | — | Number of bodies included after confidence filtering and the `Maximum Bodies` limit. |
| `Current Frame` | Output | `Int` | — | Zero-based archive frame represented by the current geometry. |
| `Frame Rate` | Output | `Float` | — | Native frame rate encoded in the selected asset. |
| `Frame Count` | Output | `Int` | — | Total number of frames in the selected asset. |
| `Duration` | Output | `Float` | — | Total asset duration in seconds. |
| `Frame Available` | Output | `Bool` | — | `true` when at least one body passes filtering for the current frame. |
| `Source Size` | Output | `Vector 2` | — | Encoded source width and height. Connect this to `Body Mesh Intrinsic Camera` for source-matched framing. |

## Body Mesh Intrinsic Camera

| Port | Direction | Fabric type | Default or requirement | Description |
| --- | --- | --- | --- | --- |
| `Source Size` | Input | `Vector 2` | `(1920, 1080)` | Encoded source width and height. Connect the provider's `Source Size` output here. |
| `Orientation` | Input | `Vector 4` | `(0, 0, 0, 1)` | Camera orientation as an `(x, y, z, w)` quaternion. The identity orientation looks along Fabric's negative Z axis. |
| `Scale` | Input | `Vector 3` | `(1, 1, 1)` | Scales the camera view along each axis. |
| `Position` | Input | `Vector 3` | `(0, 0, 0)` | Camera position in world units. Generated body meshes are calibrated with the camera at the origin. |
| `Visible` | Input | `Bool` | `true` | Sets the camera object's visibility flag. Fabric selects the active camera by scene order. |
| `Render Order` | Input | `Int` | `0` | Inherited Fabric input, reserved on this node. |

## Body Mesh View Group

| Port | Direction | Fabric type | Default or requirement | Description |
| --- | --- | --- | --- | --- |
| `Position` | Input | `Vector 3` | `(0, 0, 0)` | Places the group pivot in world units. |
| `Orientation` | Input | `Vector 4` | `(0, 0, 0, 1)` | Orients the group using an `(x, y, z, w)` quaternion. |
| `Scale` | Input | `Float` | `1` (positive) | Scales the group uniformly. |
| `Camera Distance` | Input | `Float` | `0` (nonnegative) | Sets the distance from the source camera to the group pivot in scene units. |
| `<Published port>` | Input or Output | Matches the inner port | Publish a port inside the group | Exposes the published name, direction, and type on the group node. |
