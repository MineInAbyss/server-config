#version 330
#extension GL_ARB_separate_shader_objects : require

#include <mineinabyss:lamp_common.glsl>
#include <mineinabyss:headlamp_preset.glsl>

/**
 * FallbackAlbedo: luma of the albedo assumed where the scene is too dark to hold one and none is stored in alpha
 * Haze: strength of the in-air beam, 0 turns the march off
 */
uniform sampler2D OutlineSampler;
uniform sampler2D MainSampler;
uniform sampler2D MainDepthSampler;

layout(std140) uniform SamplerInfo {
    vec2 OutSize;
    vec2 OutlineSize;
    vec2 MainSize;
    vec2 MainDepthSize;
};

layout(std140) uniform LampConfig {
    float FallbackAlbedo;
    float Haze;
};

layout(location = 0) in vec2 texCoord;
layout(location = 1) flat in mat4 lampViewProj;
layout(location = 5) flat in mat4 lampInvViewProj;
layout(location = 9) flat in vec4 lampViewRow;
layout(location = 10) flat in vec3 lampEye;

layout(location = 0) out vec4 fragColor;

const int SHADOW_STEPS = 8;
// Anything closer to the depth buffer than this is the surface itself, not an occluder
const float SHADOW_BIAS = 0.15;
// Deeper than this behind the visible surface the ray is assumed to have passed behind it, not through it
const float SHADOW_THICKNESS = 2.0;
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
const int HAZE_STEPS = 10;
const float HAZE_SCALE = 0.025;
// Cosine of three sigma of the beam, which holds its visible light
const float HAZE_CONE_COS = 0.81;
// Average albedo of Minecraft textures, used to split a lit pixel into albedo and light
const float ALBEDO_GUESS = 0.4;
// Share of the pixel's hue kept in the albedo guess, the rest is the tint of the light already on it, like blue moonlight
const float ALBEDO_HUE = 0.75;
// Below this luma an 8 bit pixel's hue is mostly rounding, so the flat fallback colour takes over
const vec2 ALBEDO_TRUST = vec2(0.02, 0.08);
// Hue of the fallback albedo with a luma of 1, a typical wood, dirt and stone brown
const vec3 FALLBACK_HUE = vec3(1.25, 0.98, 0.68);
// Measured against the wearer's own lamp in side by side screenshots, where the same spot came out about 1.6 times brighter here
const float OTHER_GAIN = 0.65;
const float LENS_DEPTH_TOLERANCE = 0.4;
const float LENS_RADIUS = 0.05;
const float LENS_MIN_PIXELS = 1.5;

float viewDistance(vec3 p) {
    return dot(lampViewRow.xyz, p) + lampViewRow.w;
}

// Two unprojected points on the pixel's ray, then the one at the depth buffer's view distance.
// This avoids depending on whether the backend's clip depth is zero-to-one or minus-one-to-one
vec3 positionAt(vec2 uv, float depth) {
    vec2 ndc = uv * 2.0 - 1.0;
    vec4 a = lampInvViewProj * vec4(ndc, 0.25, 1.0);
    vec4 b = lampInvViewProj * vec4(ndc, 0.75, 1.0);
    a.xyz /= a.w;
    b.xyz /= b.w;
    float za = viewDistance(a.xyz);
    float zb = viewDistance(b.xyz);
    return mix(a.xyz, b.xyz, (LAMP_NEAR / depth - za) / (zb - za));
}

vec3 positionAtPixel(ivec2 pixel) {
    pixel = clamp(pixel, ivec2(0), ivec2(MainDepthSize) - 1);
    float depth = max(texelFetch(MainDepthSampler, pixel, 0).r, 1e-6);
    return positionAt((vec2(pixel) + 0.5) / MainDepthSize, depth);
}

