#version 440
// One wallpaper becoming another, ten ways (WallpaperStage). Both pictures fill the screen and are cropped here.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float p;            // 0 the old picture, 1 the new one
    float kind;
    float seed;
    float oldRatio;     // width / height of the pictures
    float newRatio;
    vec2 size;          // of the screen
    vec2 at;            // where it starts: ripple, ink, shatter
};
layout(binding = 1) uniform sampler2D older;
layout(binding = 2) uniform sampler2D newer;

#define PI 3.14159265
// up is up in here, the pictures are stored top first
vec2 cover(vec2 q, float ratio, float r) { vec2 s = ratio > r ? vec2(r / ratio, 1.0) : vec2(1.0, ratio / r); q = (clamp(q, 0.0, 1.0) - 0.5) * s + 0.5; return vec2(q.x, 1.0 - q.y); }
vec4 A(vec2 q) { return textureLod(older, cover(q, oldRatio, size.x / size.y), 0.0); }
vec4 B(vec2 q) { return textureLod(newer, cover(q, newRatio, size.x / size.y), 0.0); }
float hash(vec2 q) { return fract(sin(dot(q + seed, vec2(127.1, 311.7))) * 43758.5453); }
vec2 hash2(vec2 q) { return vec2(hash(q), hash(q + 57.3)); }
float noise(vec2 q) { vec2 i = floor(q), f = fract(q); f = f * f * (3.0 - 2.0 * f); return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
float cloud(vec2 q) { return 0.5 * noise(q) + 0.28 * noise(q * 2.1 + 7.0) + 0.22 * noise(q * 4.5 + 19.0); }
// the nearest piece: its middle and its number
vec4 piece(vec2 q) {
    vec2 g = floor(q), mid = vec2(0), id = vec2(0);
    float d = 9.0;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        vec2 i = g + vec2(x, y), c = i + 0.15 + 0.7 * hash2(i);
        float e = distance(q, c);
        if (e < d) { d = e; mid = c; id = i; }
    }
    return vec4(mid, id);
}

