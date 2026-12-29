#version 440
// The song as threads of light swinging about a middle line. At rest it is one calm line. Build: qsb --qt6 -o sound.frag.qsb sound.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    vec4 toneA;
    vec4 toneB;
    vec4 l0;            // sixteen notes, 0..1
    vec4 l1;
    vec4 l2;
    vec4 l3;
    vec4 params;        // time, threads, waves across, line width (px)
    vec4 more;          // how far the glow reaches (px), how much the ends fade (0..1)
};

float note(int i) {
    if (i < 0) i = 0;
    if (i > 15) i = 15;
    vec4 v = i < 4 ? l0 : i < 8 ? l1 : i < 12 ? l2 : l3;
    int k = i - (i / 4) * 4;
    return k == 0 ? v.x : k == 1 ? v.y : k == 2 ? v.z : v.w;
}
float level(float x) {
    float u = clamp(x, 0.0, 1.0) * 15.0;
    int i = int(floor(u));
    float t = u - float(i);
    t = t * t * (3.0 - 2.0 * t);
    return mix(note(i), note(i + 1), t);
}
float swing(float x, float k) {
    float side = max(0.0, 1.0 - pow(abs(2.0 * x - 1.0), 3.0));
    float turn = 6.2831853 * params.z * (1.0 + 0.22 * k);
    return level(x) * side * (1.0 - 0.28 * k) * sin(x * turn + params.x * (2.2 - 0.7 * k) + k * 1.9);
}

void main() {
    float x = qt_TexCoord0.x, y = (qt_TexCoord0.y - 0.5) * itemSize.y;
    float room = max(itemSize.y * 0.5 - params.w * 0.5 - 1.0, 0.0);
    vec3 tone = mix(toneA.rgb, toneB.rgb, smoothstep(0.1, 0.9, x));
    float ends = mix(1.0, smoothstep(0.0, 0.14, x) * smoothstep(0.0, 0.14, 1.0 - x), more.y);
    float loud = level(x);
    vec4 c = vec4(0.0);
    for (int i = 2; i >= 0; --i) {
        float k = float(i);
        if (k >= params.y) continue;
        float d = 1e5, far = min(14.0, more.x * 2.0 + 4.0), px = x * itemSize.x;
        vec2 p = vec2(px, y), was = vec2(px - far, swing((px - far) / itemSize.x, k) * room);
        for (int j = 1; j <= 10; ++j) {
            float ax = px - far + far * 0.2 * float(j);
            vec2 at = vec2(ax, swing(ax / itemSize.x, k) * room), way = at - was, off = p - was;
            d = min(d, length(off - way * clamp(dot(off, way) / dot(way, way), 0.0, 1.0)));
            was = at;
        }
        float w = params.w * 0.5 * (1.0 - 0.25 * k), bright = 1.0 - 0.38 * k;
        float a = exp(-max(d - w, 0.0) / max(more.x, 0.1)) * (0.16 + 0.34 * loud) * bright * step(0.1, more.x) * ends;
        c = vec4(tone * a, a) + c * (1.0 - a);
        a = smoothstep(w + 0.7, w - 0.7, d) * bright * ends;
        c = vec4(mix(tone, vec3(1.0), 0.35 * loud * (1.0 - k * 0.5)) * a, a) + c * (1.0 - a);
    }
    fragColor = c * qt_Opacity;
}
