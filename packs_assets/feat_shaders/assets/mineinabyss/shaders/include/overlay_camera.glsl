#ifndef MINEINABYSS_OVERLAY_CAMERA_GLSL
#define MINEINABYSS_OVERLAY_CAMERA_GLSL

#include <minecraft:globals.glsl>

// CameraPlacement.kt snaps the overlay camera's x/z to (n + 0.5) / MIA_GRID, keep FOV_GRID in sync
const float MIA_GRID = 64.0;
// It snaps its y to n / MIA_HEIGHT_GRID, and AdvancementScreenRedirect.kt adds half a step while the advancement key may be held, keep HEIGHT_GRID in sync
const float MIA_HEIGHT_GRID = 4096.0;

bool mia_overlay_camera() {
    // CameraOffset is floor(cameraPos) - cameraPos
    // The grid survives as an exact float, so the tolerance only has to be small enough that no player stands on it by chance
    vec2 phase = fract(-CameraOffset.xz * MIA_GRID);
    return all(lessThan(abs(phase - 0.5), vec2(0.0001)));
}

// A held key opens the vanilla advancement screen on every repeat, which nothing but the camera can tell the shaders
bool mia_advancement_key_held() {
    return mia_overlay_camera() && abs(fract(-CameraOffset.y * MIA_HEIGHT_GRID) - 0.5) < 0.01;
}

#endif