void main() {
    vec2 u = vec2(qt_TexCoord0.x, 1.0 - qt_TexCoord0.y), px = size, s = vec2(size.x / size.y, 1.0);
    vec2 from = vec2(at.x, 1.0 - at.y), c = u - from;
    // from a corner it has further to go
    float d = length(c * s), far = length(max(from, 1.0 - from) * s) / length(0.5 * s);
    int k = int(kind + 0.5);
    vec4 o;
    if (k == 1) {                               // sand
        vec2 g = floor(u * px / 3.0);
        float e = hash(g), t = clamp(p * 2.0 - u.x * 0.7 - e * 0.3, 0.0, 1.0);
        vec2 m = u + vec2(-t * 0.35 * (0.4 + e), t * t * 0.5 * e);
        o = (e > t * 1.05 && m.y < 1.0 && m.x > 0.0) ? A(m) * (1.0 + 0.25 * t * (hash(floor(m * px / 3.0)) - 0.5)) : B(u);
    } else if (k == 2) {                        // ripple
        float f = p * 1.35 * far, w = exp(-abs(d - f) * 9.0) * sin((d - f) * 55.0) * 0.035 * (1.0 - p * 0.6) * smoothstep(0.0, 0.05, p) * smoothstep(1.0, 0.9, p);
        vec2 q = u + normalize(c + 1e-4) * w;
        o = mix(B(q), A(q), smoothstep(-0.03, 0.03, d - f + 0.04 * smoothstep(0.1, 0.0, p)));
        o.rgb += w * 4.0;
    } else if (k == 3) {                        // burn
        float e = cloud(u * s * 4.0) * 0.75 + 0.25 * (1.0 - u.y) - (p * 1.25 - 0.12);
        o = e > 0.0 ? A(u) : B(u);
        float ends = smoothstep(0.0, 0.08, p) * smoothstep(1.0, 0.92, p);
        o.rgb = mix(o.rgb, vec3(0.06, 0.02, 0.01), smoothstep(0.09, 0.0, e) * step(0.0, e) * ends);
        o.rgb += vec3(1.0, 0.42, 0.08) * smoothstep(0.03, 0.0, abs(e)) * 1.3 * ends;
    } else if (k == 4) {                        // ink
        float e = d * 0.75 + cloud(u * s * 3.5) * 0.55 - p * (1.0 + 0.75 * far) + 0.12;
        o = mix(A(u), B(u), smoothstep(0.1, -0.02, e));
        o.rgb *= 1.0 - 0.75 * smoothstep(0.13, 0.04, e) * smoothstep(-0.1, 0.03, e) * smoothstep(0.0, 0.08, p);
    } else if (k == 5) {                        // page curl
        float R = 0.13, x = u.x + (u.y - 0.5) * 0.16 * sin(p * PI), e = mix(1.0, -R, p);
        o = B(u);
        if (x < e) {
            float q = e + PI * R + e - x;
            o = q <= 1.0 ? vec4(mix(A(vec2(q, u.y)).rgb, vec3(0.92), 0.72), 1.0) : A(u);
        } else if (x < e + R) {
            float t = asin((x - e) / R), b = e + (PI - t) * R, f = e + t * R;
            if (b <= 1.0) o = vec4(mix(A(vec2(b, u.y)).rgb, vec3(0.92), 0.72) * (0.65 + 0.35 * cos(t)), 1.0);
            else if (f <= 1.0) o = A(vec2(f, u.y)) * (0.7 + 0.3 * cos(t));
        } else o.rgb *= 1.0 - 0.45 * exp(-(x - e - R) * 14.0) * sin(p * PI);
    } else if (k == 6) {                        // shatter
        vec2 q = u * s * 6.0;
        vec4 v = piece(q);
        float t = clamp(p * 2.1 - length(v.xy / 6.0 - from * s) / far * 0.8 - 0.25 * hash(v.zw), 0.0, 1.0);
        t *= t;
        vec2 z = v.xy + (q - v.xy) / max(1.0 - t, 0.01);
        vec4 w = piece(z);
        o = (t < 0.99 && w.z == v.z && w.w == v.w) ? A(z / 6.0 / s) * (1.0 + t * (hash(v.zw) - 0.3)) : B(u) * (1.0 - 0.35 * t * (1.0 - t));
    } else if (k == 7) {                        // pixelate
        float z = sin(p * PI);
        vec2 b = vec2(max(1.0, floor(z * z * 70.0))), q = b.x < 2.0 ? u : (floor(u * px / b) + 0.5) * b / px;
        o = mix(A(q), B(q), smoothstep(0.4, 0.6, p));
    } else if (k == 8) {                        // glitch
        float z = sin(p * PI), t = floor(p * 18.0), b = hash(vec2(floor(u.y * (8.0 + hash(vec2(t, 1.0)) * 30.0)), t)), m = (b - 0.5) * step(0.5, b) * z * 0.35;
        vec2 q = u + vec2(m, 0), e = vec2(0.018 * z, 0);
        float w = step(hash(vec2(floor(u.y * 14.0), floor(u.x * 5.0) + t)), smoothstep(0.2, 0.8, p)) * step(0.2, p);
        o = mix(vec4(A(q + e).r, A(q).g, A(q - e).b, 1.0), vec4(B(q + e).r, B(q).g, B(q - e).b, 1.0), w) * (1.0 - 0.12 * z * step(0.5, fract(u.y * px.y / 4.0)));
    } else if (k == 9) {                        // slats
        float N = 16.0, i = floor(u.x * N), f = fract(u.x * N), t = smoothstep(0.0, 1.0, clamp(p * 1.8 - i / N * 0.8, 0.0, 1.0)), w = abs(cos(t * PI)), x = (f - 0.5) / max(w, 0.001) + 0.5;
        vec2 q = vec2((i + x) / N, u.y);
        o = (x >= 0.0 && x <= 1.0) ? (t < 0.5 ? A(q) : B(q)) * (0.35 + 0.65 * w) : vec4(0.02, 0.02, 0.03, 1.0);
    } else {                                    // swirl
        vec2 m = u - 0.5;
        float a = sin(p * PI) * 5.0 * smoothstep(0.95, 0.0, length(m * s));
        vec2 q = m * s;
        q = mat2(cos(a), -sin(a), sin(a), cos(a)) * q / s + 0.5;
        o = mix(A(q), B(q), smoothstep(0.3, 0.7, p));
    }
    fragColor = vec4(o.rgb, 1.0) * qt_Opacity;
}
