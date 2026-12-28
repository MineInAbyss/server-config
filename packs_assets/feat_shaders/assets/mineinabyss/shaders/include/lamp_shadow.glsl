#ifndef MIA_LAMP_SHADOW_GLSL
#define MIA_LAMP_SHADOW_GLSL

#include <mineinabyss:lamp_common.glsl>

// Written only by the client addon: depth maps of the terrain and the entities, drawn from the eyes of each lamp's wearer.
// Every lamp is a row of two square tiles, facing 45 degrees left and right of the beam, holding LAMP_SHADOW_NEAR over the distance along that axis.
// The packs ship one pixel in their place, and only the header in the lamp's slot row says that they are there

const float LAMP_SHADOW_FACE_TAN = 1.02;
const float LAMP_SHADOW_NEAR = 0.05;
// In blocks, covers the rounding of positions rebuilt from the screen's depth
const float LAMP_SHADOW_BIAS = 0.004;

// Smooth weights over 3x3 texels, so edges come out clean and slightly soft instead of stepped
float lampMapLit(sampler2D map, ivec2 base, int size, vec2 at, float dist) {
    ivec2 centre = ivec2(floor(at));
    vec2 f = at - vec2(centre) - 0.5;
    mat3x2 weights = mat3x2(0.5 * (0.5 - f) * (0.5 - f), 0.75 - f * f, 0.5 * (0.5 + f) * (0.5 + f));
    float lit = 0.0;
    for (int x = 0; x < 3; x++) {
        for (int y = 0; y < 3; y++) {
            ivec2 texel = base + clamp(centre + ivec2(x, y) - 1, ivec2(0), ivec2(size - 1));
            lit += texelFetch(map, texel, 0).r * dist > LAMP_SHADOW_NEAR ? 0.0 : weights[x].x * weights[y].y;
        }
    }
    return lit;
}

// Share of the lamp's light that reaches p on a surface facing n
float lampShadowLit(sampler2D outline, sampler2D terrain, sampler2D entities, int slot, vec3 p, vec3 n) {
    vec3 eye = lampData3(outline, LAMP_PX_SHADOW_EYE, slot);
    vec3 forward = lampData3(outline, LAMP_PX_SHADOW_FORWARD, slot);
    vec3 right = cross(forward, vec3(0.0, 1.0, 0.0));
    right = dot(right, right) > 1e-6 ? normalize(right) : vec3(1.0, 0.0, 0.0);
    vec3 up = cross(right, forward);

    vec3 q = p - eye;
    int face = dot(q, right) > 0.0 ? 1 : 0;
    float side = float(face) * 2.0 - 1.0;
    vec3 axis = normalize(forward + side * right);
    vec3 across = normalize(right - side * forward);
    int size = textureSize(terrain, 0).x / 2;

    // Off the surface by what its plane changes over the filter's reach, so no texel around p sees p's own surface in front
    float reach = 1.5 * 2.0 * LAMP_SHADOW_FACE_TAN * max(dot(q, axis), 0.0) / float(size);
    q += n * (LAMP_SHADOW_BIAS + reach * (abs(dot(n, across)) + abs(dot(n, up))));

    float dist = dot(q, axis);
    vec2 uv = vec2(dot(q, across), dot(q, up)) / (max(dist, 1e-4) * LAMP_SHADOW_FACE_TAN);
    // Above and below the tiles the beam is down to a percent
    if (dist <= LAMP_SHADOW_NEAR || abs(uv.y) >= 1.0) {
        return 1.0;
    }
    vec2 at = (uv * 0.5 + 0.5) * float(size);
    ivec2 base = size * ivec2(face, int(lampData(outline, LAMP_PX_SHADOW_ROW, slot)));
    float lit = lampMapLit(terrain, base, size, at, dist);
    return lit > 0.0 ? min(lit, lampMapLit(entities, base, size, at, dist)) : 0.0;
}

#endif
