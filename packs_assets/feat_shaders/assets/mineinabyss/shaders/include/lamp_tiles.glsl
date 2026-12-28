#ifndef MIA_LAMP_TILES_GLSL
#define MIA_LAMP_TILES_GLSL

// Half resolution cells per side of a tile, and tiles per side of a block
const int LAMP_TILE = 8;
// In blocks
const float LAMP_MAX_THICKNESS = 4.0;
// In blocks, nothing farther from the viewer casts a shadow
const float LAMP_SHADOW_FAR = 128.0;

// Rounded down for the near side of a tile and up for the far side, so a tile never claims less than it holds
vec2 lampPackDistance(float dist, bool up) {
    float v = clamp(dist / LAMP_SHADOW_FAR, 0.0, 1.0) * 65535.0;
    v = up ? ceil(v) : floor(v);
    float high = floor(v / 256.0);
    return vec2(high, v - high * 256.0) / 255.0;
}

float lampUnpackDistance(vec2 texel) {
    return dot(texel, vec2(65280.0, 255.0) / 65535.0 * LAMP_SHADOW_FAR);
}

#endif
