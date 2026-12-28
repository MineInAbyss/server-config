#ifndef MIA_LAMP_SCENE_GLSL
#define MIA_LAMP_SCENE_GLSL

#include <mineinabyss:lamp_light_pack.glsl>

uniform sampler2D MainSampler;
uniform sampler2D MainDepthSampler;

layout(location = 1) flat in mat4 lampViewProj;
layout(location = 5) flat in vec3 lampWay;
layout(location = 6) flat in vec3 lampWayRight;
layout(location = 7) flat in vec3 lampWayUp;
layout(location = 9) flat in vec4 lampViewRow;
layout(location = 10) flat in vec3 lampEye;
layout(location = 11) flat in vec2 lampDepth;

float sceneDistance(float depth) {
    return lampDepth.x / (depth + lampDepth.y);
}

// From the eye through a point of the screen, one block of view distance long
vec3 wayThrough(vec2 uv) {
    return lampWay + uv.x * lampWayRight + uv.y * lampWayUp;
}

// Screen pixels in xy and one over the view distance in z, all three are linear along a straight line in the world
vec3 screenAt(vec4 clip) {
    return vec3((clip.xy / clip.w * 0.5 + 0.5) * MainSize, 1.0 / clip.w);
}

float depthAt(ivec2 pixel) {
    return texelFetch(MainDepthSampler, clamp(pixel, ivec2(0), ivec2(MainSize) - 1), 0).r;
}

vec3 positionAtPixel(ivec2 pixel) {
    return lampEye + wayThrough((vec2(pixel) + 0.5) / MainSize) * sceneDistance(depthAt(pixel));
}

// Depth is linear across the screen on a flat face, so the side whose next two pixels run straight into this one is on the same face
vec3 normalAt(ivec2 pixel, vec3 p) {
    float depth = depthAt(pixel);
    vec3 d[2];
    for (int i = 0; i < 2; i++) {
        ivec2 o = ivec2(1 - i, i);
        float before = abs(2.0 * depthAt(pixel - o) - depthAt(pixel - 2 * o) - depth);
        float after = abs(2.0 * depthAt(pixel + o) - depthAt(pixel + 2 * o) - depth);
        d[i] = before < after ? p - positionAtPixel(pixel - o) : positionAtPixel(pixel + o) - p;
    }
    vec3 n = normalize(cross(d[0], d[1]));
    // Facing the camera, which sits at the origin of camera-relative space
    return dot(n, p) > 0.0 ? -n : n;
}

#endif
