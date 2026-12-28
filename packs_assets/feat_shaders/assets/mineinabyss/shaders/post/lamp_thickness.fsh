#version 330
#extension GL_ARB_separate_shader_objects : require

#include <minecraft:globals.glsl>
#include <mineinabyss:headlamp.glsl>

layout(std140) uniform SamplerInfo {
    vec2 OutSize;
    vec2 MainSize;
};

#include <mineinabyss:lamp_scene.glsl>
#include <mineinabyss:lamp_tiles.glsl>

layout(location = 0) out vec4 fragColor;

const float THINNEST = 1.0 / 32.0;
// Thicker than the flat planes really are, thinner ones slip between two steps of the march
const float PLANT = 1.0 / 16.0;
const float RADIANS_APART = 0.78539816;
// In blocks
const float REACH[8] = float[8](0.0625, 0.125, 0.1875, 0.25, 0.375, 0.5, 0.75, 1.0);
const float SAME_OBJECT = 0.05;
// Blocks with another one next to them are assumed to go on this far behind
const float WALL_DEPTH = 3.0;

// How far what is seen at pixel goes on towards dir before something farther away shows, in blocks up to 1.
// dir is as long as a block is in pixels
float reach(ivec2 pixel, float dist, vec2 dir) {
    float last = 0.0;
    for (int i = 0; i < 8; i++) {
        if (sceneDistance(depthAt(pixel + ivec2(round(dir * REACH[i])))) > dist + SAME_OBJECT + REACH[i]) {
            return mix(last, REACH[i], 0.5);
        }
        last = REACH[i];
    }
    return last;
}

bool visibleAt(vec3 p) {
    vec3 s = screenAt(lampViewProj * vec4(p, 1.0));
    return abs(sceneDistance(depthAt(ivec2(s.xy))) - 1.0 / s.z) < SAME_OBJECT;
}

float boxExit(vec3 p, vec3 dir, vec3 low, vec3 high) {
    vec3 far = mix(low - p, high - p, greaterThan(dir, vec3(0.0))) / (dir + vec3(equal(dir, vec3(0.0))) * 1e-6);
    return max(min(far.x, min(far.y, far.z)), 0.0);
}

// View distance in xy, in z how deep what is seen there goes on along the view ray and in w whether it is terrain
void main() {
    ivec2 cell = ivec2(gl_FragCoord.xy);
    ivec2 pixel = cell * 2;
    if (any(greaterThanEqual(cell, lampHalfSize(MainSize)))) {
        discard;
    }
    float depth = depthAt(pixel);
    if (depth <= 0.0) {
        fragColor = vec4(1.0, 1.0, 0.0, 0.0);
        return;
    }

    vec3 p = positionAtPixel(pixel);
    vec3 n = normalAt(pixel, p);
    vec3 dir = normalize(p - lampEye);
    float dist = sceneDistance(depth);
    float facing = max(-dot(n, dir), 0.05);

    // The block cell behind the face and how far up in it the face lies, seen from the opposite side of the cell
    vec3 a = abs(n);
    vec3 axis = a.x >= a.y && a.x >= a.z ? vec3(1.0, 0.0, 0.0) : (a.y >= a.z ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
    float side = sign(dot(n, axis));
    vec3 grid = p - CameraOffset;
    vec3 low = floor(grid - axis * side * 0.02);
    float height = abs(dot(grid - low, axis) - (side > 0.0 ? 0.0 : 1.0));
    bool terrain = headlamp_has_albedo(texelFetch(MainSampler, pixel, 0));
    bool straight = dot(a, axis) > 0.95;
    bool full = terrain && straight && height > 0.98;

    float scale = MainSize.y / (length(lampWayUp) * dist);
    float reaches[8] = float[8](1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0);
    for (int i = 0; i < 8; i += full ? 2 : 1) {
        float angle = float(i) * RADIANS_APART;
        reaches[i] = reach(pixel, dist, scale * vec2(cos(angle), sin(angle)));
    }
    float width = min(min(reaches[0] + reaches[4], reaches[1] + reaches[5]), min(reaches[2] + reaches[6], reaches[3] + reaches[7]));

    float thickness;
    if (full) {
        vec3 centre = mix(low + 0.5, grid, axis) + CameraOffset;
        vec3 vertical = vec3(0.0, sign(dir.y), 0.0);
        vec3 stacked = axis.y < 1.0 && visibleAt(centre + vertical) ? abs(vertical) : vec3(0.0);
        // The width only matters for glass and leaves, where it is that of the pixels around the holes
        thickness = min(2.0 * width, boxExit(grid, dir, low - stacked, low + 1.0 + stacked));
        if (axis.y < 1.0 && (visibleAt(centre + axis.zyx) || visibleAt(centre - axis.zyx))) {
            thickness = max(thickness, WALL_DEPTH);
        }
    } else if (terrain && !straight) {
        thickness = PLANT;
    } else {
        // Things are taken to be as deep as they are wide.
        // On a face turned to one side the ray leaves through the next face, sooner the closer it is to the edge on that side
        vec2 lean = screenAt(lampViewProj * vec4(p + n * 0.05, 1.0)).xy - vec2(pixel) - 0.5;
        int leanTo = int(round(atan(lean.y, lean.x + 1e-6) / RADIANS_APART) + 8.0) % 8;
        thickness = min(width * min(1.0 / facing, 1.3), reaches[leanTo] / (facing * sqrt(max(1.0 - facing * facing, 1e-4))));
        if (terrain) {
            // Models stand on the floor and are centred in the cell to the sides
            float back = axis.y > 0.0 ? height : max(2.0 * height - 1.0, THINNEST);
            thickness = min(thickness, min(boxExit(grid, dir, low, low + 1.0), back / facing));
        } else {
            // Behind the big parts of a mob there usually is more of it
            thickness *= 1.0 + smoothstep(0.35, 0.7, width);
        }
    }
    fragColor = vec4(lampPackDistance(dist, false), thickness * dot(lampViewRow.xyz, dir) / LAMP_MAX_THICKNESS, terrain ? 1.0 : 0.0);
}
