#ifndef MINECRAFT_SAMPLE_LIGHTMAP_GLSL
#define MINECRAFT_SAMPLE_LIGHTMAP_GLSL

// core/lightmap.fsh hides the headlamp state in the lightmap alpha, which vanilla shaders such as text and particles would otherwise multiply into their colour
vec4 sample_lightmap(sampler2D lightMap, ivec2 uv) {
    return vec4(texture(lightMap, clamp((uv / 256.0) + 0.5 / 16.0, vec2(0.5 / 16.0), vec2(15.5 / 16.0))).rgb, 1.0);
}

#endif
