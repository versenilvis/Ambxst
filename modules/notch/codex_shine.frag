#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float phase;
} ubuf;

layout(binding = 1) uniform sampler2D source;

void main() {
    vec4 glyph = texture(source, qt_TexCoord0);
    // Wrap the soft edge back onto the first glyph before the last one goes dark.
    float distanceToBand = abs(fract(qt_TexCoord0.x - ubuf.phase + 0.5) - 0.5);
    float light = 1.0 - smoothstep(0.035, 0.20, distanceToBand);
    // Match the previous highlight composited over the dimmed glyph.
    fragColor = glyph * (0.59 + light * (1.0 - 0.59 * glyph.a)) * ubuf.qt_Opacity;
}
