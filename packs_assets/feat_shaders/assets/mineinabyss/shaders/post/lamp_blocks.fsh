#version 330
#extension GL_ARB_separate_shader_objects : require

#include <mineinabyss:lamp_tiles.glsl>

uniform sampler2D TilesSampler;

layout(location = 0) out vec4 fragColor;

// The same as lamp_tiles for a square of tiles, those off the screen hold zeros
void main() {
    ivec2 corner = ivec2(gl_FragCoord.xy) * LAMP_TILE;
    float near = LAMP_SHADOW_FAR;
    float far = 0.0;
    for (int i = 0; i < LAMP_TILE * LAMP_TILE; i++) {
        vec4 tile = texelFetch(TilesSampler, corner + ivec2(i % LAMP_TILE, i / LAMP_TILE), 0);
        float tileFar = lampUnpackDistance(tile.zw);
        near = min(near, tileFar > 0.0 ? lampUnpackDistance(tile.xy) : LAMP_SHADOW_FAR);
        far = max(far, tileFar);
    }
    fragColor = vec4(lampPackDistance(near, false), lampPackDistance(far, true));
}
