#ifndef MIA_LAMP_STYLE_GLSL
#define MIA_LAMP_STYLE_GLSL

// Whether headlamp light and shadows follow the 1/16 grid of the block textures.
// Packy's option_headlamp_smooth replaces this file
const bool LAMP_PIXELATED = true;
// Brightness of surfaces without a stored albedo, whose lit colour is a flat guess
const float LAMP_UNSTORED_GAIN = 0.5;

#endif
