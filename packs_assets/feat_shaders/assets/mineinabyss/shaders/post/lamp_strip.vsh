#version 330
#extension GL_ARB_separate_shader_objects : require

#include <minecraft:globals.glsl>
#include <mineinabyss:lamp_common.glsl>

// Covers only the reserved corner, a post pass leaves its output untouched outside the triangle
void main() {
    vec2 low = vec2(lampReservedLow(ivec2(ScreenSize))) / ScreenSize * 2.0 - 1.0;
    vec2 high = low + vec2(LAMP_RESERVED_WIDTH, LAMP_RESERVED_HEIGHT) / ScreenSize * 2.0;
    vec2 uv = vec2((gl_VertexIndex << 1) & 2, gl_VertexIndex & 2);
    gl_Position = vec4(low + uv * (high - low), 0.0, 1.0);
}
