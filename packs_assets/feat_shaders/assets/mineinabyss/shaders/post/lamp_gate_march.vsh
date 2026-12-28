#version 330
#extension GL_ARB_separate_shader_objects : require

#include <mineinabyss:lamp_gate.glsl>

// The passes behind this gate only prepare the screen space march, which lamps with a shadow map from the addon never take
void main() {
    lampGate(0.5);
    for (int slot = 0; slot < LAMP_MAX; slot++) {
        if (lampSlotValid(OutlineSampler, slot) && !lampShadowValid(OutlineSampler, slot)) {
            return;
        }
    }
    gl_Position = LAMP_DROPPED;
}
