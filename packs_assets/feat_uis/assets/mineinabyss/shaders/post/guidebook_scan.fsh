#version 330
#extension GL_ARB_separate_shader_objects : require

uniform sampler2D InSampler;
uniform sampler2D DepthSampler;

layout(std140) uniform SamplerInfo {
    vec2 OutSize;
    vec2 InSize;
    vec2 DepthSize;
};

layout(std140) uniform ScanConfig {
    float Scale;
    float ScanY;
    float Near;
    float Cutoff;
    vec2 ScanRange;
    float PageAspect;
    float MarkerDistance;
};

layout(location = 0) in vec2 texCoord;

layout(location = 0) out vec4 fragColor;

const int SAMPLES = 512;
const int REFINE_STEPS = 8;

vec2 fit;
float v;

float toU(float pageX) {
    return 0.5 + (pageX - 0.5) * fit.x;
}

bool hit(float pageX) {
    float u = toU(pageX);
    if (u < 0.0 || u > 1.0) return false;
    vec2 uv = vec2(u, v);
    vec3 c = texture(InSampler, uv).rgb;
    float depth = texture(DepthSampler, uv).r;
    return depth > 0.0 && Near / depth < Cutoff && c.r > 0.8 && c.g < 0.2 && c.b > 0.8;
}

float dist(float pageX) {
    return Near / texture(DepthSampler, vec2(toU(pageX), v)).r;
}

// Page x of the marker edge closest to the scan start, or -1 when no marker is visible
float scanEdge(bool fromRight) {
    float stride = (ScanRange.y - ScanRange.x) / float(SAMPLES - 1) * (fromRight ? -1.0 : 1.0);
    float from = fromRight ? ScanRange.y : ScanRange.x;
    for (int i = 0; i < SAMPLES; i++) {
        float x = from + stride * float(i);
        if (!hit(x)) continue;
        if (i == 0) return x;
        // The page divides the gap by MarkerRate, which would amplify the coarse step into visible image drift
        float miss = x - stride;
        for (int j = 0; j < REFINE_STEPS; j++) {
            float mid = (miss + x) * 0.5;
            if (hit(mid)) x = mid; else miss = mid;
        }
        return x;
    }
    return -1.0;
}

vec2 encode(float n) {
    return vec2(floor(n * 255.0) / 255.0, fract(n * 255.0));
}

void main() {
    // OutSize is this pass's 2x1 target
    float screenAspect = InSize.x / InSize.y;
    fit = vec2(Scale * PageAspect / screenAspect, Scale);
    v = 0.5 - (ScanY - 0.5) * fit.y;
    float left = scanEdge(false);
    float found = left < 0.0 ? 0.0 : 1.0;
    // The server pulls the page in when a wall is close, so marker distance against MarkerDistance gives the fit
    if (texCoord.x > 0.5) {
        float markerDist = left < 0.0 ? MarkerDistance : dist(left);
        fragColor = vec4(encode(clamp(markerDist / MarkerDistance, 0.0, 1.0)), found, 1.0);
        return;
    }
    float right = scanEdge(true);
    // One marker is fixed and one slides left as the page scrolls, so their gap is the scroll offset
    float gap = (left < 0.0 || right < 0.0) ? 0.0 : right - left;
    fragColor = vec4(encode(clamp(gap / (ScanRange.y - ScanRange.x), 0.0, 1.0)), found, 1.0);
}
