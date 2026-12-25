#version 330
#extension GL_ARB_separate_shader_objects : require

#include <minecraft:dynamictransforms.glsl>

uniform sampler2D Sampler0;

layout(location = 0) in vec2 texCoord0;
layout(location = 1) in vec4 vertexColor;
layout(location = 2) in float overlayHidden;

layout(location = 0) out vec4 fragColor;

void main() {
    vec4 color = texture(Sampler0, texCoord0) * vertexColor;
    // Only 1 where all corners match, other sprites can share some of them
    if (color.a == 0.0 || overlayHidden > 0.9999) {
        discard;
    }
    fragColor = color * ColorModulator;
}
