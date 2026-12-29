#version 440
// A level as light with a liquid front, inside a rounded pill: it lies on its side or stands upright.
// Build: qsb --qt6 -o liquid.frag.qsb liquid.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    vec4 toneA;         // where it begins
    vec4 toneB;         // its front
    vec4 params;        // level 0..1, how high the waves are (px), time, corner radius (px)
    vec4 more;          // upright (1) or lying (0), how strong the colour is 0..1
};

float box(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }

void main() {
    vec2 p = qt_TexCoord0 * itemSize;
    float along = more.x > 0.5 ? itemSize.y - p.y : p.x, across = more.x > 0.5 ? p.x : p.y;
    float whole = more.x > 0.5 ? itemSize.y : itemSize.x, wide = more.x > 0.5 ? itemSize.x : itemSize.y;
    float t = params.z, u = across / wide * 6.2831853;
    // the waves lie down at both ends, so 0 is empty and 1 is full
    float room = smoothstep(0.0, 0.06, params.x) * smoothstep(0.0, 0.05, 1.0 - params.x);
    float a1 = sin(u * 0.9 + t * 4.1) * 0.6 + sin(u * 1.7 - t * 2.9 + 1.0) * 0.4;
    float a2 = sin(u * 0.8 - t * 3.3 + 2.0) * 0.6 + sin(u * 1.5 + t * 2.3) * 0.4;
    float front = params.x * whole + a1 * params.y * room, back = params.x * whole + (a2 * params.y + 4.0) * room;
    float in1 = smoothstep(0.8, -0.8, along - front) * step(0.0005, params.x), in2 = smoothstep(0.8, -0.8, along - back) * step(0.0005, params.x);
    float g = clamp(along / max(params.x * whole, 1.0), 0.0, 1.0);
    vec3 tone = mix(toneA.rgb, toneB.rgb, g * g);
    vec4 c = vec4(tone, 1.0) * in2 * 0.35 * more.y;
    float a = in1 * mix(0.55, 1.0, g) * more.y;
    c = vec4(tone * a, a) + c * (1.0 - a);
    // light along the front
    float edge = exp(-max(front - along, 0.0) / 5.0) * in1 * 0.55 * room;
    c = vec4(mix(tone, vec3(1.0), 0.6) * edge, edge) + c * (1.0 - edge);
    // and a little that falls past it
    float spill = exp(-max(along - back, 0.0) / 16.0) * (1.0 - in2) * 0.22 * room * step(0.0005, params.x);
    c += vec4(tone * spill, spill) * (1.0 - c.a);
    c *= smoothstep(0.75, -0.75, box(p - itemSize * 0.5, itemSize * 0.5, min(params.w, wide * 0.5)));
    fragColor = c * qt_Opacity;
}
