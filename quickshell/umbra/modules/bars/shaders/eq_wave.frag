#version 440
// The equaliser's line: one smooth curve through ten points, with a glow round it and the song moving under it.
// Build: qsb --qt6 -o eq_wave.frag.qsb eq_wave.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    vec4 toneA;         // left, middle and right of the line
    vec4 toneB;
    vec4 toneC;
    vec4 bands0;        // the ten points, 0 at the bottom of the run and 1 at the top
    vec4 bands1;
    vec4 bands2;        // .z where the run starts, .w how high it is (px)
    vec4 song0;         // the song, low notes first, 0..1
    vec4 song1;
    vec4 song2;
    vec4 song3;
    vec4 state;         // on 0..1, line width (px), where the pointer is (px, below 0 for nowhere), how much it counts
};

float band(int i) {
    if (i < 0) i = 0;
    if (i > 9) i = 9;
    vec4 v = i < 4 ? bands0 : i < 8 ? bands1 : bands2;
    int k = i < 4 ? i : i < 8 ? i - 4 : i - 8;
    return k == 0 ? v.x : k == 1 ? v.y : k == 2 ? v.z : v.w;
}
float note(int i) {
    if (i < 0) i = 0;
    if (i > 15) i = 15;
    vec4 v = i < 4 ? song0 : i < 8 ? song1 : i < 12 ? song2 : song3;
    int k = i - (i / 4) * 4;
    return k == 0 ? v.x : k == 1 ? v.y : k == 2 ? v.z : v.w;
}
// never past a point: where the direction turns, the line is level
float lean(float a, float b) { return a * b <= 0.0 ? 0.0 : 2.0 * a * b / (a + b); }
float line(float u) {
    if (u <= 0.0) return band(0);
    if (u >= 9.0) return band(9);
    int i = int(floor(u));
    float t = u - float(i), p0 = band(i - 1), p1 = band(i), p2 = band(i + 1), p3 = band(i + 2);
    float m1 = i == 0 ? 0.0 : lean(p1 - p0, p2 - p1), m2 = i == 8 ? 0.0 : lean(p2 - p1, p3 - p2);
    float t2 = t * t, t3 = t2 * t;
    return (2.0 * t3 - 3.0 * t2 + 1.0) * p1 + (t3 - 2.0 * t2 + t) * m1 + (3.0 * t2 - 2.0 * t3) * p2 + (t3 - t2) * m2;
}
float song(float x) {
    float u = clamp(x, 0.0, 1.0) * 15.0;
    int i = int(floor(u));
    float t = u - float(i);
    t = t * t * (3.0 - 2.0 * t);
    return mix(note(i), note(i + 1), t);
}
vec4 over(vec4 top, vec4 under) { return top + under * (1.0 - top.a); }

void main() {
    vec2 p = qt_TexCoord0 * itemSize;
    float gap = itemSize.x / 10.0, top = bands2.z, run = bands2.w, on = state.x;
    float u = p.x / gap - 0.5;
    float y = top + (1.0 - line(u)) * run;
    // the real distance to the line, piece by piece: judging it by the slope alone smears the light above steep parts
    float d = 1e5;
    vec2 was = vec2(p.x - 32.0, top + (1.0 - line((p.x - 32.0) / gap - 0.5)) * run);
    for (int i = 1; i <= 16; ++i) {
        float x = p.x - 32.0 + 4.0 * float(i);
        vec2 at = vec2(x, top + (1.0 - line(x / gap - 0.5)) * run), way = at - was, off = p - was;
        d = min(d, length(off - way * clamp(dot(off, way) / dot(way, way), 0.0, 1.0)));
        was = at;
    }

    float across = p.x / itemSize.x;
    vec3 tone = across < 0.5 ? mix(toneA.rgb, toneB.rgb, smoothstep(0.0, 0.5, across)) : mix(toneB.rgb, toneC.rgb, smoothstep(0.5, 1.0, across));
    tone = mix(vec3(dot(tone, vec3(0.3, 0.59, 0.11))) * 0.8, tone, on);
    float ends = smoothstep(0.0, gap * 0.5, p.x) * smoothstep(0.0, gap * 0.5, itemSize.x - p.x);
    float loud = song(across);
    vec4 c = vec4(0.0);

    // under the line: its own light, falling off downwards
    float floorY = top + run + 6.0;
    float below = smoothstep(y - 1.0, y + 1.0, p.y) * clamp(1.0 - (p.y - y) / max(floorY - y, 1.0), 0.0, 1.0);
    float a = below * below * mix(0.05, 0.20 + 0.14 * loud, on) * ends * step(p.y, floorY);
    c = over(vec4(tone * a, a), c);

    // the song: a soft swell from the floor, brightest along its edge
    float h = loud * run * 0.62, sy = floorY - h;
    float inside = smoothstep(sy - 1.5, sy + 1.5, p.y) * step(p.y, floorY);
    float rim = exp(-abs(p.y - sy) * 0.16) * smoothstep(1.0, 10.0, h) * step(p.y, floorY);
    a = (inside * 0.20 * clamp(1.0 - (p.y - sy) / max(h, 1.0) * 0.7, 0.0, 1.0) + rim * 0.32) * on * ends;
    c = over(vec4(tone * a, a), c);

    // zero: dots
    float zero = top + run * 0.5;
    a = smoothstep(1.4, 0.6, length(vec2(mod(p.x, 8.0) - 4.0, p.y - zero))) * 0.22;
    c = over(vec4(vec3(a), a), c);

    // the glow, wider with the music and near the pointer, then the line and the light along its middle
    float near = state.z < 0.0 ? 0.0 : exp(-pow((p.x - state.z) / (gap * 0.9), 2.0)) * state.w;
    float w = state.y * 0.5 * (1.0 + 0.25 * near);
    float reach = 7.0 + 12.0 * loud + 7.0 * near;
    a = (exp(-max(d - w, 0.0) / reach) * (0.34 + 0.30 * loud + 0.2 * near) + exp(-max(d - w, 0.0) / 2.5) * 0.25) * on * ends;
    c = over(vec4(tone * a, a), c);
    a = smoothstep(w + 0.8, w - 0.8, d) * mix(0.6, 1.0, on) * ends;
    c = over(vec4(mix(tone, vec3(1.0), 0.12 * on) * a, a), c);
    a = smoothstep(w * 0.55, 0.0, d) * (0.45 + 0.4 * loud) * on * ends;
    c = over(vec4(vec3(a), a), c);
    fragColor = c * qt_Opacity;
}
