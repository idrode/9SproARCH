#version 440
// Gestures.qml's Minimise: the window's picture, cut (not squashed) to the
// shape it has on the way to the icon, with round corners.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;      // of the card, px
    float radius;   // px
    float aspect;   // height / width of the picture
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 p = qt_TexCoord0 * size;
    vec2 q = abs(p - size * 0.5) - (size * 0.5 - radius);
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    float inside = clamp(0.5 - d / max(fwidth(d), 0.0001), 0.0, 1.0);
    vec2 uv = vec2(qt_TexCoord0.x, p.y / (size.x * aspect));
    fragColor = texture(source, uv) * inside * qt_Opacity;
}
