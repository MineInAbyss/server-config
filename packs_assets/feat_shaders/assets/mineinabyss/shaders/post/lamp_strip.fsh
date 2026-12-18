#version 330
#extension GL_ARB_separate_shader_objects : require

#include <minecraft:globals.glsl>
#include <mineinabyss:lamp_common.glsl>

layout(location = 0) flat in ivec2 extent;

layout(location = 0) out vec4 fragColor;

void main() {
    ivec2 size = ivec2(ScreenSize);
    ivec2 low = LAMP_ORIGIN(size) + ivec2(0, LAMP_REGION_HEIGHT) - ivec2(0, extent.y);
    ivec2 local = ivec2(gl_FragCoord.xy) - low;
    // The triangle is twice the region in each direction
    if (any(lessThan(local, ivec2(0))) || any(greaterThanEqual(local, extent))) {
        discard;
    }
    fragColor = vec4(0.0);
}
