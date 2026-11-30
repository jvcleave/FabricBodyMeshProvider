# Recorded face playback

Motion Data and Performer's local CoMotion picker load Creator's optional v1 `face-track.plist` beside a compact `frames.bin`. The reader checks the capture ID, generation, pose digest, frame count, per-frame detection index, and summary counts. A paired sample stays on its original pose through confidence sorting and track-ID selection. Unpaired frames clear the expression. Creator's held and releasing weights are already evaluated in the recording.

Face Controls scales the three recorded weights before the renderer applies them. A shared blink multiplier preserves independent eyelids. The optional `faceSample` field and the port contract are in the [node reference](../../../Documentation/NodePorts.md#face-controls).

## Target data

The [target preparation tool](../../../Tools/prepare-hm08-face-units.py) takes the Creator MPFB `base.obj`, the Faceunits 01 directory containing `jawOpen.target`, `eyeBlinkLeft.target`, and `eyeBlinkRight.target`, and an output file. It maps their sparse displacements to Creator's triangulated body and records which UV splits share a source vertex. The output is [HM08FaceUnits.json](../../../BodyMeshProvider/BodyMeshProvider/Character/HM08FaceUnits.json). The source targets are by Mika Suominen, CC0. [Faceunits 01](https://www.makehumancommunity.org/assets/assetpacks/faceunits01.html)

The importer matches the triangle and UV layout of `/Human/body` before binding these targets. It applies Creator's default scale of 0.10676 meters per MPFB unit and computes normal deltas from the imported character's bind positions. The Metal kernel applies weighted position and normal deltas before skeletal skinning. Alternate proxy topologies require their own target mapping.

## Verification

The [Face Capture Strength example](../../../README.md#face-capture-strength-sample) uses the supplied 30 fps recording. Frame 180 exercises both eyelids, frame 219 exercises the jaw, and frame 935 pairs the face with the second-highest-confidence body among four visible people. Checks covered paused gain edits, clamping, rewinding, looping, and preview versus single-frame export. The source recording and camera USDZ are local sample assets.
