#ifndef MINEINABYSS_ADVANCEMENT_SCREEN_GLSL
#define MINEINABYSS_ADVANCEMENT_SCREEN_GLSL

#include <minecraft:projection.glsl>
#include <mineinabyss:overlay_camera.glsl>

// The client rounds the GUI size up but projects with the fraction, 0.01 absorbs the float error
vec2 mia_gui_size() {
    return ceil(2.0 / abs(vec2(ProjMat[0][0], ProjMat[1][1])) - 0.01);
}

// The client's HeaderAndFooterLayout puts the 200x20 Done button in the middle of the bottom 33 pixels
bool mia_done_button(vec2 position) {
    vec2 gui = mia_gui_size();
    vec2 button = position - vec2(floor(gui.x / 2.0), gui.y - 16.0);
    return abs(button.x) <= 100.0 && abs(button.y) <= 10.0;
}

// The title at the top, told from the pause menu's logo and the names of boss bars by where the corners of its letters are
bool mia_screen_title(vec2 position) {
    bool top = position.y >= 9.0 && position.y <= 13.0 && position.y != 11.0;
    bool bottom = position.y >= 20.0 && position.y <= 21.0;
    return abs(position.x - mia_gui_size().x / 2.0) <= 100.0 && (top || bottom);
}

#endif
