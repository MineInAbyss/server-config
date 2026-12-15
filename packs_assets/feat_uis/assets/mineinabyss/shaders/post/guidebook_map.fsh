#version 330
#extension GL_ARB_separate_shader_objects : require

#include <minecraft:globals.glsl>

uniform sampler2D InSampler;
uniform sampler2D DepthSampler;
uniform sampler2D ScrollSampler;
uniform sampler2D FogSampler;
uniform sampler2D MapSampler;

layout(std140) uniform SamplerInfo {
    vec2 OutSize;
    vec2 InSize;
    vec2 DepthSize;
    vec2 ScrollSize;
    vec2 FogSize;
    vec2 MapSize;
};

layout(std140) uniform MapConfig {
    float Scale;
    float PageAspect;
    float Near;
    float NearCutoff;
    vec4 Rect;
    vec4 EdgesA;
    vec4 EdgesB;
    float MarkerDistance;
    float ContentNear;
    float FogDepthSpan;
};

layout(location = 0) in vec2 texCoord;

layout(location = 0) out vec4 fragColor;

const int BANDS = 7;
const int HIGHLIGHT_SLOT = 7;
// Page units to the sides, map heights above and below a band
const float SPILL = 0.04;
const float REACH_UP = 0.08;
const float REACH_DOWN = 0.05;

float edge(int i) {
    return i < 4 ? EdgesA[i] : EdgesB[i - 4];
}

// x is the slot value, stored as a high byte in r and a low byte in b, y is whether the slot holds a marker
vec2 signal(int slot) {
    vec4 s = texture(FogSampler, vec2((float(slot) + 0.5) / FogSize.x, 0.5));
    return vec2(s.r + s.b / 255.0, s.g);
}

// The dead zone absorbs read error
float progress(int band) {
    vec2 s = signal(band);
    return s.g > 0.5 ? clamp((s.r - 0.05) / 0.9, 0.0, 1.0) : 1.0;
}

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 5; i++) {
        v += a * noise(p);
        p = p * 2.03 + vec2(1.7, 9.2);
        a *= 0.5;
    }
    return v;
}

struct Band {
    // Map texture coordinates, y down
    vec2 local;
    vec2 q;
    float aspect;
    float top;
    float bottom;
    // A design must draw nothing at 1
    float progress;
    // Seconds, wraps every 20 minutes
    float t;
    // One screen pixel in map heights
    float pixel;
    int index;
};

mat2 o_rot(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, s, -s, c);
}

