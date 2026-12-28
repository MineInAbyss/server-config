#ifndef MIA_LAMP_COMMON_GLSL
#define MIA_LAMP_COMMON_GLSL

// Glow colour claim of a carrier display: red and green identify it, blue is slot + preset code * 8
const ivec2 LAMP_GLOW_RG = ivec2(0x4D, 0x1A);
const int LAMP_MAX = 8;

// Blue channel of every carrier texel, red is the marker id and green the corner
const int LAMP_TAG = 0xA7;
// Almost transparent, so the carrier blends away in the main pass while its outline still carries data
const int LAMP_TAG_ALPHA = 1;
const int LAMP_MARKER_ORIGIN = 0;
const int LAMP_MARKER_FORWARD = 1;
const int LAMP_MARKER_MATRICES = 2;

// The outline target is cleared to zero every frame, so a pixel holding this was written this frame
const float LAMP_MAGIC = 7.25;

// Lamp rows: xyz then magic for the origin marker, the same for the forward marker followed by the preset code
const int LAMP_PX_ORIGIN = 0;
const int LAMP_PX_FORWARD = 4;
const int LAMP_PX_PRESET = 8;
// Matrix row: ModelViewMat (view rotation) then ProjMat, both column-major, then magic
const int LAMP_PX_MODELVIEW = 0;
const int LAMP_PX_PROJ = 16;
const int LAMP_PX_MATRIX_MAGIC = 32;

const int LAMP_REGION_WIDTH = 33;
const int LAMP_REGION_HEIGHT = LAMP_MAX + 1;
const int LAMP_MATRIX_ROW = LAMP_MAX;

// Shadow map header in each slot row, written only by the client addon: the wearer's eye, the beam direction, the row in the maps and a magic
const int LAMP_PX_SHADOW_EYE = 9;
const int LAMP_PX_SHADOW_FORWARD = 12;
const int LAMP_PX_SHADOW_ROW = 15;
const int LAMP_PX_SHADOW_MAGIC = 16;
const float LAMP_SHADOW_MAGIC = 6.5;

// Vanilla camera near plane, in blocks
const float LAMP_NEAR = 0.05;

#ifndef LAMP_ORIGIN
// Crayon's RegionLayout would define this when the lamp is composed next to Sunscreen and Sundrive
#define LAMP_ORIGIN(size) ivec2(0, (size).y - LAMP_REGION_HEIGHT)
#endif

vec4 lampEncode(float value) {
    uint bits = floatBitsToUint(value);
    return vec4(float(bits & 255u), float((bits >> 8) & 255u), float((bits >> 16) & 255u), float(bits >> 24)) / 255.0;
}

float lampDecode(vec4 color) {
    uvec4 b = uvec4(round(color * 255.0));
    return uintBitsToFloat(b.r | (b.g << 8) | (b.b << 16) | (b.a << 24));
}

float lampData(sampler2D outline, int px, int row) {
    return lampDecode(texelFetch(outline, LAMP_ORIGIN(textureSize(outline, 0)) + ivec2(px, row), 0));
}

vec3 lampData3(sampler2D outline, int px, int row) {
    return vec3(lampData(outline, px, row), lampData(outline, px + 1, row), lampData(outline, px + 2, row));
}

bool lampMatricesValid(sampler2D outline) {
    return lampData(outline, LAMP_PX_MATRIX_MAGIC, LAMP_MATRIX_ROW) == LAMP_MAGIC;
}

bool lampSlotValid(sampler2D outline, int slot) {
    return lampData(outline, LAMP_PX_ORIGIN + 3, slot) == LAMP_MAGIC && lampData(outline, LAMP_PX_FORWARD + 3, slot) == LAMP_MAGIC;
}

bool lampShadowValid(sampler2D outline, int slot) {
    return lampData(outline, LAMP_PX_SHADOW_MAGIC, slot) == LAMP_SHADOW_MAGIC;
}

// Column-major, as rendertype_outline.fsh writes it
mat4 lampMatrix(sampler2D outline, int px, int row) {
    mat4 m;
    for (int i = 0; i < 16; i++) {
        m[i / 4][i % 4] = lampData(outline, px + i, row);
    }
    return m;
}

#endif
