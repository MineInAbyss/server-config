#version 330
#extension GL_ARB_separate_shader_objects : require

#include <mineinabyss:headlamp.glsl>

layout(std140) uniform LightmapInfo {
    float SkyFactor;
    float BlockFactor;
    float NightVisionFactor;
    float DarknessScale;
    float BossOverlayWorldDarkeningFactor;
    float BrightnessFactor;
    vec3 BlockLightTint;
    vec3 SkyLightColor;
    vec3 AmbientColor;
    vec3 NightVisionColor;
} lightmapInfo;

layout(location = 0) in vec2 texCoord;

const vec3 HEADLAMP_NIGHT_VISION_COLOR = vec3(0.6);

layout(location = 0) out vec4 fragColor;

float get_brightness(float level) {
    return level / (4.0 - 3.0 * level);
}

vec3 notGamma(vec3 color) {
    float maxComponent = max(max(color.x, color.y), color.z);
    float maxInverted = 1.0f - maxComponent;
    float maxScaled = 1.0f - maxInverted * maxInverted * maxInverted * maxInverted;
    return color * (maxScaled / maxComponent);
}

float parabolicMixFactor(float level) {
    return (2.0 * level - 1.0) * (2.0 * level - 1.0);
}

void main() {
    // The mineinabyss:headlamp timeline holds night vision at its #999999 default until the server moves the clock,
    // after which red is code / 255, green is 0 and blue is the lamp's fade
    bool headlampCoded = lightmapInfo.NightVisionColor.g < 0.3;
    // Calculate block and sky brightness levels based on texture coordinates
    float block_level = floor(texCoord.x * 16) / 15;
    float sky_level = floor(texCoord.y * 16) / 15;

    float block_brightness = get_brightness(block_level) * lightmapInfo.BlockFactor;
    float sky_brightness = get_brightness(sky_level) * lightmapInfo.SkyFactor;

    // Calculate ambient color with or without night vision
    vec3 nightVisionColor = (headlampCoded ? HEADLAMP_NIGHT_VISION_COLOR : lightmapInfo.NightVisionColor) * lightmapInfo.NightVisionFactor;
    vec3 color = max(lightmapInfo.AmbientColor, nightVisionColor);

    // Add sky light
    color += lightmapInfo.SkyLightColor * sky_brightness;

    // Add block light
    vec3 BlockLightColor = mix(lightmapInfo.BlockLightTint, vec3(1.0), 0.9 * parabolicMixFactor(block_level));
    color += BlockLightColor * block_brightness;

    // Apply boss overlay darkening effect
    color = mix(color, color * vec3(0.7, 0.6, 0.6), lightmapInfo.BossOverlayWorldDarkeningFactor);

    // Apply darkness effect scale
    color = color - vec3(lightmapInfo.DarknessScale);

    // Apply brightness
    color = clamp(color, 0.0, 1.0);
    vec3 notGamma = notGamma(color);
    color = mix(color, notGamma, lightmapInfo.BrightnessFactor);

    float headlampSteps = 0.0;
    if (headlampCoded) {
        headlampSteps = ivec2(floor(texCoord * 16.0)) == HEADLAMP_PRESET_TEXEL
            ? min(floor(lightmapInfo.NightVisionColor.r * 255.0 + 0.5), 31.0) + 1.0
            : floor(clamp(lightmapInfo.NightVisionColor.b, 0.0, 1.0) * HEADLAMP_STEPS + 0.5);
    }
    fragColor = vec4(color, 1.0 - headlampSteps / 255.0);
}
