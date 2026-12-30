#version 440
// The weather panel's sky: what the hour in front of the ring looks like outside. It lies over the glass, stops just
// inside the sheet's rim; under a bar that is one strip it fades in. Every kind of weather is an amount from 0 to 1, so one
// hour can turn into the next.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    vec2 size;
    vec2 sun;           // where the sun or the moon stands, in pixels
    float night;
    float cloud;
    float rain;
    float snow;
    float fog;
    float storm;
    float wind;         // how far rain and snow are blown sideways
    float pale;         // 1: light glass with dark text
    float head;         // how far down it fades in, 0: not at all
    float ends;         // how far the sheet has come down
    float radius;       // of its lower corners
    vec4 high;          // the sky above
    vec4 low;           // and near the ground
    vec4 lamp;          // the light of the sun or the moon
};

float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { float s = 0.0, a = 0.5; for (int i = 0; i < 4; i++) { s += a * noise(p); p = p * 2.03 + 17.1; a *= 0.5; } return s; }

void main() {
    vec2 p = qt_TexCoord0 * size, u = p / size.y;
    float up = qt_TexCoord0.y;
    vec3 sky = mix(high.rgb, low.rgb, smoothstep(0.0, 1.0, up));
    float a = mix(0.55, 0.32, up);
    vec3 add = vec3(0.0);

    // sun or moon: a disc, and the light round it
    float far = length(p - sun) / size.y, clear = 1.0 - 0.85 * cloud;
    float glow = exp(-far * 3.4) * 0.42 + exp(-far * 13.0) * 0.36;
    add += lamp.rgb * glow * mix(1.0, 0.45, night) * clear;
    float disc = smoothstep(0.052, 0.046, far);
    float bite = smoothstep(0.050, 0.044, length(p - sun - vec2(0.030, -0.014) * size.y) / size.y);
    add += lamp.rgb * disc * mix(1.0, 1.0 - bite, smoothstep(0.5, 0.9, night)) * smoothstep(0.8, 0.35, max(cloud, 0.75 * fog)) * 0.55;

    // stars, each with its own slow flicker
    if (night > 0.01) {
        vec2 g = p / 26.0, c = floor(g); float h = hash(c);
        vec2 at = vec2(hash(c + 3.1), hash(c + 7.7)) * 0.7 + 0.15;
        float s = step(0.72, h) * smoothstep(0.075, 0.0, length(fract(g) - at));
        add += vec3(s * (0.55 + 0.45 * sin(time * (0.6 + h * 1.6) + h * 40.0))) * night * (1.0 - cloud) * (1.0 - fog) * (1.0 - 0.6 * up);
    }
    // clouds, lit from the side the light is on
    float veil = 0.0;
    if (cloud > 0.01) {
        vec2 q = u * vec2(2.1, 3.4) + vec2(time * 0.022, 0.0);
        float n = fbm(q + fbm(q * 0.9 - time * 0.012)), lit = fbm(q + normalize(sun - p + 0.01) * 0.12);
        veil = smoothstep(0.62 - 0.34 * cloud, 0.95 - 0.2 * cloud, n) * (1.0 - 0.55 * up) * (0.35 + 0.65 * cloud);
        vec3 tone = mix(low.rgb * 1.25 + 0.10, high.rgb * 0.55, clamp((lit - n) * 3.0 + 0.5, 0.0, 1.0));
        sky = mix(sky, tone + lamp.rgb * 0.12 * (1.0 - night), veil); a = mix(a, 0.6, veil);
    }
    if (fog > 0.01) {
        float f = fbm(vec2(u.x * 1.1 + time * 0.03, u.y * 4.5)) * 0.7 + fbm(vec2(u.x * 1.7 - time * 0.02, u.y * 7.0)) * 0.4;
        float w = fog * smoothstep(0.25, 0.8, f) * smoothstep(0.0, 0.5, up);
        sky = mix(sky, low.rgb * 1.2 + 0.16, w); a = mix(a, 0.55, w);
    }
    // rain: three curtains, the near one longer and faster
    if (rain > 0.01) for (int i = 0; i < 3; i++) {
        float d = float(i), k = 1.0 + d * 0.55;
        vec2 q = vec2(p.x + p.y * (0.10 + 0.28 * wind), p.y) / vec2(9.0, 120.0) * k; q.x += d * 31.7;
        float col = floor(q.x), h = hash(vec2(col, d));
        q.y -= time * (3.1 - d * 0.6) + h * 19.0;
        float cell = hash(vec2(col, floor(q.y))), y = fract(q.y);
        float drop = step(1.0 - 0.55 * rain, cell) * smoothstep(0.5, 0.0, abs(fract(q.x) - 0.5) * 2.6) * smoothstep(0.0, 0.45, y) * smoothstep(0.5, 0.46, y);
        add += mix(vec3(0.75, 0.85, 1.0), lamp.rgb, 0.35) * drop * (0.28 - d * 0.06);
    }
    // snow: flakes that sway on their way down
    if (snow > 0.01) for (int i = 0; i < 4; i++) {
        float d = float(i), s = 58.0 - d * 11.0;
        vec2 q = p / s; q.y -= time * (0.75 - d * 0.10); q.x += sin(time * 0.6 + d * 2.0 + q.y * 0.7) * 0.25 - time * wind * 0.5 + d * 9.3;
        vec2 c = floor(q); float h = hash(c + d * 5.0);
        vec2 at = vec2(hash(c + 1.7), hash(c + 9.2)) * 0.6 + 0.2;
        add += vec3(step(1.0 - 0.75 * snow, h) * smoothstep(0.085, 0.02, length(fract(q) - at)) * (0.46 - d * 0.08));
    }
    // lightning: now and then, a double flash
    if (storm > 0.01) {
        float beat = floor(time / 3.7), t = fract(time / 3.7) * 3.7, h = hash(vec2(beat, 4.0));
        float flash = step(0.35, h) * (exp(-t * 9.0) + 0.7 * exp(-abs(t - 0.22) * 22.0));
        add += vec3(0.8, 0.85, 1.0) * flash * storm * (0.10 + 0.5 * veil) * (1.0 - 0.7 * up);
    }

    // on light glass the same sky is drawn as shade instead of light
    vec4 o = vec4(sky * a + add * (1.0 - 0.75 * pale), clamp(a + dot(add, vec3(0.33)) * 0.5, 0.0, 1.0));
    vec2 e = vec2(abs(p.x - size.x * 0.5) - size.x * 0.5, p.y - ends) + radius + 1.5;
    float d = min(max(e.x, e.y), 0.0) + length(max(e, vec2(0.0))) - radius;
    float edge = clamp(0.5 - d, 0.0, 1.0) * (head > 0.0 ? smoothstep(0.0, head, p.y) : 1.0);
    fragColor = o * edge * qt_Opacity;
}
