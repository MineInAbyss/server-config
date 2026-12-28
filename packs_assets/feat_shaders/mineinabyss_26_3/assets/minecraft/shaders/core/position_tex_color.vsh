#version 330
#extension GL_ARB_separate_shader_objects : require

#include <minecraft:dynamictransforms.glsl>
#include <minecraft:projection.glsl>
#include <mineinabyss:advancement_screen.glsl>

layout(location = 0) in vec3 Position;
layout(location = 1) in vec2 UV0;
layout(location = 2) in vec4 Color;

layout(location = 0) out vec2 texCoord0;
layout(location = 1) out vec4 vertexColor;
layout(location = 2) out float overlayHidden;

// All GUI sprites share this shader, only the corners from the client's Hud.extractCrosshair tell the crosshair and attack indicator apart
bool crosshair_corner(vec2 position) {
    vec2 gui = mia_gui_size();
    vec2 crosshair = position - floor((gui - 15.0) / 2.0);
    vec2 indicator = position - floor(gui / 2.0) - vec2(-8.0, 9.0);
    bvec2 onCrosshair = bvec2(crosshair.x == 0.0 || crosshair.x == 15.0, crosshair.y == 0.0 || crosshair.y == 15.0);
    // 16 pixels tall when full, else a 4 pixel tall bar that grows to 16 wide
    bvec2 onIndicator = bvec2(indicator.x >= 0.0 && indicator.x <= 16.0, indicator.y == 0.0 || indicator.y == 4.0 || indicator.y == 16.0);
    return all(onCrosshair) || all(onIndicator);
}

// Vanilla repeats its 32 pixel menu background over the whole screen
bool menu_background_corner(vec2 position, vec2 uv) {
    vec2 gui = mia_gui_size();
    return (position.x == 0.0 || position.x == gui.x) && (position.y == 0.0 || position.y == gui.y) && all(lessThan(abs(uv - position / 32.0), vec2(0.001)));
}

void main() {
    gl_Position = ProjMat * ModelViewMat * vec4(Position, 1.0);

    texCoord0 = UV0;
    vertexColor = Color;
    bool hidden = mia_overlay_camera() && crosshair_corner(Position.xy)
        || mia_advancement_key_held() && (mia_done_button(Position.xy) || menu_background_corner(Position.xy, UV0));
    overlayHidden = float(hidden);
}
