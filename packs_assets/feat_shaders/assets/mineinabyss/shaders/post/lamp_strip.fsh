#version 330
#extension GL_ARB_separate_shader_objects : require

#include <minecraft:globals.glsl>
#include <mineinabyss:lamp_common.glsl>

layout(location = 0) out vec4 fragColor;

void main() {
    ivec2 local = ivec2(gl_FragCoord.xy) - lampReservedLow(ivec2(ScreenSize));
    // The triangle is twice the region in each direction
    if (any(lessThan(local, ivec2(0))) || any(greaterThanEqual(local, ivec2(LAMP_RESERVED_WIDTH, LAMP_RESERVED_HEIGHT)))) {
        discard;
    }
    fragColor = vec4(0.0);
}
