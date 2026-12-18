#version 330
#extension GL_ARB_separate_shader_objects : require

#include <minecraft:globals.glsl>
#include <mineinabyss:lamp_common.glsl>

uniform sampler2D LampFlagsSampler;

layout(location = 0) flat out ivec2 extent;

// Covers only the reserved region, a post pass leaves its output untouched outside the triangle.
// The addon's tiles widen it, without them real outlines in that corner have to survive
void main() {
    bool tiles = texelFetch(LampFlagsSampler, ivec2(0), 0).r > 0.5;
    extent = tiles ? ivec2(LAMP_RESERVED_WIDTH, LAMP_RESERVED_HEIGHT) : ivec2(LAMP_REGION_WIDTH, LAMP_REGION_HEIGHT);
    ivec2 size = ivec2(ScreenSize);
    vec2 low = vec2(LAMP_ORIGIN(size) + ivec2(0, LAMP_REGION_HEIGHT) - ivec2(0, extent.y)) / ScreenSize * 2.0 - 1.0;
    vec2 high = vec2(LAMP_ORIGIN(size) + ivec2(extent.x, LAMP_REGION_HEIGHT)) / ScreenSize * 2.0 - 1.0;
    vec2 uv = vec2((gl_VertexIndex << 1) & 2, gl_VertexIndex & 2);
    gl_Position = vec4(low + uv * (high - low), 0.0, 1.0);
}
