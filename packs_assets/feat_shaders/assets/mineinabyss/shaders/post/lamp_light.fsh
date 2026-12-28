#version 330
#extension GL_ARB_separate_shader_objects : require

#include <minecraft:globals.glsl>
#include <mineinabyss:headlamp.glsl>
#include <mineinabyss:lamp_style.glsl>

uniform sampler2D OutlineSampler;
uniform sampler2D ShadowTerrainSampler;
uniform sampler2D ShadowEntitiesSampler;

layout(std140) uniform SamplerInfo {
    vec2 OutSize;
    vec2 OutlineSize;
    vec2 MainSize;
};

layout(std140) uniform LampConfig {
    float Haze;
};

#include <mineinabyss:lamp_shadow.glsl>
#include <mineinabyss:lamp_march.glsl>

layout(location = 0) out vec4 fragColor;

const int HAZE_STEPS = 10;
const float HAZE_SCALE = 0.025;
// Measured against the wearer's own lamp in side by side screenshots, where the same spot came out about 1.6 times brighter here
const float OTHER_GAIN = 0.65;
const float LENS_DEPTH_TOLERANCE = 0.4;
const float LENS_RADIUS = 0.05;
const float LENS_MIN_PIXELS = 1.5;

// Vanilla's directional face shading, which the wearer's own lamp gets through the vertex colour
float faceShade(vec3 n) {
    vec3 n2 = n * n;
    return n2.x * 0.6 + n2.z * 0.8 + n2.y * (n.y > 0.0 ? 1.0 : 0.5);
}

float occlusion(vec3 p, vec3 n, vec3 lamp, vec3 forward, int slot) {
    if (!lampShadowValid(OutlineSampler, slot)) {
        return lampMarchBlocked(p, n, lamp, forward) ? 0.0 : 1.0;
    }
    float lit = lampShadowLit(OutlineSampler, ShadowTerrainSampler, ShadowEntitiesSampler, slot, p, n);
    return LAMP_PIXELATED ? step(0.5, lit) : lit;
}

float beam(vec3 lamp, vec3 forward, int code, vec3 p) {
    vec3 toP = p - lamp;
    float dist = length(toP);
    vec3 dir = toP / max(dist, 1e-4);
    // Players never roll their head, so the beam's right axis is horizontal
    vec3 right = cross(forward, vec3(0.0, 1.0, 0.0));
    right = dot(right, right) > 1e-6 ? normalize(right) : vec3(1.0, 0.0, 0.0);
    vec3 up = cross(right, forward);
    // The air right at the lens is never lit, so the haze does not end in a hard bright point
    float near = smoothstep(0.05, 0.3, dist);
    return headlamp_beam(code, vec3(dot(dir, right), dot(dir, up), dot(dir, forward)), dist) * near;
}

// Part of the ray from the eye in front of the lamp and within its range, empty when x >= y.
// The beam still has 2% at 90 degrees to the side, so nothing narrower bounds it.
// lamp is relative to the eye
vec2 beamSegment(vec3 lamp, vec3 forward, float range, vec3 viewDir, float viewLength) {
    vec3 o = -lamp;
    float od = dot(o, viewDir);
    float oo = dot(o, o);
    float sphere = od * od - oo + range * range;
    if (sphere <= 0.0) {
        return vec2(1.0, 0.0);
    }
    float root = sqrt(sphere);
    vec2 segment = vec2(max(-od - root, 0.0), min(-od + root, viewLength));

    float a = dot(viewDir, forward);
    float c = dot(o, forward);
    if (a > 0.0) {
        segment.x = max(segment.x, -c / a);
    } else if (a < 0.0) {
        segment.y = min(segment.y, -c / a);
    } else if (c < 0.0) {
        return vec2(1.0, 0.0);
    }
    return segment;
}

float hazeAlong(vec3 lamp, vec3 forward, int code, vec3 viewDir, float viewLength, float jitter) {
    vec2 segment = beamSegment(lamp, forward, headlamp_range(code), viewDir, viewLength);
    if (segment.y <= segment.x) {
        return 0.0;
    }

    float stepLength = (segment.y - segment.x) / float(HAZE_STEPS);
    float sum = 0.0;
    for (int i = 0; i < HAZE_STEPS; i++) {
        sum += beam(lamp, forward, code, viewDir * (segment.x + (float(i) + jitter) * stepLength));
    }
    return sum * stepLength;
}

