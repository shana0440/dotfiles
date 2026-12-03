#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 resolution;
    vec4 fillColor;
    vec4 ringColor;
    vec4 shadowColor;
    vec4 drop;
    float dropRadius;
    vec4 wall;
    float neckBlend;
} ubuf;

const float FAR_AWAY = 1e5;

float centeredBox(vec2 point, vec4 shape, float radius)
{
    vec2 halfSize = shape.zw;
    if (halfSize.x <= 0.001 || halfSize.y <= 0.001)
        return FAR_AWAY;
    radius = min(radius, min(halfSize.x, halfSize.y));
    vec2 edge = abs(point - shape.xy) - halfSize + vec2(radius);
    return length(max(edge, vec2(0.0))) + min(max(edge.x, edge.y), 0.0) - radius;
}

float polynomialSmoothMinimum(float first, float second, float radius)
{
    if (radius <= 0.001)
        return min(first, second);
    float influence = max(radius - abs(first - second), 0.0) / radius;
    return min(first, second) - influence * influence * radius * 0.25;
}

float liquidSurfaceDistance(vec2 point)
{
    float drop = centeredBox(point, ubuf.drop, ubuf.dropRadius);
    float wall = centeredBox(point, ubuf.wall, ubuf.wall.w);
    return polynomialSmoothMinimum(drop, wall, ubuf.neckBlend);
}

void main()
{
    vec2 point = qt_TexCoord0 * ubuf.resolution;
    float surface = liquidSurfaceDistance(point);
    vec2 pixelSizeStableAcrossCreases = fwidth(point);
    float onePixel = max(max(pixelSizeStableAcrossCreases.x, pixelSizeStableAcrossCreases.y), 0.001);
    float outer = clamp(0.5 - surface / onePixel, 0.0, 1.0);
    float insideBorder = clamp(0.5 - (surface + 1.0) / onePixel, 0.0, 1.0);
    float border = outer - insideBorder;

    vec4 premultipliedColor = ubuf.fillColor * insideBorder + ubuf.ringColor * border;

    const vec2 shadowOffset = vec2(0.0, 4.0);
    const float shadowSpread = -4.0;
    const float shadowBlur = 12.0;
    float shadowSurface = liquidSurfaceDistance(point - shadowOffset) - shadowSpread;
    float shadow = ubuf.shadowColor.a * (1.0 - smoothstep(-shadowBlur, shadowBlur, shadowSurface));
    premultipliedColor += vec4(ubuf.shadowColor.rgb, 1.0) * shadow * (1.0 - premultipliedColor.a);

    fragColor = premultipliedColor * ubuf.qt_Opacity;
}
