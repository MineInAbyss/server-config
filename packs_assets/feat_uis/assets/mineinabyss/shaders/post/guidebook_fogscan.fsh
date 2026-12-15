#version 330
#extension GL_ARB_separate_shader_objects : require

uniform sampler2D InSampler;
uniform sampler2D DepthSampler;
uniform sampler2D ScrollSampler;

layout(std140) uniform SamplerInfo {
    vec2 OutSize;
    vec2 InSize;
    vec2 DepthSize;
    vec2 ScrollSize;
};

layout(std140) uniform FogScanConfig {
    float Scale;
    float PageAspect;
    float Near;
    float MarkerDistance;
    float RowY;
    float RefX;
    float SlotX;
    float SlotWidth;
    float HighlightY;
    float HighlightX;
    float HighlightStep;
    float FogDepthSpan;
};

layout(location = 0) in vec2 texCoord;

layout(location = 0) out vec4 fragColor;

const int BANDS = 7;

vec2 fit;
float k;

vec2 pageToUv(float pageX, float pageY) {
    return vec2(0.5 + (pageX - 0.5) * fit.x, 0.5 - (pageY - 0.5) * fit.y);
}

bool hit(float pageX, float pageY) {
    vec2 uv = pageToUv(pageX, pageY);
    vec3 c = texture(InSampler, uv).rgb;
    float depth = texture(DepthSampler, uv).r;
    float dist = depth > 0.0 ? Near / depth : 1.0e9;
    return dist > (MarkerDistance - FogDepthSpan - 0.03) * k && dist < (MarkerDistance + 0.03) * k && c.r > 0.8 && c.g < 0.2 && c.b > 0.8;
}

float distAt(float pageX, float pageY) {
    float depth = texture(DepthSampler, pageToUv(pageX, pageY)).r;
    return depth > 0.0 ? Near / depth : 1.0e9;
}

float firstHit(float from, float span, float y, int samples) {
    for (int i = 0; i < samples; i++) {
        float x = from + span * float(i) / float(samples - 1);
        if (hit(x, y)) return x;
    }
    return -1.0;
}

void main() {
    int slot = int(floor(texCoord.x * OutSize.x));
    fit = vec2(Scale * PageAspect / (InSize.x / InSize.y), Scale);
    vec4 fitInfo = texture(ScrollSampler, vec2(0.75, 0.5));
    k = fitInfo.b > 0.5 ? (fitInfo.r * 255.0 + fitInfo.g) / 255.0 : 1.0;
    fragColor = vec4(0.0);
    if (slot == BANDS) {
        for (int b = 0; b < BANDS; b++) {
            if (firstHit(HighlightX - 0.02, 0.05, HighlightY + float(b) * HighlightStep, 24) >= 0.0) {
                fragColor = vec4(float(b) / float(BANDS - 1), 1.0, 0.0, 1.0);
                return;
            }
        }
        return;
    }
    float start = SlotX + float(slot) * SlotWidth;
    float x = firstHit(start, SlotWidth, RowY, 128);
    if (x < 0.0) return;
    float ref = firstHit(RefX - 0.02, SlotX - RefX + 0.018, RowY, 64);
    float refDist = ref < 0.0 ? MarkerDistance * k : distAt(ref, RowY);
    float value = clamp(1.0 - (refDist - distAt(x, RowY)) / (FogDepthSpan * k), 0.0, 1.0);
    fragColor = vec4(floor(value * 255.0) / 255.0, 1.0, fract(value * 255.0), 1.0);
}
