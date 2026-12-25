#ifndef MINEINABYSS_FOV_GLSL
#define MINEINABYSS_FOV_GLSL

#include <mineinabyss:overlay_camera.glsl>

// ProjMat[1][1] at the FOV 70 that PlaneLayout.DEFAULT_FOV lays the overlay out for, 1 / tan(35 deg)
const float MIA_FOV70_FOCAL = 1.4281480;
// Overlay content sits at most a few blocks from the camera, this also bounds how much of the world gets rescaled
const float MIA_RADIUS = 6.0;

// ProjMat[2][3] is 0 for the ortho projections of the GUI, picture-in-picture and the item atlas
vec4 mia_fov_fix(vec4 clip, vec3 position) {
    if (ProjMat[2][3] != 0.0 && length(position) < MIA_RADIUS && mia_overlay_camera()) {
        clip.xy *= MIA_FOV70_FOCAL / ProjMat[1][1];
    }
    return clip;
}

#endif
