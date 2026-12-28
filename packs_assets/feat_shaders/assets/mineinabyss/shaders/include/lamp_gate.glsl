#ifndef MIA_LAMP_GATE_GLSL
#define MIA_LAMP_GATE_GLSL

#include <mineinabyss:lamp_common.glsl>

uniform sampler2D OutlineSampler;

layout(location = 0) out vec2 texCoord;
layout(location = 1) flat out mat4 lampViewProj;
layout(location = 5) flat out mat4 lampInvViewProj;
// Clip w row, so dot(lampViewRow.xyz, p) + lampViewRow.w is the view distance the depth buffer holds, view bobbing included
layout(location = 9) flat out vec4 lampViewRow;
// View bobbing is a translation inside ProjMat, so while the viewer walks the frame is seen from up to 0.11 blocks off the camera-relative origin
layout(location = 10) flat out vec3 lampEye;

vec3 lampUnproject(vec3 ndc) {
    vec4 h = lampInvViewProj * vec4(ndc, 1.0);
    return h.xyz / h.w;
}

// scale is the share of the target the triangle covers in each direction, from the lower left corner
void lampGate(float scale) {
    texCoord = vec2((gl_VertexIndex << 1) & 2, gl_VertexIndex & 2);

    // Every lamp writes the matrix row, so without it there is no lamp and the triangle is dropped
    if (!lampMatricesValid(OutlineSampler)) {
        gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
        lampViewProj = mat4(1.0);
        lampInvViewProj = mat4(1.0);
        lampViewRow = vec4(0.0);
        lampEye = vec3(0.0);
        return;
    }

    mat4 modelView = lampMatrix(OutlineSampler, LAMP_PX_MODELVIEW, LAMP_MATRIX_ROW);
    mat4 proj = lampMatrix(OutlineSampler, LAMP_PX_PROJ, LAMP_MATRIX_ROW);
    lampViewProj = proj * modelView;
    lampInvViewProj = inverse(lampViewProj);
    lampViewRow = vec4(lampViewProj[0][3], lampViewProj[1][3], lampViewProj[2][3], lampViewProj[3][3]);
    // Clip w is affine along a ray and zero at the eye
    vec3 a = lampUnproject(vec3(0.0, 0.0, 0.25));
    vec3 b = lampUnproject(vec3(0.0, 0.0, 0.75));
    float wa = dot(lampViewRow.xyz, a) + lampViewRow.w;
    float wb = dot(lampViewRow.xyz, b) + lampViewRow.w;
    lampEye = mix(a, b, wa / (wa - wb));
    gl_Position = vec4(texCoord * 2.0 * scale - 1.0, 0.0, 1.0);
}

#endif