float o_box(vec2 p, vec2 h) {
    vec2 d = abs(p) - h;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

float o_h(vec2 id, float k) {
    return hash(id + vec2(k * 13.71, k * 7.33));
}

vec3 o_paper(vec2 q) {
    float g = fbm(q * 14.0);
    float stain = smoothstep(0.55, 0.8, noise(q * 5.0 + 3.1));
    vec3 c = vec3(0.86, 0.77, 0.60) * (0.88 + 0.2 * g);
    return mix(c, vec3(0.70, 0.56, 0.38), stain * 0.35);
}

vec4 designO(Band b) {
    const float PI = 3.14159265;
    float p = b.progress;
    vec2 q = b.q;
    float pix = b.pixel;
    float seedB = float(b.index) * 17.0 + 3.0;
    float fade = 1.0 - smoothstep(0.86, 1.0, p);

    float height = b.bottom - b.top;
    float rows = max(1.0, floor(height / 0.1 + 0.5));
    float ch = height / rows;
    float cols = max(3.0, floor(b.aspect / (ch * 1.35) + 0.5));
    float cw = b.aspect / cols;
    float thin = rows < 1.5 ? 1.0 : 0.0;

    float tearTop = b.top + 0.004 * noise(vec2(q.x * 70.0, seedB)) + 0.002 * noise(vec2(q.x * 230.0, seedB + 1.0)) - 0.002;
    float tearBot = b.bottom - 0.004 * noise(vec2(q.x * 70.0, seedB + 5.0)) - 0.002 * noise(vec2(q.x * 230.0, seedB + 6.0)) + 0.002;
    float sides = smoothstep(0.0, 0.03, min(b.local.x, 1.0 - b.local.x));
    float mapRim = sides * smoothstep(0.0, 0.03, min(b.local.y, 1.0 - b.local.y));
    float inGap = smoothstep(tearTop - pix, tearTop + pix, q.y) * (1.0 - smoothstep(tearBot - pix, tearBot + pix, q.y));
    float fiberEdge = smoothstep(tearTop - 0.0035, tearTop, q.y) * (1.0 - inGap) * step(q.y, tearTop + 0.01)
        + (1.0 - smoothstep(tearBot, tearBot + 0.0035, q.y)) * (1.0 - inGap) * step(tearBot - 0.01, q.y);
    float fibers = 0.5 + 0.5 * noise(vec2(q.x * 900.0, q.y * 60.0));
    vec3 gapCol = o_paper(q) * (1.0 - 0.3 * exp(-(q.y - tearTop) / 0.005)) * (1.0 - 0.15 * exp(-(tearBot - q.y) / 0.004));
    float gapA = (inGap + fiberEdge * fibers * 0.85) * sides;
    vec3 gapRgb = mix(gapCol, vec3(0.95, 0.91, 0.82), clamp(fiberEdge * fibers, 0.0, 1.0) * (1.0 - inGap));
    vec4 acc = vec4(gapRgb * gapA, gapA);

    float gust = smoothstep(0.35, 0.85, noise(vec2(b.t * 0.35, seedB)));

    const int NEIGHBOURS = 5 * 3;
    vec4 pieces[NEIGHBOURS];
    float shadows[NEIGHBOURS];
    float zs[NEIGHBOURS];
    int count = 0;

    float ci = floor(q.x / cw);
    float cj = clamp(floor((q.y - b.top) / ch), 0.0, rows - 1.0);
    for (int dj = -1; dj <= 1; dj++) {
        for (int di = -2; di <= 2; di++) {
            vec2 cell = vec2(ci + float(di), cj + float(dj));
            if (cell.x < 0.0 || cell.x >= cols || cell.y < 0.0 || cell.y >= rows) continue;
            vec2 id = cell + vec2(seedB * 3.1, seedB);
            vec2 home = vec2((cell.x + 0.5) * cw, b.top + (cell.y + 0.5) * ch);
            vec2 halfSize = vec2(cw, ch) * 0.5 * vec2(1.14 + 0.08 * o_h(id, 1.0), 1.14 + 0.08 * o_h(id, 2.0));

            float start = 0.04 + 0.42 * o_h(id, 3.0);
            float r = smoothstep(start, start + 0.38, p);
            float k = pow(1.0 - r, 3.0);
            float lift = sin(PI * r);

            vec2 off = vec2((o_h(id, 4.0) * 2.0 - 1.0) * 1.15 * cw, (o_h(id, 5.0) * 2.0 - 1.0) * mix(0.4, 0.12, thin) * ch);
            float spin = (o_h(id, 6.0) * 2.0 - 1.0) * mix(0.5, 0.3, thin) + (o_h(id, 7.0) < 0.25 ? PI : 0.0);
            bool faceDown = o_h(id, 8.0) < 0.16;
            float ph = o_h(id, 9.0) * 6.283;
            vec2 wobble = vec2(sin(b.t * 1.3 + ph), cos(b.t * 1.05 + ph * 1.7)) * (0.002 + 0.006 * gust);
            float rwob = sin(b.t * 0.9 + ph) * (0.03 + 0.07 * gust);

            vec2 center = home + (off + wobble) * k - vec2(0.0, mix(0.35, 0.15, thin) * ch) * lift;
            float ang = (spin + rwob) * k;
            float flip = faceDown ? PI * (1.0 - smoothstep(0.0, 0.6, r)) : 0.0;
            float sx = cos(flip);
            sx = abs(sx) < 0.02 ? 0.02 * sign(sx + 1e-4) : sx;
            float scale = 1.0 + 0.12 * lift;

            vec2 d = q - center;
            if (length(d) > length(halfSize) * scale + 0.025) continue;

            vec2 l = o_rot(-ang) * d / scale;
            l.x /= sx;
            float sd = o_box(l, halfSize);

            vec2 shadowOff = vec2(0.002, 0.0035) * (1.0 + 3.0 * lift + 2.0 * gust * k);
            vec2 ls = o_rot(-ang) * (d - shadowOff) / scale;
            ls.x /= sx;
            float soft = 0.004 + 0.01 * lift;
            float sh = 0.38 * (1.0 - smoothstep(-soft, soft, o_box(ls, halfSize))) * (1.0 - smoothstep(0.75, 1.0, r));

            float amp = 0.006 * (1.0 - smoothstep(0.7, 1.0, r));
            float tear = 0.0;
            float fiber = 0.0;
            if (amp > 0.0 && abs(sd) < 0.012) {
                vec2 nl = l + id * 0.37;
                tear = amp * (0.55 * noise(nl * 30.0) + 0.3 * noise(nl * 95.0) + 0.15 * noise(nl * 300.0));
                fiber = noise(nl * vec2(420.0, 420.0));
            }
            float sdT = sd + tear;
            float cov = (1.0 - smoothstep(-pix, pix, sdT)) * mix(1.0, mapRim, smoothstep(0.5, 1.0, r));

            float kt = 1.0 - smoothstep(0.0, 0.12, r);
            vec2 tp = o_rot(0.75) * (l - vec2(halfSize.x * 0.9, -halfSize.y * 0.85));
            float hasTape = o_h(id, 10.0) < 0.3 ? kt : 0.0;
            float tape = hasTape * (1.0 - smoothstep(-pix, pix, o_box(tp, vec2(0.014, 0.0045))));
            vec2 pinPos = vec2(0.0, -halfSize.y * 0.45);
            float hasPin = (!faceDown && o_h(id, 11.0) < 0.22) ? kt : 0.0;
            float pinD = length(l - pinPos);
            float pin = hasPin * (1.0 - smoothstep(0.0045 - pix, 0.0045 + pix, pinD));
            float pinShadow = hasPin * (1.0 - smoothstep(0.003, 0.007, length(l - pinPos - vec2(0.003, 0.004))));

            float total = max(cov, max(tape * 0.85, pin));
            if (total <= 0.001 && sh <= 0.001) continue;

            vec3 col = vec3(0.0);
            if (cov > 0.0) {
                vec2 uv = (home + l) / vec2(b.aspect, 1.0);
                vec4 tex = texture(MapSampler, clamp(uv, 0.0, 1.0));
                float onMap = step(0.0, uv.x) * step(uv.x, 1.0);
                vec3 paper = vec3(0.88, 0.80, 0.64);
                vec3 front = mix(paper, tex.rgb, tex.a * onMap);
                if (sx < 0.0) {
                    float lum = dot(front, vec3(0.3, 0.55, 0.15));
                    col = mix(vec3(0.87, 0.76, 0.55), vec3(lum) * vec3(0.9, 0.75, 0.55), 0.2);
                    col *= 0.92 + 0.08 * noise(l * 160.0 + id);
                } else {
                    col = mix(front, front * vec3(0.95, 0.88, 0.76), 0.35 * k);
                }
                float edgeShade = smoothstep(0.0, 0.012, -sdT);
                col *= mix(1.0, 0.86 + 0.14 * edgeShade, 1.0 - r * r);
                float curl = sin(b.t * 1.7 + ph) * (0.04 + 0.06 * gust) * k;
                col *= 1.0 + 0.08 * lift + curl * (l.x / halfSize.x);
                float rim = (1.0 - smoothstep(0.0, 0.0028, -sdT)) * (0.5 + 0.5 * fiber) * (amp / 0.006);
                col = mix(col, vec3(0.97, 0.94, 0.86), rim * 0.85);
                col *= mix(1.0, 0.7, pinShadow * 0.6);
            }
            col = mix(col, vec3(0.93, 0.89, 0.74) * (cov > 0.0 ? col / max(max(col.r, col.g), 0.3) * 0.25 + 0.75 : vec3(1.0)), tape * 0.55);
            vec3 pinCol = mix(vec3(0.55, 0.13, 0.08), vec3(1.0, 0.75, 0.6), smoothstep(0.003, 0.0, length(l - pinPos + vec2(0.0013, 0.0015))));
            col = mix(col, pinCol, pin);

            pieces[count] = vec4(col * total, total);
            shadows[count] = sh;
            zs[count] = o_h(id, 12.0) + 2.0 * lift + (sx < 0.0 ? 0.0 : 0.1);
            count++;
        }
    }

    float last = -1.0;
    for (int n = 0; n < NEIGHBOURS; n++) {
        if (n >= count) break;
        int pick = -1;
        float best = 1.0e9;
        for (int i = 0; i < NEIGHBOURS; i++) {
            if (i >= count) break;
            if (zs[i] > last && zs[i] < best) {
                best = zs[i];
                pick = i;
            }
        }
        if (pick < 0) break;
        last = best;
        float s = shadows[pick];
        acc = vec4(acc.rgb * (1.0 - s), s + acc.a * (1.0 - s));
        vec4 layer = pieces[pick];
        acc = layer + acc * (1.0 - layer.a);
    }

    return acc * fade;
}

vec4 design(Band b) {
    return designO(b);
}

void main() {
    vec4 under = texture(InSampler, texCoord);
    vec2 fit = vec2(Scale * PageAspect / (OutSize.x / OutSize.y), Scale);
    vec2 page = vec2((texCoord.x - 0.5) / fit.x + 0.5, 0.5 - (texCoord.y - 0.5) / fit.y);
    vec2 local = (page - Rect.xy) / Rect.zw;
    float spill = SPILL / Rect.z;
    if (local.x < -spill || local.x > 1.0 + spill || local.y < -REACH_UP || local.y > 1.0 + REACH_DOWN) {
        fragColor = under;
        return;
    }
    vec4 fitInfo = texture(ScrollSampler, vec2(0.75, 0.5));
    bool known = fitInfo.b > 0.5;
    float k = known ? (fitInfo.r * 255.0 + fitInfo.g) / 255.0 : 1.0;
    float floorDist = known ? ContentNear * k : 0.0;
    // The page pass already painted over the signal markers, so the designs draw across them
    float depth = texture(DepthSampler, texCoord).r;
    float dist = depth > 0.0 ? Near / depth : 1.0e9;
    bool marker = dist > (MarkerDistance - FogDepthSpan - 0.03) * k && dist < (MarkerDistance + 0.03) * k;
    if (dist >= floorDist && dist < NearCutoff * k && !marker) {
        fragColor = under;
        return;
    }

    float rim = smoothstep(0.0, 0.03, min(min(local.x, 1.0 - local.x), min(local.y, 1.0 - local.y)));
    vec4 map = texture(MapSampler, clamp(local, 0.0, 1.0));
    vec3 color = mix(under.rgb, map.rgb, map.a * rim);

    vec2 highlight = signal(HIGHLIGHT_SLOT);
    if (highlight.g > 0.5) {
        int band = clamp(int(floor(highlight.r * float(BANDS - 1) + 0.5)), 0, BANDS - 1);
        float lit = smoothstep(edge(band) - 0.003, edge(band) + 0.003, local.y) * (1.0 - smoothstep(edge(band + 1) - 0.003, edge(band + 1) + 0.003, local.y));
        color = mix(color, min(color * 1.2 + vec3(0.04, 0.03, 0.0), vec3(1.0)), lit * rim);
    }

    Band b;
    b.local = local;
    b.aspect = Rect.z * PageAspect / Rect.w;
    b.q = vec2(local.x * b.aspect, local.y);
    b.t = GameTime * 1200.0;
    b.pixel = 1.0 / (OutSize.y * fit.y * Rect.w);
    // Shallow bands first, so each design can lie over the band above
    for (int i = 0; i < BANDS; i++) {
        float p = progress(i);
        if (p >= 1.0 || local.y < edge(i) - REACH_UP || local.y > edge(i + 1) + REACH_DOWN) continue;
        b.top = edge(i);
        b.bottom = edge(i + 1);
        b.progress = p;
        b.index = i;
        vec4 layer = design(b);
        color = layer.rgb + color * (1.0 - layer.a);
    }
    fragColor = vec4(color, 1.0);
}
