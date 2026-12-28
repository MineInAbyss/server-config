#ifndef MINEINABYSS_HEADLAMP_GLSL
#define MINEINABYSS_HEADLAMP_GLSL

#include <mineinabyss:lamp_style.glsl>

// The preset code is the lamp level minus one, from the server's geary:headlamp component

const vec3 HEADLAMP_COLOR = vec3(1.0, 0.93, 0.82);
const float HEADLAMP_GAIN = 1.15;
// In blocks at level 3
const float HEADLAMP_RANGE = 28.0;
const float HEADLAMP_HALF_DISTANCE = 9.0;

// Horizontal and vertical half angles in radians, used as the standard deviations of the gaussian falloff
const vec2 HEADLAMP_SIGMA = vec2(0.55, 0.2);

// core/lightmap.fsh writes alpha = 1 - k / 255 into the lightmap texels, k = round(fade * HEADLAMP_STEPS).
// Vanilla always writes alpha 1, so k = 0 means the lamp is off.
// 32 keeps alpha at or above 223/255 for renderers that multiply it in without knowing about the signal
const float HEADLAMP_STEPS = 32.0;
// Texel (1, 0) instead carries k = preset code + 1, or 0 while the lamp is off
const ivec2 HEADLAMP_PRESET_TEXEL = ivec2(1, 0);

// Light that reaches everything within a few blocks of the eye, so the held item and the floor at the feet are not pitch black
const float HEADLAMP_SPILL_STRENGTH = 0.12;
const float HEADLAMP_SPILL_RANGE = 4.0;

int headlamp_level_of(int code) {
    return max(code, 0);
}

// Quadratics through the tuned values of levels 1 to 5 (gain 0.45 to 1.75, range 0.65 to 1.42), so levels past 5 keep growing
float headlamp_level_gain(int level) {
    float l = float(level);
    return 0.45 + 0.225 * l + 0.025 * l * l;
}

float headlamp_level_range(int level) {
    float l = float(level);
    return 0.65 + 0.165 * l + 0.0075 * l * l;
}

float headlamp_gaussian(float x) {
    return exp(-0.5 * x * x);
}

// local is the unit direction from the lamp in lamp space: x right, y up, z along the beam
float headlamp_shape(vec3 local) {
    if (local.z <= 0.0) {
        return 0.0;
    }
    vec2 angles = vec2(atan(local.x, local.z), atan(local.y, local.z));
    return headlamp_gaussian(length(angles / HEADLAMP_SIGMA));
}

float headlamp_range(int code) {
    return HEADLAMP_RANGE * headlamp_level_range(headlamp_level_of(code));
}

// Beam strength at dist blocks along local, before surface shading
float headlamp_beam(int code, vec3 local, float dist) {
    int level = headlamp_level_of(code);
    float range = headlamp_range(code);
    if (dist >= range) {
        return 0.0;
    }
    float halfDistance = HEADLAMP_HALF_DISTANCE * headlamp_level_range(level);
    float window = clamp(1.0 - pow(dist / range, 4.0), 0.0, 1.0);
    float falloff = window * window / (1.0 + (dist * dist) / (halfDistance * halfDistance));
    return HEADLAMP_GAIN * headlamp_level_gain(level) * headlamp_shape(local) * falloff;
}

float headlamp_alpha_steps(sampler2D lightMap, ivec2 texel) {
    return floor((1.0 - texelFetch(lightMap, texel, 0).a) * 255.0 + 0.5);
}

// The state is preset code + fade / 2, so one flat varying carries both
float headlamp_read_state(sampler2D lightMap) {
    float fade = clamp(headlamp_alpha_steps(lightMap, ivec2(0, 0)) / HEADLAMP_STEPS, 0.0, 1.0);
    float k = headlamp_alpha_steps(lightMap, HEADLAMP_PRESET_TEXEL);
    return max(k - 1.0, 0.0) + fade * 0.5;
}

// ProjMat[2][3] is 0 for the orthographic GUI, picture-in-picture and item atlas projections, which stay unlit
float headlamp_vertex_state(mat4 projMat, sampler2D lightMap) {
    return projMat[2][3] != 0.0 ? headlamp_read_state(lightMap) : 0.0;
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

vec3 headlamp_toward_eye(vec3 n, vec3 viewPos) {
    float len = length(n);
    if (len < 1e-8) {
        return vec3(0.0, 0.0, 1.0);
    }
    n /= len;
    return dot(n, viewPos) > 0.0 ? -n : n;
}

const float HEADLAMP_TEXELS_PER_BLOCK = 16.0;

// Centre of the block texture pixel pos is in, moved only along the face that n's main axis picks.
// pos is relative to a block corner, so whole sixteenths of it are texture pixel edges.
// The main axis follows the move on slopes, or the centre would sink behind the face
vec3 headlamp_texel_centre(vec3 pos, vec3 n) {
    // Plants stand at 45 degrees, where rounding would pick x or z anew for every pixel
    vec3 a = abs(n) * vec3(1.1, 1.0, 1.0);
    vec3 plane = a.x >= a.y && a.x >= a.z ? vec3(0.0, 1.0, 1.0) : (a.y >= a.z ? vec3(1.0, 0.0, 1.0) : vec3(1.0, 1.0, 0.0));
    vec3 centre = (floor(pos * HEADLAMP_TEXELS_PER_BLOCK) + 0.5) / HEADLAMP_TEXELS_PER_BLOCK;
    vec3 move = (centre - pos) * plane;
    vec3 main = 1.0 - plane;
    return pos + move - main * (dot(n, move) / dot(n, main));
}

// viewPos moved to the centre of its texture pixel, gx, gy and vx, vy are the screen derivatives of gridPos and viewPos.
// They carry the move from grid to eye space, so no view matrix is needed
vec3 headlamp_texel_view_pos(vec3 viewPos, vec3 gridPos, vec3 gx, vec3 gy, vec3 vx, vec3 vy) {
    float xx = dot(gx, gx);
    float xy = dot(gx, gy);
    float yy = dot(gy, gy);
    float det = xx * yy - xy * xy;
    if (!LAMP_PIXELATED || det <= 1e-6 * xx * yy) {
        return viewPos;
    }
    vec3 move = headlamp_texel_centre(gridPos, cross(gx, gy)) - gridPos;
    float s = (dot(gx, move) * yy - dot(gy, move) * xy) / det;
    float t = (dot(gy, move) * xx - dot(gx, move) * xy) / det;
    return viewPos + s * vx + t * vy;
}

// Macros because dFdx only compiles in fragment shaders, and vertex shaders include this file too.
// The sign of dFdy differs between the OpenGL and Vulkan backends, so the normal is flipped to face the eye.
// Use before any discard so the derivatives stay defined
#define headlamp_face_normal(viewPos) headlamp_toward_eye(cross(dFdx(viewPos), dFdy(viewPos)), viewPos)
#define headlamp_fragment_light(viewPos, state) headlamp_light(viewPos, headlamp_face_normal(viewPos), state)
#define headlamp_texel_light(viewPos, gridPos, state) headlamp_light(headlamp_texel_view_pos(viewPos, gridPos, dFdx(gridPos), dFdy(gridPos), dFdx(viewPos), dFdy(viewPos)), headlamp_face_normal(viewPos), state)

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

bool headlamp_has_albedo(vec4 color) {
    return color.a < 254.5 / 255.0;
}

#endif
