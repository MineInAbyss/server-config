#version 330
#extension GL_ARB_separate_shader_objects : require

#include <minecraft:globals.glsl>

uniform sampler2D InSampler;
uniform sampler2D DepthSampler;
uniform sampler2D BlurSampler;
uniform sampler2D ScrollSampler;
uniform sampler2D PageSampler;
uniform sampler2D ImageSampler;

layout(std140) uniform SamplerInfo {
    vec2 OutSize;
    vec2 InSize;
    vec2 DepthSize;
    vec2 BlurSize;
    vec2 ScrollSize;
    vec2 PageSize;
    vec2 ImageSize;
};

layout(std140) uniform OverlayConfig {
    float Scale;
    float Near;
    float Cutoff;
    float NearCutoff;
    vec2 Clip;
    vec2 RightClip;
    float MarkerWidth;
    float MarkerRate;
    vec4 Rect;
    vec2 Grid;
    float Frames;
    float Fps;
    float MarkerDistance;
    float ScanSpan;
    float ContentNear;
    float FogDepthSpan;
    float BehindPage;
    float CoverWidth;
    float Painted;
    float ClipFade;
    float BlurredFrom;
    float ContentBlur;
    float InkTo;
    float Ink;
};

layout(location = 0) in vec2 texCoord;

layout(location = 0) out vec4 fragColor;

// In page heights
const float WEAR_CELL = 0.0061;

bool isMarker(vec3 c) {
    return c.r > 0.8 && c.g < 0.2 && c.b > 0.8;
}

float random(vec2 cell) {
    return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 at) {
    vec2 cell = floor(at);
    vec2 t = smoothstep(0.0, 1.0, fract(at));
    float top = mix(random(cell), random(cell + vec2(1.0, 0.0)), t.x);
    float bottom = mix(random(cell + vec2(0.0, 1.0)), random(cell + vec2(1.0, 1.0)), t.x);
    return mix(top, bottom, t.y);
}

// How much of a painting is left on the paper, its edge is worn off in square cells
float wear(vec2 at, vec2 size) {
    vec2 cell = floor(at / WEAR_CELL);
    vec2 last = floor(size / WEAR_CELL);
    vec2 inside = min(cell, last - cell);
    float left = min(inside.x, inside.y) - noise(cell / 5.0) * 7.0;
    return clamp((left + 1.0 + random(cell + 0.5) * 1.6) * 0.35, 0.0, 1.0);
}

vec3 paint(vec3 paper, vec2 local) {
    vec2 size = Rect.zw * vec2(PageSize.x / PageSize.y, 1.0);
    float wide = (ImageSize.x / ImageSize.y) / (size.x / size.y);
    vec2 shown = vec2(min(1.0, 1.0 / wide), min(1.0, wide));
    vec3 image = texture(ImageSampler, (local - 0.5) * shown + 0.5).rgb;
    float light = min(1.0, dot(paper, vec3(0.299, 0.587, 0.114)) * 1.32);
    vec3 painted = image * light;
    painted = mix(painted, painted * paper, 0.35);
    return mix(paper, painted, wear(local * size, size));
}

// Depth is reversed and cleared to 0
float distanceAt(vec2 at) {
    float depth = texture(DepthSampler, at).r;
    return depth > 0.0 ? Near / depth : 1.0e9;
}

// Blurs only what is drawn from BlurredFrom to BehindPage, and leaves out what the cursor or a tooltip covers.
// ContentBlur is the standard deviation in page heights, which is two strides
vec4 blurred(vec2 at, float k) {
    vec2 stride = vec2(ContentBlur * Scale * 0.5 * OutSize.y) / OutSize;
    vec3 color = vec3(0.0);
    float covered = 0.0;
    float total = 0.0;
    for (int x = -5; x <= 5; x++) {
        for (int y = -5; y <= 5; y++) {
            vec2 sampled = at + vec2(x, y) * stride;
            float dist = distanceAt(sampled);
            if (dist < BlurredFrom * k) continue;
            float weight = exp(-float(x * x + y * y) / 8.0);
            total += weight;
            if (dist > BehindPage * k) continue;
            color += texture(InSampler, sampled).rgb * weight;
            covered += weight;
        }
    }
    return covered > 0.0 ? vec4(color / covered, covered / total) : vec4(0.0);
}