vec3 normalAt(ivec2 pixel, vec3 p) {
    vec3 left = positionAtPixel(pixel - ivec2(1, 0));
    vec3 right = positionAtPixel(pixel + ivec2(1, 0));
    vec3 down = positionAtPixel(pixel - ivec2(0, 1));
    vec3 up = positionAtPixel(pixel + ivec2(0, 1));
    // The shorter difference on each axis stays on the same surface at depth edges
    vec3 dx = length(right - p) < length(p - left) ? right - p : p - left;
    vec3 dy = length(up - p) < length(p - down) ? up - p : p - down;
    vec3 n = normalize(cross(dx, dy));
    // Facing the camera, which sits at the origin of camera-relative space
    return dot(n, p) > 0.0 ? -n : n;
}

// Vanilla's directional face shading, which the wearer's own lamp gets through the vertex colour
float faceShade(vec3 n) {
    vec3 n2 = n * n;
    return n2.x * 0.6 + n2.z * 0.8 + n2.y * (n.y > 0.0 ? 1.0 : 0.5);
}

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

// First person never draws the viewer's own body, so without the addon's tiles it is rebuilt from the player model's head, torso with arms and legs.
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

// Share of p the viewer's body leaves lit, from the addon's silhouette tile, over four texels for a soft edge
float tileLit(int slot, vec3 p) {
    vec4 clip = lampMatrix(OutlineSampler, LAMP_PX_TILE, slot) * vec4(p, 1.0);
    if (clip.w <= lampData(OutlineSampler, LAMP_PX_TILE_NEAR, slot)) {
        return 1.0;
    }
    vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
    if (any(lessThan(uv, vec2(0.0))) || any(greaterThanEqual(uv, vec2(1.0)))) {
        return 1.0;
    }
    ivec2 base = lampTileOrigin(textureSize(OutlineSampler, 0), slot);
    vec2 texel = uv * float(LAMP_TILE_SIZE) - 0.5;
    ivec2 corner = ivec2(floor(texel));
    vec2 f = fract(texel);
    vec4 lit;
    for (int i = 0; i < 4; i++) {
        ivec2 t = clamp(corner + ivec2(i & 1, i >> 1), ivec2(0), ivec2(LAMP_TILE_SIZE - 1));
        lit[i] = texelFetch(OutlineSampler, base + t, 0).a > 0.5 ? 0.0 : 1.0;
    }
    return mix(mix(lit.x, lit.y, f.x), mix(lit.z, lit.w, f.x), f.y);
}

float occlusion(vec3 p, vec3 lamp, vec3 forward, int slot) {
    float lit = lampTileValid(OutlineSampler, slot) ? tileLit(slot, p) : (blockedByViewer(p, lamp) ? 0.0 : 1.0);
    if (lit <= 0.0) {
        return 0.0;
    }
    for (int i = 1; i <= SHADOW_STEPS; i++) {
        vec3 q = mix(p, lamp, float(i) / float(SHADOW_STEPS + 1));
        vec4 clip = lampViewProj * vec4(q, 1.0);
        if (clip.w <= 0.0) {
            continue;
        }
        vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
        if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
            continue;
        }
        float sceneDepth = texture(MainDepthSampler, uv).r;
        if (sceneDepth <= 0.0) {
            continue;
        }
        float behind = viewDistance(q) - LAMP_NEAR / sceneDepth;
        if (behind > SHADOW_BIAS && behind < SHADOW_THICKNESS && !insideWearer(positionAt(uv, sceneDepth), lamp, forward)) {
            return 0.0;
        }
    }
    return lit;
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

// Part of the ray from the eye inside the beam's cone and range, empty when x >= y.
// lamp is relative to the eye
vec2 beamSegment(vec3 lamp, vec3 forward, float cosAngle, float range, vec3 viewDir, float viewLength) {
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

    // Inside the cone where (c + a t)^2 >= k |o + t viewDir|^2, the half space above already dropped the backward nappe
    float k = cosAngle * cosAngle;
    float qa = a * a - k;
    float qb = a * c - k * od;
    float disc = qb * qb - qa * (c * c - k * oo);
    if (qa < 0.0) {
        if (disc <= 0.0) {
            return vec2(1.0, 0.0);
        }
        float s = sqrt(disc);
        segment.x = max(segment.x, (-qb + s) / qa);
        segment.y = min(segment.y, (-qb - s) / qa);
    } else if (qa > 0.0 && disc > 0.0) {
        float s = sqrt(disc);
        if (a > 0.0) {
            segment.x = max(segment.x, (-qb + s) / qa);
        } else {
            segment.y = min(segment.y, (-qb - s) / qa);
        }
    }
    return segment;
}

