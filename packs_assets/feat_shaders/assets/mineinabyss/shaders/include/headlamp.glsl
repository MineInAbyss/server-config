#ifndef MINEINABYSS_HEADLAMP_GLSL
#define MINEINABYSS_HEADLAMP_GLSL

#include <mineinabyss:headlamp_preset.glsl>

// core/lightmap.fsh writes alpha = 1 - k / 255 into the lightmap texels, k = round(fade * HEADLAMP_STEPS).
// Vanilla always writes alpha 1, so k = 0 means the lamp is off
// 32 keeps alpha at or above 223/255 for renderers that multiply it in without knowing about the signal
const float HEADLAMP_STEPS = 32.0;
// Texel (1, 0) instead carries k = preset code + 1, or 0 while the lamp is off
const ivec2 HEADLAMP_PRESET_TEXEL = ivec2(1, 0);

// Light that reaches everything within a few blocks of the eye, so the held item and the floor at the feet are not pitch black
const float HEADLAMP_SPILL_STRENGTH = 0.12;
const float HEADLAMP_SPILL_RANGE = 4.0;

float headlamp_alpha_steps(sampler2D lightMap, ivec2 texel) {
    return floor((1.0 - texelFetch(lightMap, texel, 0).a) * 255.0 + 0.5);
}

// The state is preset code + fade / 2, so one flat varying carries both
float headlamp_read_state(sampler2D lightMap) {
    float fade = clamp(headlamp_alpha_steps(lightMap, ivec2(0, 0)) / HEADLAMP_STEPS, 0.0, 1.0);
    float k = headlamp_alpha_steps(lightMap, HEADLAMP_PRESET_TEXEL);
    return max(k - 1.0, 0.0) + fade * 0.5;
}

float headlamp_fade(float state) {
    return fract(state) * 2.0;
}

int headlamp_code(float state) {
    return int(floor(state));
}

float headlamp_intensity(float state) {
    return smoothstep(0.0, 1.0, headlamp_fade(state));
}

// ProjMat[2][3] is 0 for the orthographic GUI, picture-in-picture and item atlas projections
bool headlamp_perspective(mat4 projMat) {
    return projMat[2][3] != 0.0;
}

// viewPos is eye space, the lamp sits at the eye and points down -Z.
// normalView must face the eye, NaN or zero falls back to no shading
vec3 headlamp_light(vec3 viewPos, vec3 normalView, float state) {
    float intensity = headlamp_intensity(state);
    if (intensity <= 0.0) {
        return vec3(0.0);
    }

    float dist = length(viewPos);
    if (dist < 1e-4) {
        return vec3(0.0);
    }

    // The camera never rolls, so view x is horizontal
    vec3 dir = viewPos / dist;
    float beam = headlamp_beam(headlamp_code(state), vec3(dir.x, dir.y, -dir.z), dist);

    float lambert = clamp(dot(normalView, -dir), 0.0, 1.0);
    lambert = mix(0.25, 1.0, lambert);

    float spill = HEADLAMP_SPILL_STRENGTH * (1.0 - smoothstep(0.0, HEADLAMP_SPILL_RANGE, dist));

    return HEADLAMP_COLOR * (beam * lambert + spill) * intensity;
}

// Screen blend so already bright surfaces do not blow out
vec3 headlamp_add(vec3 light, vec3 lamp) {
    return light + lamp * (vec3(1.0) - light);
}

#endif
