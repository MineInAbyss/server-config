#version 330
#extension GL_ARB_separate_shader_objects : require

#include <minecraft:fog.glsl>
#include <minecraft:dynamictransforms.glsl>
#include <minecraft:projection.glsl>
#include <minecraft:sample_lightmap.glsl>
#include <mineinabyss:headlamp.glsl>

layout(location = 0) in vec3 Position;
layout(location = 1) in vec4 Color;
layout(location = 2) in ivec2 UV2;

uniform sampler2D Sampler2;

layout(location = 0) out float sphericalVertexDistance;
layout(location = 1) out float cylindricalVertexDistance;
layout(location = 2) flat out vec4 vertexColor;
layout(location = 3) flat out float headlampState;

void main() {
    vec4 viewPos = ModelViewMat * vec4(Position, 1.0);
    gl_Position = ProjMat * viewPos;

    sphericalVertexDistance = fog_spherical_distance(Position);
    cylindricalVertexDistance = fog_cylindrical_distance(Position);
    headlampState = headlamp_read_state(Sampler2);
    vec3 light = sample_lightmap(Sampler2, UV2).rgb;
    light = headlamp_add(light, headlamp_light(viewPos.xyz, vec3(0.0, 0.0, 1.0), headlampState));
    vertexColor = Color * ColorModulator * vec4(light, 1.0);
}
