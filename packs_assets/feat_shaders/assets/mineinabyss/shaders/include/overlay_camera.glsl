#ifndef MINEINABYSS_OVERLAY_CAMERA_GLSL
#define MINEINABYSS_OVERLAY_CAMERA_GLSL

#include <minecraft:globals.glsl>

// CameraPlacement.kt snaps the overlay camera's x/z to (n + 0.5) / MIA_GRID, keep FOV_GRID in sync
const float MIA_GRID = 64.0;

bool mia_overlay_camera() {
    // CameraOffset is floor(cameraPos) - cameraPos
    // The grid survives as an exact float, so the tolerance only has to be small enough that no player stands on it by chance
    vec2 phase = fract(-CameraOffset.xz * MIA_GRID);
    return all(lessThan(abs(phase - 0.5), vec2(0.0001)));
}

#endif
