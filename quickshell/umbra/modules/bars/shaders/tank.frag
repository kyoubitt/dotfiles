#version 440
// Liquid in a rounded shape: it stands up to `level`, with one long calm swell on it.
// Build: qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o tank.frag.qsb tank.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    float level;    // 0 to 1
    float swell;    // how lively it is; the wave is about a quarter of it high, in pixels
    float beat;     // 0 to 2 pi, once round
    vec2 size;
    vec4 tone;
};

const float TAU = 6.2831853;

void main() {
    vec2 at = qt_TexCoord0 * size;
    float depth = at.y - size.y * (1.0 - level), along = qt_TexCoord0.x;
    // not a whole wave across, so the two sides are never level
    float under = depth + swell * (0.22 * sin(TAU * 0.7 * along + beat) + 0.06 * sin(TAU * 1.6 * along - beat));

    // the rounded shape, soft over one pixel
    vec2 corner = abs(at - size * 0.5) - size * 0.5 + radius;
    float edge = length(max(corner, 0.0)) + min(max(corner.x, corner.y), 0.0) - radius;
    float inside = 1.0 - smoothstep(-0.75, 0.75, edge);

    // darkest at the surface
    vec3 body = tone.rgb * mix(0.89, 1.0, clamp(depth / size.y, 0.0, 1.0));
    float a = smoothstep(-0.75, 0.75, under) * inside * tone.a * qt_Opacity;
    fragColor = vec4(body * a, a);
}
