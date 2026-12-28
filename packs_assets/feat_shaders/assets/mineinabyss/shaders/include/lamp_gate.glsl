#ifndef MIA_LAMP_GATE_GLSL
#define MIA_LAMP_GATE_GLSL

#include <mineinabyss:lamp_common.glsl>

uniform sampler2D OutlineSampler;

layout(location = 0) out vec2 texCoord;
layout(location = 1) flat out mat4 lampViewProj;
// The way through the lower left screen corner and the steps from there to the right and to the top, each one block of view distance long.
// They are linear across the screen, so a point is lampEye plus its pixel's way times its view distance
layout(location = 5) flat out vec3 lampWay;
layout(location = 6) flat out vec3 lampWayRight;
layout(location = 7) flat out vec3 lampWayUp;
// Clip w row, so dot(lampViewRow.xyz, p) + lampViewRow.w is the view distance of p, view bobbing included
layout(location = 9) flat out vec4 lampViewRow;
// View bobbing is a translation inside ProjMat, so while the viewer walks the frame is seen from up to 0.11 blocks off the camera-relative origin
layout(location = 10) flat out vec3 lampEye;
// View distance is lampDepth.x / (depth + lampDepth.y)
layout(location = 11) flat out vec2 lampDepth;

// Outside the clip volume, so the triangle is never drawn
const vec4 LAMP_DROPPED = vec4(2.0, 2.0, 2.0, 1.0);

vec3 lampUnproject(mat4 inverseViewProj, vec3 ndc) {
    vec4 h = inverseViewProj * vec4(ndc, 1.0);
    return h.xyz / h.w;
}

// scale is the share of the target the triangle covers in each direction, from the lower left corner
void lampGate(float scale) {
    texCoord = vec2((gl_VertexIndex << 1) & 2, gl_VertexIndex & 2);

    // Every lamp writes the matrix row, so without it there is no lamp
    if (!lampMatricesValid(OutlineSampler)) {
        gl_Position = LAMP_DROPPED;
        return;
    }

    mat4 modelView = lampMatrix(OutlineSampler, LAMP_PX_MODELVIEW, LAMP_MATRIX_ROW);
    mat4 proj = lampMatrix(OutlineSampler, LAMP_PX_PROJ, LAMP_MATRIX_ROW);
    lampViewProj = proj * modelView;
    mat4 inverseViewProj = inverse(lampViewProj);
    lampViewRow = vec4(lampViewProj[0][3], lampViewProj[1][3], lampViewProj[2][3], lampViewProj[3][3]);
    // Clip w is affine along a ray and zero at the eye
    vec3 a = lampUnproject(inverseViewProj, vec3(0.0, 0.0, 0.25));
    vec3 b = lampUnproject(inverseViewProj, vec3(0.0, 0.0, 0.75));
    float wa = dot(lampViewRow.xyz, a) + lampViewRow.w;
    float wb = dot(lampViewRow.xyz, b) + lampViewRow.w;
    lampEye = mix(a, b, wa / (wa - wb));
    vec3 corners[3];
    for (int i = 0; i < 3; i++) {
        corners[i] = lampUnproject(inverseViewProj, vec3(float(i & 1) * 2.0 - 1.0, float(i >> 1) * 2.0 - 1.0, 0.01)) - lampEye;
        corners[i] /= dot(lampViewRow.xyz, corners[i]);
    }
    lampWay = corners[0];
    lampWayRight = corners[1] - corners[0];
    lampWayUp = corners[2] - corners[0];
    // The far plane is a constant offset in the clip z row, bobbing may rotate the row but keeps it parallel to the w row
    vec3 zRow = vec3(lampViewProj[0][2], lampViewProj[1][2], lampViewProj[2][2]);
    float slope = -dot(zRow, lampViewRow.xyz) / dot(lampViewRow.xyz, lampViewRow.xyz);
    lampDepth = vec2(lampViewProj[3][2] + slope * lampViewRow.w, slope);
    // Twice the near plane means clip depth runs from minus one to one
    if (lampDepth.x > 1.5 * LAMP_NEAR) {
        lampDepth = vec2(0.5 * lampDepth.x, 0.5 * (slope - 1.0));
    }
    gl_Position = vec4(texCoord * 2.0 * scale - 1.0, 0.0, 1.0);
}

#endif
