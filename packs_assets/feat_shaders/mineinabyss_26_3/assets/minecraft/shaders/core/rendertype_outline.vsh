#version 330
#extension GL_ARB_separate_shader_objects : require

#include <minecraft:dynamictransforms.glsl>
#include <minecraft:projection.glsl>
#include <minecraft:globals.glsl>
#include <mineinabyss:lamp_common.glsl>

uniform sampler2D Sampler0;

layout(location = 0) in vec3 Position;
layout(location = 1) in vec4 Color;
layout(location = 2) in vec2 UV0;

layout(location = 0) out vec4 vertexColor;
layout(location = 1) out vec2 texCoord0;
// -1 is a vanilla outline quad, 0 and up is a lamp marker
layout(location = 2) flat out int lampMarker;
layout(location = 3) flat out vec3 lampPosition;
layout(location = 4) flat out int lampCode;

vec4 lampPixelToClip(vec2 pixel) {
    pixel += vec2(LAMP_ORIGIN(ivec2(ScreenSize)));
    return vec4(pixel / ScreenSize * 2.0 - 1.0, 0.5, 1.0);
}

void main() {
    gl_Position = ProjMat * ModelViewMat * vec4(Position, 1.0);

    vertexColor = Color;
    texCoord0 = UV0;
    lampMarker = -1;
    lampCode = 0;
    lampPosition = Position;

    ivec3 glow = ivec3(round(Color.rgb * 255.0));
    if (glow.rg != LAMP_GLOW_RG) {
        return;
    }
    int slot = glow.b % LAMP_MAX;
    lampCode = glow.b / LAMP_MAX;

    ivec2 dims = textureSize(Sampler0, 0);
    ivec2 texelPos = min(ivec2(UV0 * vec2(dims)), dims - 1);
    ivec4 texel = ivec4(round(texelFetch(Sampler0, texelPos, 0) * 255.0));
    if (texel.b != LAMP_TAG || texel.a != LAMP_TAG_ALPHA || texel.r > LAMP_MARKER_MATRICES) {
        // A carrier is never meant to draw a visible glow
        gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
        return;
    }

    lampMarker = texel.r;
    int corner = texel.g & 3;
    ivec2 span;
    int row;
    if (lampMarker == LAMP_MARKER_MATRICES) {
        span = ivec2(0, LAMP_REGION_WIDTH);
        row = LAMP_MATRIX_ROW;
    } else {
        span = lampMarker == LAMP_MARKER_ORIGIN ? ivec2(LAMP_PX_ORIGIN, LAMP_PX_ORIGIN + 4) : ivec2(LAMP_PX_FORWARD, LAMP_PX_PRESET + 1);
        row = slot;
    }

    // Same corner convention as Sundrive: texel x picks the left or right edge, texel y the top or bottom.
    // The model carries a north and a south face, whichever ends up clockwise is culled
    float x = float((corner & 1) == 0 ? span.x : span.y);
    float y = float((corner & 2) == 0 ? row + 1 : row);
    gl_Position = lampPixelToClip(vec2(x, y));
}
