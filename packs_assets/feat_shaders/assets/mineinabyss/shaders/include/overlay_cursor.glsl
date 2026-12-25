#ifndef MINEINABYSS_OVERLAY_CURSOR_GLSL
#define MINEINABYSS_OVERLAY_CURSOR_GLSL

#include <mineinabyss:fov.glsl>

// The player rides a client side horse whose armor carries the marker color, see AimHorse.kt.
// The client turns the horse with the mouse, so the position of an armor vertex tells the player's yaw and pitch.
// Red is the marker, green the fit of the page and blue the yaw the page was opened at in 256 steps
const int CURSOR_MARKER = 254;

// Vanilla's armor model for undead horses: the front face of the neck box, its pivot, and the transforms around it
const vec2 NECK_UV_MIN = vec2(7.0, 42.0);
const vec2 NECK_UV_MAX = vec2(11.0, 54.0);
const vec2 NECK_X = vec2(-2.05, 1.95);
const float NECK_Y = 6.0;
const float NECK_Z = -2.0;
const float NECK_PIVOT_Y = 4.0;
const float NECK_PIVOT_Z = -12.0;
const float NECK_REST = radians(30.0);
const float HORSE_PIXEL = 1.0 / 16.0;
const float HORSE_TOP = 1.501;

// AimHorse.kt spawns the horse this far below the camera
const float HORSE_DROP = 1.0;

// Degrees of head turn per screen height and the reach in screen heights, keep in sync with OverlaySession.kt
const float CURSOR_TURN = 150.0;
const vec2 CURSOR_REACH = vec2(0.85, 0.48);

// In front of the page's content at 2.0 and behind the shader markers at 1.85, in blocks before the page is pulled in
const float CURSOR_DEPTH = 1.9;
const float CURSOR_SCREEN_BLOCKS = 2.0 * CURSOR_DEPTH / MIA_FOV70_FOCAL;
const float CURSOR_PIXEL = 0.00567;
// Where the arrow's tip sits in its 16 pixel art, and the art in the 64 pixel texture
const vec2 CURSOR_TIP = vec2(2.0);
const vec2 CURSOR_ART = vec2(32.0, 0.0);

bool overlay_cursor_carrier(vec4 color) {
    return int(round(color.r * 255.0)) == CURSOR_MARKER && ProjMat[2][3] != 0.0 && mia_overlay_camera();
}

float overlay_cursor_wrap(float radians) {
    return mod(radians + 3.14159265, 6.2831853) - 3.14159265;
}

// False for every vertex but the four that draw the cursor
bool overlay_cursor(vec3 position, vec4 color, vec3 normal, inout vec2 uv, out vec4 clip) {
    clip = vec4(2.0, 2.0, 2.0, 1.0);
    // gl_VertexIndex cannot tell the corner, a draw may start anywhere in the shared vertex buffer
    vec2 texel = uv * 64.0;
    vec2 corner = step((NECK_UV_MIN + NECK_UV_MAX) * 0.5, texel);
    if (any(greaterThan(abs(texel - mix(NECK_UV_MIN, NECK_UV_MAX, corner)), vec2(0.05)))) return false;

    vec2 rest = vec2(mix(-NECK_Y, NECK_Y, corner.y), NECK_Z);
    float side = mix(NECK_X.x, NECK_X.y, corner.x) * HORSE_PIXEL;
    float ahead = sqrt(max(dot(position.xz, position.xz) - side * side, 0.0));
    float yaw = atan(position.z, position.x) - atan(ahead, side);

    float height = position.y + HORSE_DROP;
    vec2 turned = vec2((HORSE_TOP - height) / HORSE_PIXEL - NECK_PIVOT_Y, -ahead / HORSE_PIXEL - NECK_PIVOT_Z);
    float tilt = atan(turned.y, turned.x) - atan(rest.y, rest.x);
    // The faces around the front one share its corners in both position and texture
    if (dot(normal, vec3(-sin(yaw) * cos(tilt), -sin(tilt), cos(yaw) * cos(tilt))) < 0.7) return false;
    // The horse takes half of its rider's pitch
    float pitch = 2.0 * overlay_cursor_wrap(tilt - NECK_REST);

    float turn = overlay_cursor_wrap(yaw - round(color.b * 255.0) * 6.2831853 / 256.0);
    vec2 cursor = clamp(degrees(vec2(turn, pitch)) / CURSOR_TURN, -CURSOR_REACH, CURSOR_REACH);
    vec2 blocks = cursor * CURSOR_SCREEN_BLOCKS + (corner * 16.0 - CURSOR_TIP) * CURSOR_PIXEL;

    // The page shader tells content by its depth, so the cursor has to sit where a display would
    clip = ProjMat * vec4(vec3(blocks.x, -blocks.y, -CURSOR_DEPTH) * color.g, 1.0);
    clip.xy *= MIA_FOV70_FOCAL / ProjMat[1][1];
    uv = (CURSOR_ART + corner * 16.0) / 64.0;
    return true;
}

#endif
