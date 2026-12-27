# Eteru VFX #506 · Godot 4.x

1. Place effect.gdshader, play.gd and the root-level atlas.png in your Godot project.
2. Use a MeshInstance3D with a QuadMesh. Set Material Override to a new ShaderMaterial.
3. Assign effect.gdshader to the material and atlas.png to its Atlas parameter.
4. Attach play.gd to the MeshInstance3D. Put a Camera3D in front of the quad and run the scene.

The script duplicates the material so each instance owns its clock. Set playing
to false for pause, call seek(seconds) for a timeline, and restart() for replay.
You can also animate the age_seconds uniform directly without the script.
A take lasts 2.08000000 s. Looping wraps the last tile into the first. A one-shot
holds the last tile. Interpolate Frames blends temporal samples in premultiplied
space and restores straight color before the blend_mix stage.

The plane shows a baked view of the effect. Use the original texture resolution
(3072 × 3072 px), lossless import, sRGB color, straight alpha and no mipmaps.
Keep the 2 px per-edge gutter. All 36 frames are read left-to-right, top-to-bottom.
You can turn off shadow casting on the MeshInstance3D for a floating light effect.