float hazeAlong(vec3 lamp, vec3 forward, int code, vec3 viewDir, float viewLength, float jitter) {
    vec2 segment = beamSegment(lamp, forward, HAZE_CONE_COS, headlamp_range(code), viewDir, viewLength);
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
    // A saturated disc with a one pixel edge, so its size follows facing instead of where a gaussian crosses white over whatever is behind it
    float core = 2.0 * (1.0 - smoothstep(radius * facing - 0.5 * pixelAngle, radius * facing + 0.5 * pixelAngle, offset));
    float halo = 0.25 * exp(-0.5 * pow(offset / (radius * 6.0), 2.0)) * headlamp_level_gain(headlamp_level_of(code));
    return (core + halo) * facing;
}

void main() {
    ivec2 pixel = ivec2(gl_FragCoord.xy);
    vec4 base = texelFetch(MainSampler, pixel, 0);
    float depth = texelFetch(MainDepthSampler, pixel, 0).r;
    bool sky = depth <= 0.0;

    vec3 p = sky ? vec3(0.0) : positionAt(texCoord, depth);
    vec3 n = sky ? vec3(0.0) : normalAt(pixel, p);
    // beamSegment already clips each lamp to its own range
    float viewLength = sky ? 1e30 : length(p - lampEye);
    vec4 onRay = lampInvViewProj * vec4(texCoord * 2.0 - 1.0, 0.5, 1.0);
    // That point is only about 0.1 blocks from the eye, so it has to be measured from the real eye
    vec3 viewDir = normalize(onRay.xyz / onRay.w - lampEye);
    float pixelAngle = length(dFdy(viewDir));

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
        glow += lensGlow(lamp - lampEye, forward, code, viewDir, sky ? 1e30 : viewLength, pixelAngle);
        if (sky) {
            continue;
        }

        vec3 toLamp = normalize(lamp - p);
        float facing = dot(n, toLamp);
        // A surface facing away from the lamp is the far side of a wall, which is the common leak
        if (facing <= 0.0) {
            continue;
        }
        float strength = beam(lamp, forward, code, p);
        if (strength <= 0.001) {
            continue;
        }
        // Same surface shading as the wearer's own lamp in headlamp_light
        gain += strength * mix(0.25, 1.0, facing) * occlusion(p, lamp, forward, slot);
    }
    gain *= faceShade(n) * OTHER_GAIN;

    // The frame holds albedo times light, the wearer's own lamp adds albedo times lamp light screen blended over the light.
    // Opaque terrain stores its texture's luma in alpha (headlamp_store_albedo), everything else leaves 1 and gets a typical luma assumed.
    // The hue comes from the frame where it has enough precision, near-black pixels get a flat one
    float luma = dot(base.rgb, vec3(0.2126, 0.7152, 0.0722));
    float trust = smoothstep(ALBEDO_TRUST.x, ALBEDO_TRUST.y, luma);
    bool stored = base.a < 0.99;
    float albedoLuma = stored ? max(base.a, 0.02) : mix(FallbackAlbedo, ALBEDO_GUESS, trust);
    float light = clamp(luma / (stored ? albedoLuma : ALBEDO_GUESS), 0.0, 1.0);
    vec3 hue = mix(vec3(1.0), base.rgb / max(luma, 1e-4), ALBEDO_HUE);
    hue = mix(FALLBACK_HUE, hue, trust);
    vec3 albedo = min(hue * albedoLuma, vec3(1.0));
    vec3 lit = base.rgb + albedo * HEADLAMP_COLOR * gain * (1.0 - light) + HEADLAMP_COLOR * (Haze * haze * HAZE_SCALE + glow);
    // Scaled down as a whole so an overexposed spot keeps its colour instead of going white
    lit /= max(1.0, max(lit.r, max(lit.g, lit.b)));
    fragColor = vec4(lit, base.a);
}
