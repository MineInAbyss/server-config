#version 330
#extension GL_ARB_separate_shader_objects : require

#include <minecraft:fog.glsl>
#include <minecraft:dynamictransforms.glsl>
#include <minecraft:oit.glsl>
#include <mineinabyss:headlamp_fragment.glsl>

uniform sampler2D Sampler0;

layout(location = 0) in float sphericalVertexDistance;
layout(location = 1) in float cylindricalVertexDistance;
layout(location = 2) in vec4 vertexColor;
layout(location = 3) in vec2 texCoord0;
#ifndef OIT_ALPHA_ONLY
layout(location = 4) in vec3 headlampTint;
layout(location = 5) in vec3 headlampViewPos;
layout(location = 6) flat in float headlampState;
#endif

#ifndef OIT_ALPHA_ONLY
layout(location = 0) out vec4 fragColor;
#endif

vec4 calculateFinalColor(vec4 color) {
    #ifdef OIT_ACCUMULATE
    color = sampleColorForAccumulation(color);
    vec4 fogColor = vec4(FogColor.rgb * color.a, FogColor.a);
    #else
    vec4 fogColor = FogColor;
    #endif

    return apply_fog(color, sphericalVertexDistance, cylindricalVertexDistance, FogEnvironmentalStart, FogEnvironmentalEnd, FogRenderDistanceStart, FogRenderDistanceEnd, fogColor);
}

void main() {
    #ifndef OIT_ALPHA_ONLY
    vec3 headlampNormal = headlamp_face_normal(headlampViewPos);
    #endif

    vec4 albedo = texture(Sampler0, texCoord0);
    vec4 color = albedo * vertexColor;
    #ifndef OIT_ALPHA_ONLY
    color.rgb += albedo.rgb * headlampTint * headlamp_light(headlampViewPos, headlampNormal, headlampState);
    #endif
    color *= ColorModulator;
    #ifdef ALPHA_CUTOUT
    if (color.a < ALPHA_CUTOUT) {
        discard;
    }
    #endif

    #ifdef OIT_ALPHA_ONLY
    executeAlphaOnlyPhase(gl_FragCoord.z, color.a);
    #else
    fragColor = calculateFinalColor(color);
    #endif
}
