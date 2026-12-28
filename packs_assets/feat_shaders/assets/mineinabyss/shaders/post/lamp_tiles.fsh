#version 330
#extension GL_ARB_separate_shader_objects : require

#include <mineinabyss:lamp_light_pack.glsl>
#include <mineinabyss:lamp_tiles.glsl>

uniform sampler2D ThicknessSampler;

layout(std140) uniform SamplerInfo {
    vec2 OutSize;
    vec2 ThicknessSize;
};

layout(location = 0) out vec4 fragColor;

// View distances between which each tile holds anything that could cast a shadow
void main() {
    ivec2 cells = lampHalfSize(ThicknessSize);
    ivec2 corner = ivec2(gl_FragCoord.xy) * LAMP_TILE;
    if (any(greaterThanEqual(corner, cells))) {
        discard;
    }
    float near = LAMP_SHADOW_FAR;
    float far = 0.0;
    for (int i = 0; i < LAMP_TILE * LAMP_TILE; i++) {
        vec4 seen = texelFetch(ThicknessSampler, min(corner + ivec2(i % LAMP_TILE, i / LAMP_TILE), cells - 1), 0);
        float dist = lampUnpackDistance(seen.xy);
        near = min(near, dist);
        far = max(far, dist + seen.z * LAMP_MAX_THICKNESS);
    }
    fragColor = vec4(lampPackDistance(near, false), lampPackDistance(far, true));
}
