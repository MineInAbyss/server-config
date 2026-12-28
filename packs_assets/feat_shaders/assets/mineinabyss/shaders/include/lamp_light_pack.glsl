#ifndef MIA_LAMP_LIGHT_PACK_GLSL
#define MIA_LAMP_LIGHT_PACK_GLSL

// light.x is gain, which lights the surface through its albedo, light.y is haze and lens glow added on top.
// Up to three lamps of the brightest level stay below these
const vec2 LAMP_LIGHT_RANGE = vec2(8.0, 16.0);

// Post targets cannot be sized relative to the screen, so the half resolution light fills the lower left quarter of a full one
ivec2 lampHalfSize(vec2 size) {
    return (ivec2(size) + 1) / 2;
}

// Post targets are 8 bit, so each value spans two channels, high bytes in xy and low bytes in zw
vec4 lampPackLight(vec2 light) {
    vec2 bits = round(clamp(light / LAMP_LIGHT_RANGE, 0.0, 1.0) * 65535.0);
    vec2 high = floor(bits / 256.0);
    return vec4(high, bits - high * 256.0) / 255.0;
}

vec2 lampUnpackLight(vec4 texel) {
    vec4 bytes = round(texel * 255.0);
    return (bytes.xy * 256.0 + bytes.zw) / 65535.0 * LAMP_LIGHT_RANGE;
}

#endif
