# Eteru VFX · SunneV · #506

The atlas contains 36 RGBA tiles for 2.080 seconds. Source renderer is WebGL 2.
Open the README in each target directory. The supplied unlit shaders play
baked views on a UV-mapped plane. Orient the plane to the game camera.
The camera path, geometry, material, wind and lighting were baked at export.
These playback shaders do not reproduce the original 3D simulation.

Keep the PNG in sRGB with straight alpha, clamp addressing, bilinear filtering,
no mipmaps and no import scaling. The grid runs from the top left across each row.
Each tile includes a 2-pixel gutter on all sides. See effect.json for the
timeline and project.json (or document.vfx.json for Creative compositions) for the source editor settings.

Shader templates and playback code by SunneV, SPDX-License-Identifier Apache-2.0.
