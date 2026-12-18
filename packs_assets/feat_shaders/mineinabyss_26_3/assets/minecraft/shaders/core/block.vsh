#version 330
#extension GL_ARB_separate_shader_objects : require

#include <minecraft:fog.glsl>
#include <minecraft:dynamictransforms.glsl>
#include <minecraft:projection.glsl>
#include <minecraft:sample_lightmap.glsl>
#include <mineinabyss:headlamp.glsl>

layout(location = 0) in vec3 Position;
layout(location = 1) in vec4 Color;
layout(location = 2) in vec2 UV0;
layout(location = 3) in ivec2 UV2;

#ifndef OIT_ALPHA_ONLY
uniform sampler2D Sampler2;
#endif

layout(location = 0) out float sphericalVertexDistance;
layout(location = 1) out float cylindricalVertexDistance;
layout(location = 2) out vec4 vertexColor;
layout(location = 3) out vec2 texCoord0;
#ifndef OIT_ALPHA_ONLY
layout(location = 4) out vec3 headlampTint;
layout(location = 5) out vec3 headlampViewPos;
layout(location = 6) flat out float headlampState;
#endif

void main() {
    vec3 pos = Position + ModelOffset;
    vec4 viewPos = ModelViewMat * vec4(pos, 1.0);
    gl_Position = ProjMat * viewPos;

    sphericalVertexDistance = fog_spherical_distance(pos);
    cylindricalVertexDistance = fog_cylindrical_distance(pos);
    #ifndef OIT_ALPHA_ONLY
    vec4 lightMapColor = vec4(sample_lightmap(Sampler2, UV2).rgb, 1.0);
    vertexColor = Color * lightMapColor;
    headlampTint = Color.rgb * (vec3(1.0) - lightMapColor.rgb);
    headlampViewPos = viewPos.xyz;
    headlampState = headlamp_perspective(ProjMat) ? headlamp_read_state(Sampler2) : 0.0;
    #else
    vertexColor = Color;
    #endif
    texCoord0 = UV0;
}
