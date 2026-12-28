#version 330
#extension GL_ARB_separate_shader_objects : require

#include <mineinabyss:headlamp.glsl>
#include <mineinabyss:lamp_style.glsl>
#include <mineinabyss:lamp_light_pack.glsl>

/**
 * FallbackAlbedo: luma of the albedo assumed where the scene is too dark to hold one and none is stored in alpha
 */
uniform sampler2D MainSampler;
uniform sampler2D MainDepthSampler;
uniform sampler2D LightSampler;

layout(std140) uniform SamplerInfo {
    vec2 OutSize;
    vec2 MainSize;
};

layout(std140) uniform LampConfig {
    float FallbackAlbedo;
};

layout(location = 0) out vec4 fragColor;

// Average albedo of Minecraft textures, used to split a lit pixel into albedo and light
const float ALBEDO_GUESS = 0.4;
// Share of the pixel's hue kept in the albedo guess, the rest is the tint of the light already on it, like blue moonlight
const float ALBEDO_HUE = 0.75;
// Below this luma an 8 bit pixel's hue is mostly rounding, so the flat fallback colour takes over
const vec2 ALBEDO_TRUST = vec2(0.02, 0.08);
// Hue of the fallback albedo with a luma of 1, a typical wood, dirt and stone brown
const vec3 FALLBACK_HUE = vec3(1.25, 0.98, 0.68);
// Relative view distance difference at which a lit cell stops counting for a pixel, so light does not bleed across depth edges
const float DEPTH_SIGMA = 0.03;

// Weight of a cell some cells away along one axis, bilinear keeps texel edges hard and the quadratic spline rounds the steps of half resolution
float share(float d) {
    if (LAMP_PIXELATED) {
        return max(1.0 - d, 0.0);
    }
    return d < 0.5 ? 0.75 - d * d : 0.5 * (1.5 - d) * (1.5 - d);
}

// The cells around the pixel, each weighted down by how far its depth is from the pixel's.
// When none is on the same surface the closest in depth wins
vec2 upsampledLight(ivec2 pixel, float depth) {
    ivec2 cells = lampHalfSize(MainSize);
    vec2 at = vec2(pixel) * 0.5;
    vec2 sum = vec2(0.0);
    float total = 0.0;
    vec2 closest = vec2(0.0);
    float closestRel = 1e30;
    for (int i = 0; i < 9; i++) {
        ivec2 cell = ivec2(at + 0.5) + ivec2(i % 3, i / 3) - 1;
        vec2 d = abs(vec2(cell) - at);
        float w = share(d.x) * share(d.y);
        if (w <= 0.0) {
            continue;
        }
        cell = clamp(cell, ivec2(0), cells - 1);
        float cellDepth = texelFetch(MainDepthSampler, cell * 2, 0).r;
        // Depth is close to the near plane over the view distance, so this is about the relative distance difference
        float rel = abs(cellDepth - depth) / max(max(cellDepth, depth), 1e-6);
        vec2 light = lampUnpackLight(texelFetch(LightSampler, cell, 0));
        w *= headlamp_gaussian(rel / DEPTH_SIGMA);
        sum += light * w;
        total += w;
        if (rel < closestRel) {
            closestRel = rel;
            closest = light;
        }
    }
    return total > 1e-4 ? sum / total : closest;
}

void main() {
    ivec2 pixel = ivec2(gl_FragCoord.xy);
    vec4 base = texelFetch(MainSampler, pixel, 0);
    vec2 light = upsampledLight(pixel, texelFetch(MainDepthSampler, pixel, 0).r);
    bool stored = headlamp_has_albedo(base);
    float gain = light.x * (stored ? 1.0 : LAMP_UNSTORED_GAIN);

    // The frame holds albedo times light, the wearer's own lamp adds albedo times lamp light screen blended over the light.
    // Opaque terrain stores its texture's luma in alpha (headlamp_store_albedo), everything else leaves 1 and gets a typical luma assumed.
    // The hue comes from the frame where it has enough precision, near-black pixels get a flat one
    float luma = dot(base.rgb, vec3(0.2126, 0.7152, 0.0722));
    float trust = smoothstep(ALBEDO_TRUST.x, ALBEDO_TRUST.y, luma);
    float albedoLuma = stored ? max(base.a, 0.02) : mix(FallbackAlbedo, ALBEDO_GUESS, trust);
    float lit = clamp(luma / (stored ? albedoLuma : ALBEDO_GUESS), 0.0, 1.0);
    vec3 hue = mix(vec3(1.0), base.rgb / max(luma, 1e-4), ALBEDO_HUE);
    hue = mix(FALLBACK_HUE, hue, trust);
    vec3 albedo = min(hue * albedoLuma, vec3(1.0));
    vec3 color = base.rgb + albedo * HEADLAMP_COLOR * gain * (1.0 - lit) + HEADLAMP_COLOR * light.y;
    // Scaled down as a whole so an overexposed spot keeps its colour instead of going white
    color /= max(1.0, max(color.r, max(color.g, color.b)));
    fragColor = vec4(color, base.a);
}
