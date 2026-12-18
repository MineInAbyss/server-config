#ifndef MINEINABYSS_HEADLAMP_PRESET_GLSL
#define MINEINABYSS_HEADLAMP_PRESET_GLSL

// The preset code is the lamp level minus one, from the server's geary:headlamp component

const vec3 HEADLAMP_COLOR = vec3(1.0, 0.93, 0.82);
const float HEADLAMP_GAIN = 1.15;
// In blocks at level 3
const float HEADLAMP_RANGE = 28.0;
// Where the beam has dropped to half strength
const float HEADLAMP_HALF_DISTANCE = 9.0;

// Half angle in radians, used as the standard deviation of the gaussian falloff
const float HEADLAMP_SIGMA = 0.21;

int headlamp_level_of(int code) {
    return max(code, 0);
}

// Quadratics through the tuned values of levels 1 to 5 (gain 0.45 to 1.75, range 0.65 to 1.42), so levels past 5 keep growing
float headlamp_level_gain(int level) {
    float l = float(level);
    return 0.45 + 0.225 * l + 0.025 * l * l;
}

float headlamp_level_range(int level) {
    float l = float(level);
    return 0.65 + 0.165 * l + 0.0075 * l * l;
}

float headlamp_gaussian(float x) {
    return exp(-0.5 * x * x);
}

// local is the unit direction from the lamp in lamp space: x right, y up, z along the beam
float headlamp_shape(vec3 local) {
    if (local.z <= 0.0) {
        return 0.0;
    }
    return headlamp_gaussian(acos(clamp(local.z, -1.0, 1.0)) / HEADLAMP_SIGMA);
}

float headlamp_range(int code) {
    return HEADLAMP_RANGE * headlamp_level_range(headlamp_level_of(code));
}

// Beam strength at dist blocks along local, before surface shading.
// Shared by the wearer's own lamp and the pass that draws other players' lamps, so both see the same beam
float headlamp_beam(int code, vec3 local, float dist) {
    int level = headlamp_level_of(code);
    float range = headlamp_range(code);
    if (dist >= range) {
        return 0.0;
    }
    float halfDistance = HEADLAMP_HALF_DISTANCE * headlamp_level_range(level);
    float window = clamp(1.0 - pow(dist / range, 4.0), 0.0, 1.0);
    float falloff = window * window / (1.0 + (dist * dist) / (halfDistance * halfDistance));
    return HEADLAMP_GAIN * headlamp_level_gain(level) * headlamp_shape(local) * falloff;
}

#endif
