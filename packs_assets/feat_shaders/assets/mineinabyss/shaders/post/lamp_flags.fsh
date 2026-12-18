#version 330
#extension GL_ARB_separate_shader_objects : require

#include <mineinabyss:lamp_common.glsl>

uniform sampler2D OutlineSampler;

layout(location = 0) out vec4 fragColor;

// lamp_strip writes the outline target, so it cannot read the flag from there itself
void main() {
    fragColor = vec4(lampTilesPresent(OutlineSampler) ? 1.0 : 0.0);
}
