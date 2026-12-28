#ifndef MIA_LAMP_MARCH_GLSL
#define MIA_LAMP_MARCH_GLSL

#include <mineinabyss:lamp_common.glsl>
#include <mineinabyss:lamp_scene.glsl>
#include <mineinabyss:lamp_tiles.glsl>

// Shadows for lamps without a map from the addon, found by walking the screen from the lit point to the lamp.
// Nothing off the screen or hidden behind something else casts one

uniform sampler2D ThicknessSampler;
uniform sampler2D TilesSampler;
uniform sampler2D BlocksSampler;

// In blocks a surface has to rise above the lit face to shade it, anything lower is that face itself
const float SHADOW_PLANE = 0.02;
// Cylinder around the wearer, in blocks from the lamp, which sits about 0.3 in front of the eyes.
// Wide enough to hold a held item, whose sparse screen space shadow breaks into streaks
const float WEARER_LAMP_FORWARD = 0.3;
const float WEARER_RADIUS = 1.2;
const float WEARER_BELOW_LAMP = 2.0;
const float WEARER_ABOVE_LAMP = 0.6;
// The player model in blocks relative to the eyes, which sit 1.62 above the feet, x to the side and z forward
const vec3 VIEWER_HEAD_MIN = vec3(-0.25, -0.21, -0.25);
const vec3 VIEWER_HEAD_MAX = vec3(0.25, 0.3, 0.25);
const vec3 VIEWER_TORSO_MIN = vec3(-0.47, -0.92, -0.13);
const vec3 VIEWER_TORSO_MAX = vec3(0.47, -0.21, 0.13);
const vec3 VIEWER_LEGS_MIN = vec3(-0.24, -1.62, -0.13);
const vec3 VIEWER_LEGS_MAX = vec3(0.24, -0.92, 0.13);

// The wearer's own body, which screen space sees in front of the beam whenever the viewer stands behind them
bool insideWearer(vec3 q, vec3 lamp, vec3 forward) {
    vec3 eye = lamp - forward * WEARER_LAMP_FORWARD;
    vec3 d = q - eye;
    return dot(d.xz, d.xz) < WEARER_RADIUS * WEARER_RADIUS && d.y > -WEARER_BELOW_LAMP && d.y < WEARER_ABOVE_LAMP;
}

bool segmentHitsBox(vec3 from, vec3 to, vec3 boxMin, vec3 boxMax) {
    vec3 d = to - from;
    vec3 inverse = 1.0 / (d + vec3(equal(d, vec3(0.0))) * 1e-6);
    vec3 a = (boxMin - from) * inverse;
    vec3 b = (boxMax - from) * inverse;
    vec3 near = min(a, b);
    vec3 far = max(a, b);
    float enter = max(max(near.x, near.y), near.z);
    float exit = min(min(far.x, far.y), far.z);
    return enter <= exit && exit > 0.02 && enter < 0.98;
}

// First person never draws the viewer's own body, so it is rebuilt from the player model's head, torso with arms and legs.
// The body is assumed to face where the camera looks, the client keeps it within 50 degrees of that
bool blockedByViewer(vec3 p, vec3 lamp) {
    vec2 facing = lampViewRow.xz;
    facing = dot(facing, facing) > 1e-6 ? normalize(facing) : vec2(0.0, 1.0);
    mat3 toBody = transpose(mat3(vec3(facing.y, 0.0, -facing.x), vec3(0.0, 1.0, 0.0), vec3(facing.x, 0.0, facing.y)));
    vec3 from = toBody * p;
    vec3 to = toBody * lamp;
    return segmentHitsBox(from, to, VIEWER_HEAD_MIN, VIEWER_HEAD_MAX)
        || segmentHitsBox(from, to, VIEWER_TORSO_MIN, VIEWER_TORSO_MAX)
        || segmentHitsBox(from, to, VIEWER_LEGS_MIN, VIEWER_LEGS_MAX);
}

