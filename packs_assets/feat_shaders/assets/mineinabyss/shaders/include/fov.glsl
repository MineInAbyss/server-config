#ifndef MINEINABYSS_FOV_GLSL
#define MINEINABYSS_FOV_GLSL

#include <minecraft:globals.glsl>

// ProjMat[1][1] at the FOV 70 that PlaneLayout.DEFAULT_FOV lays the overlay out for, 1 / tan(35 deg)
const float MIA_FOV70_FOCAL = 1.4281480;
// Overlays.kt snaps the overlay camera's x/z to (n + 0.5) / MIA_GRID, keep FOV_GRID in sync
const float MIA_GRID = 64.0;
// Overlay content sits at most a few blocks from the camera, this also bounds how much of the world gets rescaled
const float MIA_RADIUS = 6.0;

bool mia_overlay_camera() {
    // CameraOffset is floor(cameraPos) - cameraPos
    vec2 phase = fract(-CameraOffset.xz * MIA_GRID);
    return all(lessThan(abs(phase - 0.5), vec2(0.004)));
}

// ProjMat[2][3] is 0 for the ortho projections of the GUI, picture-in-picture and the item atlas
vec4 mia_fov_fix(vec4 clip, vec3 position) {
    if (ProjMat[2][3] != 0.0 && length(position) < MIA_RADIUS && mia_overlay_camera()) {
        clip.xy *= MIA_FOV70_FOCAL / ProjMat[1][1];
    }
    return clip;
}

#endif
