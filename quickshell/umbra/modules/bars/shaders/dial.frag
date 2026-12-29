#version 440
// The weather ring's dial: fine strokes on an ellipse, seen from a little above, so those in front are long and bright and
// those at the back short and dim. They turn with the hours.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec2 radii;
    float turned;       // radians
    float hours;        // the strokes leave room for this many hours
    vec4 color;
    vec4 lit;
};
void main() {
    vec2 p = (qt_TexCoord0 - 0.5) * size, q = p / radii;
    float r = length(q), ang = atan(q.y, q.x), near = (q.y / max(r, 0.001) + 1.0) * 0.5;
    float off = (r - 1.0) * length(p) / max(r, 0.001);                 // pixels from the line, along the ray
    float n = 96.0, t = (ang - turned) / 6.2831853 * n, k = floor(t + 0.5), wide = 6.2831853 / n * length(p);
    float big = step(abs(mod(k, 12.0)), 0.5);
    float side = abs(t - k) * wide, half_ = mix(0.45, 1.0, near) * mix(1.0, 1.5, big), len = mix(2.0, 7.0, near) * mix(1.0, 1.7, big);
    float s = smoothstep(half_ + 0.6, half_ - 0.4, side) * smoothstep(len + 0.7, len - 0.7, abs(off));
    float gap = 6.2831853 / max(hours, 1.0), at = abs(fract((ang - 1.5707963 - turned) / gap + 0.5) - 0.5) * gap * length(p);
    s *= smoothstep(0.0, 7.0, at - mix(17.0, 33.0, near * near));
    float front = pow(near, 10.0);
    vec4 c = mix(color, lit, front) * s * mix(0.16, 0.95, near * near);
    c += lit * exp(-abs(off) / 13.0) * front * 0.22;                    // the light under the hour in front
    fragColor = c * qt_Opacity;
}
