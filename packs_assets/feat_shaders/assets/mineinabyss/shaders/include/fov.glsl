#ifndef MINEINABYSS_FOV_GLSL
#define MINEINABYSS_FOV_GLSL

#include <mineinabyss:overlay_camera.glsl>

// ProjMat[1][1] at the FOV 70 that PlaneLayout.DEFAULT_FOV lays the overlay out for, 1 / tan(35 deg)
const float MIA_FOV70_FOCAL = 1.4281480;
// Overlay content sits at most a few blocks from the camera, this also bounds how much of the world gets rescaled
const float MIA_RADIUS = 6.0;

// Fog starts behind the camera in rain and under water, so a distance of 0 would still be tinted
const float MIA_NO_FOG = -1.0e6;

// ProjMat[2][3] is 0 for the ortho projections of the GUI, picture-in-picture and the item atlas
bool mia_overlay_content(vec3 position) {
    return ProjMat[2][3] != 0.0 && length(position) < MIA_RADIUS && mia_overlay_camera();
}

vec4 mia_fov_fix(vec4 clip, vec3 position) {
    if (mia_overlay_content(position)) clip.xy *= MIA_FOV70_FOCAL / ProjMat[1][1];
    return clip;
}

float mia_fog_distance(float distance, vec3 position) {
    return mia_overlay_content(position) ? MIA_NO_FOG : distance;
}

#endif
