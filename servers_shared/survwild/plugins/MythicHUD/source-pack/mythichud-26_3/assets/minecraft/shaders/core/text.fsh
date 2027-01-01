#version 330
#extension GL_ARB_separate_shader_objects : require

#if !defined(IS_GUI) && !defined(IS_SEE_THROUGH)
#include <minecraft:fog.glsl>
#include <mineinabyss:overlay_camera.glsl>
#endif

#include <minecraft:dynamictransforms.glsl>
#include <minecraft:oit.glsl>

uniform sampler2D Sampler0;

#if !defined(IS_GUI) && !defined(IS_SEE_THROUGH)
layout(location = 0) in float sphericalVertexDistance;
layout(location = 1) in float cylindricalVertexDistance;
#endif

layout(location = 2) in vec4 vertexColor;
layout(location = 3) in vec2 texCoord0;

#ifndef OIT_ALPHA_ONLY
layout(location = 0) out vec4 fragColor;
#endif

#if !defined(IS_GUI) && !defined(IS_SEE_THROUGH) && !defined(IS_GRAYSCALE)
// Font textures are not smoothed, which leaves the strokes of drawn art uneven at any size but its own.
// Only the color is averaged, since the page shader needs hard edges
vec3 overlay_color(vec4 nearest) {
    vec2 across = dFdx(texCoord0);
    vec2 down = dFdy(texCoord0);
    vec2 size = vec2(textureSize(Sampler0, 0));
    vec2 texels = vec2(length(across * size), length(down * size));
    if (all(lessThan(abs(texels - 1.0), vec2(0.02)))) return nearest.rgb;

    const int STEPS = 4;
    vec4 sum = vec4(0.0);
    for (int x = 0; x < STEPS; x++) {
        for (int y = 0; y < STEPS; y++) {
            vec2 spot = (vec2(x, y) + 0.5) / float(STEPS) - 0.5;
            vec4 texel = textureLod(Sampler0, texCoord0 + across * spot.x + down * spot.y, 0.0);
            sum += vec4(texel.rgb * texel.a, texel.a);
        }
    }
    return sum.a > 0.0 ? sum.rgb / sum.a : nearest.rgb;
}
#endif

vec4 calculateFinalColor(vec4 color) {
    #ifdef OIT_ACCUMULATE
    color = sampleColorForAccumulation(color);
    #endif

    #if !defined(IS_SEE_THROUGH) && !defined(IS_GUI)

    #ifdef OIT_ACCUMULATE
    vec4 fogColor = vec4(FogColor.rgb * color.a, FogColor.a);
    #else
    vec4 fogColor = FogColor;
    #endif

    color = apply_fog(color, sphericalVertexDistance, cylindricalVertexDistance, FogEnvironmentalStart, FogEnvironmentalEnd, FogRenderDistanceStart, FogRenderDistanceEnd, fogColor);
    #endif

    return color;
}

void main() {
    #ifdef IS_GRAYSCALE
    vec4 texColor = texture(Sampler0, texCoord0).rrrr;
    #else
    vec4 texColor = texture(Sampler0, texCoord0);
    #if !defined(IS_GUI) && !defined(IS_SEE_THROUGH)
    if (mia_overlay_camera()) texColor.rgb = overlay_color(texColor);
    #endif
    #endif

    vec4 color = texColor * vertexColor * ColorModulator;

    #if !defined(IS_GUI) && !defined(IS_SEE_THROUGH)
    // The page shader needs to know what is behind translucent text, so every other pixel of it stays free
    if (vertexColor.a < 0.9 && mia_overlay_camera()) {
        if (mod(floor(gl_FragCoord.x) + floor(gl_FragCoord.y), 2.0) > 0.5) discard;
        color.a = texColor.a;
    }
    #endif

    if (color.a < 0.1) {
        discard;
    }

    #ifdef OIT_ALPHA_ONLY
    executeAlphaOnlyPhase(gl_FragCoord.z, color.a);
    #else
    fragColor = calculateFinalColor(color);
    #endif
}
