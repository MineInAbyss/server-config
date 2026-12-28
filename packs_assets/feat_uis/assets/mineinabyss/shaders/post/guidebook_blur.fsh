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

layout(std140) uniform BlurConfig {
    vec2 BlurDir;
    float Radius;
    float Near;
    float Cutoff;
    float ContentNear;
};

layout(location = 0) in vec2 texCoord;

layout(location = 0) out vec4 fragColor;

bool isMarker(vec3 c) {
    return c.r > 0.8 && c.g < 0.2 && c.b > 0.8;
}

// World nearer than the content floor is blurred like the rest, markers in front of it are not
void accumulate(float from, float to, float stride, vec2 dir, float floorDist, float cutoff, inout vec4 sum, inout float count) {
    for (float a = from; a <= to; a += stride) {
        vec2 uv = texCoord + dir * a;
        float depth = texture(DepthSampler, uv).r;
        float dist = depth > 0.0 ? Near / depth : 1.0e9;
        vec4 color = texture(InSampler, uv);
        if (dist < cutoff && (dist >= floorDist || isMarker(color.rgb))) continue;
        sum += color;
        count += 1.0;
    }
}

void main() {
    vec4 fitInfo = texture(ScrollSampler, vec2(0.75, 0.5));
    bool known = fitInfo.b > 0.5;
    float k = known ? (fitInfo.r * 255.0 + fitInfo.g) / 255.0 : 1.0;
    float cutoff = Cutoff * k;
    float floorDist = known ? ContentNear * k : 0.0;
    vec2 dir = BlurDir / InSize;
    vec4 sum = vec4(0.0);
    float count = 0.0;
    // Radius is in pixels of a 1080p screen
    float radius = max(1.0, round(Radius * InSize.y / 1080.0));
    accumulate(-radius, radius, 1.0, dir, floorDist, cutoff, sum, count);
    // Reaches past the largest element at any resolution
    float reach = 0.15 * InSize.y;
    if (count == 0.0) accumulate(-reach, reach, reach / 16.0, dir, floorDist, cutoff, sum, count);
    fragColor = count > 0.0 ? sum / count : texture(InSampler, texCoord);
}
