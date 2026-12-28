const uint MATERIAL_USE_MIP_OFFSET = 0u;
const uint MATERIAL_ALPHA_CUTOFF_OFFSET = 1u;

const float[4] ALPHA_CUTOFF = float[4](0.0, 0.1, 0.5, 1.0);

bool _material_use_mips(uint material) {
    return ((material >> MATERIAL_USE_MIP_OFFSET) & 1u) != 0u;
}

float _material_alpha_cutoff(uint material) {
    return ALPHA_CUTOFF[(material >> MATERIAL_ALPHA_CUTOFF_OFFSET) & 3u];
}

#if !defined(MINEINABYSS_TERRAIN_PATCHED) && !defined(OIT_ALPHA_ONLY)
#include <mineinabyss:headlamp.glsl>
layout(location = 12) in vec3 mia_HeadlampTint;
layout(location = 13) in vec3 mia_HeadlampViewPos;
layout(location = 14) flat in float mia_HeadlampState;
layout(location = 15) in vec3 mia_HeadlampGridPos;
#ifdef OIT_ACCUMULATE
#define MIA_STORE_ALBEDO(albedo)
#else
#define MIA_STORE_ALBEDO(albedo) headlamp_store_albedo(fragColor, albedo)
#endif
#define main() mia_sodium_main(vec4 v_Color); void main() { vec3 miaAlbedo = texture(u_BlockTex, v_TexCoord).rgb; vec3 miaLamp = headlamp_texel_light(mia_HeadlampViewPos, mia_HeadlampGridPos, mia_HeadlampState); mia_sodium_main(v_Color + vec4(mia_HeadlampTint * miaLamp, 0.0)); MIA_STORE_ALBEDO(miaAlbedo); } void mia_sodium_main(vec4 v_Color)
#endif
