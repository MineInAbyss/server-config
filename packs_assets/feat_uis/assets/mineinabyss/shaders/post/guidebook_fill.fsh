#version 330
#extension GL_ARB_separate_shader_objects : require

uniform sampler2D InSampler;
uniform sampler2D MainSampler;
uniform sampler2D DepthSampler;
uniform sampler2D ScrollSampler;

layout(std140) uniform FillConfig {
    float Radius;
    float Near;
    float Cutoff;
};

layout(location = 0) in vec2 texCoord;

layout(location = 0) out vec4 fragColor;

// Vertical half of guidebook_blur, whose horizontal half already put the world beside it over the content.
// Leaving those pixels out again would show hidden content as streaks, only content too wide to be filled kept its own color
void main() {
    vec4 fitInfo = texture(ScrollSampler, vec2(0.75, 0.5));
    float k = fitInfo.b > 0.5 ? (fitInfo.r * 255.0 + fitInfo.g) / 255.0 : 1.0;
    ivec2 pixel = ivec2(gl_FragCoord.xy);
    int top = textureSize(InSampler, 0).y - 1;
    // Radius is in pixels of a 1080p screen
    int radius = max(1, int(round(Radius * float(top + 1) / 1080.0)));
    vec4 sum = vec4(0.0);
    float count = 0.0;
    for (int a = -radius; a <= radius; a++) {
        ivec2 at = ivec2(pixel.x, clamp(pixel.y + a, 0, top));
        vec4 color = texelFetch(InSampler, at, 0);
        float depth = texelFetch(DepthSampler, at, 0).r;
        bool near = depth > 0.0 && Near / depth < Cutoff * k;
        if (near && color.rgb == texelFetch(MainSampler, at, 0).rgb) continue;
        sum += color;
        count += 1.0;
    }
    fragColor = count > 0.0 ? sum / count : texelFetch(InSampler, pixel, 0);
}