// nearness holds one over the view distance of the ray where it enters and leaves the cell
bool blockedAt(ivec2 cell, vec2 nearness, vec3 p, vec3 n, vec3 lamp, vec3 forward) {
    vec4 seen = texelFetch(ThicknessSampler, cell, 0);
    float dist = lampUnpackDistance(seen.xy);
    if (min(nearness.x, nearness.y) * dist > 1.0 || max(nearness.x, nearness.y) * (dist + seen.z * LAMP_MAX_THICKNESS) < 1.0) {
        return false;
    }
    vec3 hit = positionAtPixel(cell * 2);
    return dot(n, hit - p) > SHADOW_PLANE && (seen.w > 0.5 || !insideWearer(hit, lamp, forward));
}

// Whether the line from a to b, no longer than one tile, comes near anything its tiles hold
bool touchesTile(sampler2D tiles, float size, vec3 a, vec3 b) {
    vec4 tileA = texelFetch(tiles, ivec2(mix(a.xy, b.xy, 0.01) / size), 0);
    vec4 tileB = texelFetch(tiles, ivec2(mix(a.xy, b.xy, 0.99) / size), 0);
    float near = min(lampUnpackDistance(tileA.xy), lampUnpackDistance(tileB.xy));
    float far = max(lampUnpackDistance(tileA.zw), lampUnpackDistance(tileB.zw));
    return min(a.z, b.z) * near < 1.0 && max(a.z, b.z) * far > 1.0;
}

// Walks every half resolution cell between p and target, but only looks into tiles whose contents the ray can touch
bool blockedOnScreen(vec3 p, vec3 n, vec3 target, vec3 lamp, vec3 forward) {
    vec4 start = lampViewProj * vec4(p, 1.0);
    vec4 end = lampViewProj * vec4(target, 1.0);
    if (end.w < LAMP_NEAR) {
        end = mix(start, end, (start.w - LAMP_NEAR) / (start.w - end.w));
    }
    const vec3 TO_CELLS = vec3(0.5, 0.5, 1.0);
    vec3 from = screenAt(start) * TO_CELLS;
    vec3 ray = screenAt(end) * TO_CELLS - from;
    vec2 size = vec2(lampHalfSize(MainSize));
    vec2 edge = (mix(vec2(0.0), size, greaterThan(ray.xy, vec2(0.0))) - from.xy) / (ray.xy + vec2(equal(ray.xy, vec2(0.0))) * 1e-6);
    // One step is one cell along the axis the ray crosses most of
    int major = abs(ray.x) > abs(ray.y) ? 0 : 1;
    float steps = max(abs(ray[major]), 1e-3);
    float last = steps * min(1.0, min(edge.x, edge.y));
    ray /= steps;

    const float TILE = float(LAMP_TILE);
    const float BLOCK = TILE * TILE;
    float forwards = ray[major] > 0.0 ? 1.0 : 0.0;
    // Starts at a cell border, so every step covers one whole cell.
    // The first cell is skipped, next to a crease it can hold the face in front of the lit one
    float at = abs(forwards - fract(from[major])) + 1.0;
    while (at < last) {
        float inBlock = mod(from[major] + ray[major] * (at + 0.5), BLOCK);
        inBlock = abs(forwards * BLOCK - inBlock);
        vec3 a = from + ray * at;
        float stop = min(at + inBlock + 0.5, last);
        if (touchesTile(BlocksSampler, BLOCK, a, from + ray * stop)) {
            stop = min(at + mod(inBlock, TILE) + 0.5, last);
            if (touchesTile(TilesSampler, TILE, a, from + ray * stop)) {
                for (float t = at; t < stop; t += 1.0) {
                    vec2 nearness = from.z + ray.z * vec2(t, min(t + 1.0, last));
                    if (blockedAt(ivec2(from.xy + ray.xy * (t + 0.5)), nearness, p, n, lamp, forward)) {
                        return true;
                    }
                }
            }
        }
        at = stop;
    }
    return false;
}

bool lampMarchBlocked(vec3 p, vec3 n, vec3 lamp, vec3 forward) {
    // The lamp can poke into a wall its wearer stands against
    vec3 target = mix(lamp, p, min(WEARER_LAMP_FORWARD / distance(p, lamp), 0.5));
    return blockedByViewer(p, lamp) || blockedOnScreen(p, n, target, lamp, forward);
}

#endif
