#ifndef MINEINABYSS_HEADLAMP_FRAGMENT_GLSL
#define MINEINABYSS_HEADLAMP_FRAGMENT_GLSL

#include <mineinabyss:headlamp.glsl>

// Flat face normal from screen derivatives.
// The sign of dFdy differs between the OpenGL and Vulkan backends, so the result is flipped to face the eye.
// Call before any discard so the derivatives stay defined
vec3 headlamp_face_normal(vec3 viewPos) {
    vec3 n = cross(dFdx(viewPos), dFdy(viewPos));
    float len = length(n);
    if (len < 1e-8) {
        return vec3(0.0, 0.0, 1.0);
    }
    n /= len;
    return dot(n, viewPos) > 0.0 ? -n : n;
}

// Translucent terrain cuts at 0.1 (vanilla) or 0.01 (Sodium) and blends with alpha, solid and cutout terrain cut at 0.5 or not at all
#ifdef ALPHA_CUTOUT
const bool HEADLAMP_STORES_ALBEDO = ALPHA_CUTOUT > 0.2;
#else
const bool HEADLAMP_STORES_ALBEDO = true;
#endif

// Opaque terrain leaves the main target's alpha unused, so it carries the texture's luma to the other players' lamp pass.
// Capped below 1 because 1 is what everything else writes, which the lamp pass reads as no albedo stored
const float HEADLAMP_ALBEDO_MAX = 250.0 / 255.0;

void headlamp_store_albedo(inout vec4 fragColor, vec3 albedo) {
    if (HEADLAMP_STORES_ALBEDO) {
        fragColor.a = min(dot(albedo, vec3(0.2126, 0.7152, 0.0722)), HEADLAMP_ALBEDO_MAX);
    }
}

#endif
