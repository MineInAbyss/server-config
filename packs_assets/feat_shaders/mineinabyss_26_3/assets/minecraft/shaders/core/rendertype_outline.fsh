#version 330
#extension GL_ARB_separate_shader_objects : require

#include <minecraft:dynamictransforms.glsl>
#include <minecraft:projection.glsl>
#include <minecraft:globals.glsl>
#include <mineinabyss:lamp_common.glsl>

uniform sampler2D Sampler0;

layout(location = 0) in vec4 vertexColor;
layout(location = 1) in vec2 texCoord0;
layout(location = 2) flat in int lampMarker;
layout(location = 3) flat in vec3 lampPosition;
layout(location = 4) flat in int lampCode;

layout(location = 0) out vec4 fragColor;

float lampValue() {
    int i = int(gl_FragCoord.x) - LAMP_ORIGIN(ivec2(ScreenSize)).x;
    if (lampMarker == LAMP_MARKER_MATRICES) {
        if (i < LAMP_PX_PROJ) {
            return ModelViewMat[(i - LAMP_PX_MODELVIEW) / 4][(i - LAMP_PX_MODELVIEW) % 4];
        }
        if (i < LAMP_PX_MATRIX_MAGIC) {
            return ProjMat[(i - LAMP_PX_PROJ) / 4][(i - LAMP_PX_PROJ) % 4];
        }
        return LAMP_MAGIC;
    }
    if (i == LAMP_PX_PRESET) {
        return float(lampCode);
    }
    int k = i - (lampMarker == LAMP_MARKER_ORIGIN ? LAMP_PX_ORIGIN : LAMP_PX_FORWARD);
    return k < 3 ? lampPosition[k] : LAMP_MAGIC;
}

void main() {
    if (lampMarker >= 0) {
        fragColor = lampEncode(lampValue());
        return;
    }

    vec4 color = texture(Sampler0, texCoord0);
    if (color.a == 0.0) {
        discard;
    }
    fragColor = vec4(ColorModulator.rgb * vertexColor.rgb, ColorModulator.a);
}
