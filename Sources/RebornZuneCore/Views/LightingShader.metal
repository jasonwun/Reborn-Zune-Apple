#include <metal_stdlib>
using namespace metal;

// Two-point-light + ambient color-effect shader. SwiftUI's `.colorEffect`
// modifier passes `position` (in the layer's coordinate space, in pixels)
// and `currentColor` (the sampled pixel) implicitly; the remaining
// arguments are bound by `Shader(function:arguments:)` in the order below.
//
// Lambertian diffuse model. The tile wall is treated as the z=0 plane
// with surface normal (0, 0, 1). Each pixel's lit contribution from a
// light is `lightColor * lightIntensity * pow(max(0, dot(N, L)), 1.5)`,
// where L is the unit vector from the pixel to the light.
//
// Falloff history: squared in M5.9, linear in M5.26, squared in M16.1,
// and linear in M16.6. The current 1.5 exponent was selected from native
// fixed-keyframe comparisons between linear and squared falloff.
//
// Tiles are pre-desaturated, so `currentColor` here is grayscale;
// multiplying by the warm/cool light contributions tints the pool while
// leaving outside regions to the gray ambient.
//
// Output rgb is `currentColor.rgb * (ambient + light1.contribution +
// light2.contribution)`, alpha is preserved.
[[stitchable]]
half4 zuneLighting(
    float2  position,
    half4   currentColor,
    float2  panelSize,
    float3  light1Pos,
    float3  light1Color,
    float3  light2Pos,
    float3  light2Color,
    float3  ambientColor,
    float   light1Intensity,
    float   light2Intensity
) {
    // panelSize is unused inside the shader at this point — keyframes are
    // already authored in the same panel-pixel space — but we keep it in
    // the signature so future tuning (e.g. normalized falloff) doesn't
    // require resigning the shader.
    (void)panelSize;

    float3 pixelPos = float3(position.x, position.y, 0.0);
    float3 normal   = float3(0.0, 0.0, 1.0);

    float3 light1Dir = normalize(light1Pos - pixelPos);
    float  diff1     = pow(max(0.0, dot(normal, light1Dir)), 1.5);
    float3 contrib1  = light1Color * light1Intensity * diff1;

    float3 light2Dir = normalize(light2Pos - pixelPos);
    float  diff2     = pow(max(0.0, dot(normal, light2Dir)), 1.5);
    float3 contrib2  = light2Color * light2Intensity * diff2;

    float3 totalLight = ambientColor + contrib1 + contrib2;

    // M5.19: desaturate `currentColor` INSIDE the shader rather than
    // relying on SwiftUI's `.saturation(0)` modifier composing with
    // `.colorEffect`. The composition isn't reliable — `.colorEffect`
    // can sample the pre-saturation pixel buffer, so source chrominance
    // leaks through to the lit output (visible as "green tile next to
    // brown tile" instead of uniform-hue tiles in the same light pool).
    // Computing luminance here makes the shader the single source of
    // truth for desaturation; the upstream `.saturation(0)` becomes
    // belt-and-braces redundancy that only matters when the shader is
    // disabled (debug no-lighting mode).
    //
    // BT.709 luminance coefficients — perceptually-weighted gray.
    half lumIn = dot(currentColor.rgb, half3(0.2126, 0.7152, 0.0722));
    half3 grayInput = half3(lumIn, lumIn, lumIn);

    half3 lit = grayInput * half3(totalLight);

    return half4(lit, currentColor.a);
}