// A bright point at the front of the head while the lamp faces the viewer, so the beam reads as coming from it.
// lens is relative to the eye, pixelAngle is the angle one pixel spans
float lensGlow(vec3 lens, vec3 forward, int code, vec3 viewDir, float viewLength, float pixelAngle) {
    float dist = length(lens);
    float along = dot(viewDir, lens);
    // The wearer's own face sits slightly in front of the lens, anything nearer than that hides it
    if (dist < 0.5 || along <= 0.0 || viewLength < dist - LENS_DEPTH_TOLERANCE) {
        return 0.0;
    }

    float facing = smoothstep(0.2, 0.9, dot(forward, -lens / dist));
    // Angle to the lens from its distance to the ray, acos(dot) rounds to about a third of a pixel near zero
    float offset = length(lens - viewDir * along) / dist;
    float radius = max(LENS_RADIUS / dist, pixelAngle * LENS_MIN_PIXELS);
    // Only every second pixel is lit, a smaller disc would blink as it slips between them
    float disc = max(radius * facing, pixelAngle * LENS_MIN_PIXELS);
    // A saturated disc with a one pixel edge, so its size follows facing instead of where a gaussian crosses white over whatever is behind it
    float core = 2.0 * (1.0 - smoothstep(disc - 0.5 * pixelAngle, disc + 0.5 * pixelAngle, offset));
    float halo = 0.25 * exp(-0.5 * pow(offset / (radius * 6.0), 2.0)) * headlamp_level_gain(headlamp_level_of(code));
    return (core + halo) * facing;
}

// One fragment per 2x2 screen pixels, lit at the lower left one of them, lamp_compose upsamples it
void main() {
    ivec2 cell = ivec2(gl_FragCoord.xy);
    ivec2 pixel = cell * 2;
    vec2 uv = (vec2(pixel) + 0.5) / MainSize;
    vec3 viewDir = normalize(wayThrough(uv));
    // Neighbouring fragments are two screen pixels apart
    float pixelAngle = 0.5 * length(dFdy(viewDir));
    if (any(greaterThanEqual(cell, lampHalfSize(MainSize)))) {
        discard;
    }

    float depth = depthAt(pixel);
    bool sky = depth <= 0.0;

    vec3 p = sky ? vec3(0.0) : positionAtPixel(pixel);
    vec3 n = sky ? vec3(0.0) : normalAt(pixel, p);
    vec3 litAt = p;
    // Only terrain stores an albedo, mob and item textures do not follow the block grid
    if (LAMP_PIXELATED && headlamp_has_albedo(texelFetch(MainSampler, pixel, 0))) {
        // CameraOffset is CameraBlockPos minus the camera position, so p - CameraOffset is relative to a block corner
        litAt = headlamp_texel_centre(p - CameraOffset, n) + CameraOffset;
    }
    // beamSegment already clips each lamp to its own range
    float viewLength = sky ? 1e30 : length(p - lampEye);

    float gain = 0.0;
    float haze = 0.0;
    float glow = 0.0;
    // Interleaved gradient noise, so the haze samples do not band
    float jitter = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    for (int slot = 0; slot < LAMP_MAX; slot++) {
        if (!lampSlotValid(OutlineSampler, slot)) {
            continue;
        }
        vec3 lamp = lampData3(OutlineSampler, LAMP_PX_ORIGIN, slot);
        vec3 forward = normalize(lampData3(OutlineSampler, LAMP_PX_FORWARD, slot) - lamp);
        int code = int(lampData(OutlineSampler, LAMP_PX_PRESET, slot));

        if (Haze > 0.0) {
            haze += hazeAlong(lamp - lampEye, forward, code, viewDir, viewLength, jitter);
        }
        glow += lensGlow(lamp - lampEye, forward, code, viewDir, viewLength, pixelAngle);
        if (sky) {
            continue;
        }

        vec3 toLamp = normalize(lamp - litAt);
        float facing = dot(n, toLamp);
        // A surface facing away from the lamp is the far side of a wall, which is the common leak
        if (facing <= 0.0) {
            continue;
        }
        float strength = beam(lamp, forward, code, litAt);
        if (strength <= 0.001) {
            continue;
        }
        // Same surface shading as the wearer's own lamp in headlamp_light
        gain += strength * mix(0.25, 1.0, facing) * occlusion(litAt, n, lamp, forward, slot);
    }
    gain *= faceShade(n) * OTHER_GAIN;
    fragColor = lampPackLight(vec2(gain, Haze * haze * HAZE_SCALE + glow));
}