// Color and cover of the translucent text here, which text.fsh draws on every other pixel
vec4 inkAt(vec2 at, float k) {
    const vec2 AROUND[4] = vec2[](vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0));
    vec4 sum = vec4(0.0);
    for (int i = 0; i < 4; i++) {
        vec2 beside = at + AROUND[i] / OutSize;
        float dist = distanceAt(beside);
        if (dist > NearCutoff * k && dist < InkTo * k) sum += vec4(texture(InSampler, beside).rgb, 1.0);
    }
    return sum.a > 0.0 ? vec4(sum.rgb / sum.a, sum.a / 4.0 * Ink) : vec4(0.0);
}

void main() {
    vec4 fitInfo = texture(ScrollSampler, vec2(0.75, 0.5));
    bool known = fitInfo.b > 0.5;
    float k = known ? (fitInfo.r * 255.0 + fitInfo.g) / 255.0 : 1.0;
    vec3 raw = texture(InSampler, texCoord).rgb;
    float dist = distanceAt(texCoord);
    vec4 ink = vec4(0.0);
    if (Ink > 0.0 && dist > NearCutoff * k) {
        if (dist < InkTo * k) {
            ink = vec4(raw, Ink);
            vec2 behind = texCoord + vec2(1.0, 0.0) / OutSize;
            raw = texture(InSampler, behind).rgb;
            dist = distanceAt(behind);
        } else {
            ink = inkAt(texCoord, k);
        }
    }
    // Without a measured k the floor could land behind content the server pulled in
    float floorDist = known ? ContentNear * k : 0.0;
    float screenAspect = OutSize.x / OutSize.y;
    float pageAspect = PageSize.x / PageSize.y;
    vec2 fit = vec2(Scale * pageAspect / screenAspect, Scale);
    vec2 uv = (texCoord - 0.5) / fit + 0.5;
    vec2 page = vec2(uv.x, 1.0 - uv.y);
    bool marker = dist > (MarkerDistance - FogDepthSpan - 0.03) * k && dist < (MarkerDistance + 0.03) * k && isMarker(raw);
    bool content = !marker && dist >= floorDist;
    bool element = content && dist < Cutoff * k;
    if (content && dist < NearCutoff * k) {
        fragColor = vec4(raw, 1.0);
        return;
    }
    vec4 scroll = texture(ScrollSampler, vec2(0.25, 0.5));
    float gap = max(0.0, (scroll.r * 255.0 + scroll.g) / 255.0 * ScanSpan - MarkerWidth);
    float offset = scroll.b > 0.5 ? -gap / MarkerRate : 0.0;
    vec4 base = texture(BlurSampler, texCoord);
    vec4 parchment = (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) ? vec4(0.0) : texture(PageSampler, page);
    vec3 color = mix(base.rgb, parchment.rgb, parchment.a);
    vec2 clip = page.x < 0.5 ? Clip : RightClip;
    if (Painted > 0.5) {
        vec2 local = (page - Rect.xy) / Rect.zw;
        if (local == clamp(local, 0.0, 1.0)) color = paint(color, local);
    } else if (Rect.z > 0.0) {
        vec2 local = (page - vec2(Rect.x, Rect.y + offset)) / Rect.zw;
        if (local.x >= 0.0 && local.x <= 1.0 && local.y >= 0.0 && local.y <= 1.0 && page.y >= clip.x && page.y <= clip.y) {
            float ticks = GameTime * 24000.0;
            float frame = Frames > 1.0 ? mod(floor(ticks * Fps / 20.0), Frames) : 0.0;
            vec2 cell = vec2(mod(frame, Grid.x), floor(frame / Grid.x));
            vec4 image = texture(ImageSampler, (cell + local) / Grid);
            color = mix(color, image.rgb, image.a);
            element = false;
        }
    }
    bool inClip = page.y >= clip.x && page.y <= clip.y;
    bool rightPage = page.x >= 0.5 && page.x <= 1.0;
    bool sharp = element && dist < BlurredFrom * k;
    bool behindPage = dist > BehindPage * k && page.x > CoverWidth && page.x < 1.0 - CoverWidth;
    if (ContentBlur > 0.0 && rightPage && inClip && !sharp) {
        vec4 soft = blurred(texCoord, k);
        color = mix(color, soft.rgb, soft.a);
    } else if (element && !behindPage && inClip) {
        float edge = min(page.y - clip.x, clip.y - page.y);
        color = mix(color, raw, ClipFade > 0.0 ? min(edge / ClipFade, 1.0) : 1.0);
    } else {
        ink.a = 0.0;
    }
    fragColor = vec4(mix(color, ink.rgb, ink.a), 1.0);
}
