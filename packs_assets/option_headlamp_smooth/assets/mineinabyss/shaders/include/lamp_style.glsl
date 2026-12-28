#ifndef MIA_LAMP_STYLE_GLSL
#define MIA_LAMP_STYLE_GLSL

// Whether headlamp light and shadows follow the 1/16 grid of the block textures
const bool LAMP_PIXELATED = false;
// Brightness of surfaces without a stored albedo, whose lit colour is a flat guess
const float LAMP_UNSTORED_GAIN = 1.0;

#endif
