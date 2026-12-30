#version 440
// A window with round corners, made smaller without flicker: the mean of nine points inside each pixel.
layout(location = 0) in vec2 tex;
layout(location = 1) in vec2 spot;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf { mat4 matrix; vec4 crop; vec2 size; vec2 texel; float opacity; float radius; };
layout(binding = 1) uniform sampler2D picture;
void main() {
    vec4 sum = vec4(0.0);
    for (int i = -1; i <= 1; i++) for (int k = -1; k <= 1; k++) sum += texture(picture, tex + vec2(float(i), float(k)) * texel);
    vec2 e = abs(spot - size * 0.5) - size * 0.5 + radius;
    float d = min(max(e.x, e.y), 0.0) + length(max(e, vec2(0.0))) - radius;
    color = sum / 9.0 * clamp(0.5 - d, 0.0, 1.0) * opacity;
}
