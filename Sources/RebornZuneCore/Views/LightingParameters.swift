import CoreGraphics
import simd

/// Per-frame uniform values consumed by the `zuneLighting` Metal shader.
///
/// The shader applies two animated point lights and a single ambient color
/// to a pre-desaturated (via SwiftUI `.saturation(0)`) tile-wall pixel.
///
/// M5.6 update: switched the shader to Lambertian diffuse against a
/// surface normal of (0, 0, 1). The light's Z-component (80, baked into
/// the keyframe positions) provides the natural pool falloff, so a
/// separate `attenuationScale` parameter is no longer needed and has been
/// removed from this type and the shader signature.
///
/// Defaults are calibrated against native comparisons of linear, squared,
/// and intermediate Lambertian falloffs:
/// - `light1Intensity` / `light2Intensity` = 2.0, paired with the shader's
///   `pow(diff, 1.5)` falloff and Z=80 for bright, focused pools.
/// - `ambientColor` = (0.02, 0.02, 0.02), keeping the surround near-dark.
///   Earlier tuning used intensity 1.5 with linear falloff and the same
///   ambient and Z values.
///
/// `ambientColor` is the ambient RGB **already multiplied by the ambient
/// intensity** — the shader does not re-scale it.
public struct LightingParameters: Equatable, Sendable {
    public var panelSize: CGSize
    public var light1Position: SIMD3<Float>
    public var light1Color: SIMD3<Float>
    public var light1Intensity: Float
    public var light2Position: SIMD3<Float>
    public var light2Color: SIMD3<Float>
    public var light2Intensity: Float
    public var ambientColor: SIMD3<Float>

    public init(
        panelSize: CGSize,
        light1Position: SIMD3<Float>,
        light1Color: SIMD3<Float>,
        light1Intensity: Float = 2.0,
        light2Position: SIMD3<Float>,
        light2Color: SIMD3<Float>,
        light2Intensity: Float = 2.0,
        ambientColor: SIMD3<Float> = SIMD3<Float>(0.02, 0.02, 0.02)
    ) {
        self.panelSize = panelSize
        self.light1Position = light1Position
        self.light1Color = light1Color
        self.light1Intensity = light1Intensity
        self.light2Position = light2Position
        self.light2Color = light2Color
        self.light2Intensity = light2Intensity
        self.ambientColor = ambientColor
    }
}
