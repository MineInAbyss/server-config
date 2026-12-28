#version 330
#extension GL_ARB_separate_shader_objects : require

#if !defined(IS_GUI) && !defined(IS_SEE_THROUGH)
#include <minecraft:fog.glsl>
#include <minecraft:sample_lightmap.glsl>
#endif

#include <minecraft:dynamictransforms.glsl>
#include <minecraft:projection.glsl>
#include <mineinabyss:fov.glsl>
#include <mineinabyss:advancement_screen.glsl>

layout(location = 0) in vec3 Position;
layout(location = 1) in vec4 Color;
layout(location = 2) in vec2 UV0;
#if !defined(IS_GUI) && !defined(IS_SEE_THROUGH)
layout(location = 3) in ivec2 UV2;
#endif

#if !defined(IS_GUI) && !defined(IS_SEE_THROUGH)
uniform sampler2D Sampler2;
layout(location = 0) out float sphericalVertexDistance;
layout(location = 1) out float cylindricalVertexDistance;
#endif

layout(location = 2) out vec4 vertexColor;
layout(location = 3) out vec2 texCoord0;

#if defined(IS_GUI)
#define MH_VERSION 9
#include <minecraft:mythichud_utils.glsl>
#endif

void main() {
    gl_Position = mia_fov_fix(ProjMat * ModelViewMat * vec4(Position, 1.0), Position);

#if !defined(IS_GUI) && !defined(IS_SEE_THROUGH)
    sphericalVertexDistance = mia_fog_distance(fog_spherical_distance(Position), Position);
    cylindricalVertexDistance = mia_fog_distance(fog_cylindrical_distance(Position), Position);
    vertexColor = Color * sample_lightmap(Sampler2, UV2);
#else
    vertexColor = Color;
#endif

#if defined(IS_GUI)
    if (mia_advancement_key_held() && (mia_screen_title(Position.xy) || mia_done_button(Position.xy))) vertexColor.a = 0.0;
#endif
    texCoord0 = UV0;

#if defined(IS_GUI)
    applyCustomHud();
#endif
}
