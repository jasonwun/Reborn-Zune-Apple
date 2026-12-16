import XCTest
import simd
@testable import RebornZuneCore

/// Surface-level checks for `LightingParameters` and the selected shader
/// falloff. Native Metal screenshots verify the rendered lighting.
final class LightingShaderTests: XCTestCase {
    private let panel = CGSize(width: 1920, height: 1080)

    func testParametersDefaultsMatchSelectedLighting() {
        let params = LightingParameters(
            panelSize: panel,
            light1Position: SIMD3<Float>(200, 700, 200),
            light1Color: SIMD3<Float>(0.525, 0.361, 0.165),
            light2Position: SIMD3<Float>(2300, 700, 200),
            light2Color: SIMD3<Float>(0.506, 0.149, 0.545)
        )

        XCTAssertEqual(params.light1Intensity, 2.0, accuracy: 1e-6)
        XCTAssertEqual(params.light2Intensity, 2.0, accuracy: 1e-6)
        XCTAssertEqual(params.ambientColor.x, 0.02, accuracy: 1e-3)
        XCTAssertEqual(params.ambientColor.y, 0.02, accuracy: 1e-3)
        XCTAssertEqual(params.ambientColor.z, 0.02, accuracy: 1e-3)
    }

    func testShaderUsesSelectedFalloff() throws {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let sourceURL = repositoryRoot.appending(path: "Sources/RebornZuneCore/Views/LightingShader.metal")
        let source = try String(contentsOf: sourceURL, encoding: .utf8)

        XCTAssertTrue(source.contains("pow(max(0.0, dot(normal, light1Dir)), 1.5)"))
        XCTAssertTrue(source.contains("pow(max(0.0, dot(normal, light2Dir)), 1.5)"))
        XCTAssertFalse(source.contains("falloffExponent"))
    }

    func testParametersStoredFieldCount() {
        // Eight stored fields after M5.6 removed `attenuationScale`. This
        // assertion uses `Mirror` to detect any silent re-introduction of an
        // attenuation-style parameter.
        let params = LightingParameters(
            panelSize: panel,
            light1Position: SIMD3<Float>(0, 0, 200),
            light1Color: SIMD3<Float>(1, 1, 1),
            light2Position: SIMD3<Float>(0, 0, 200),
            light2Color: SIMD3<Float>(1, 1, 1)
        )
        let mirror = Mirror(reflecting: params)
        XCTAssertEqual(mirror.children.count, 8)
        let names = Set(mirror.children.compactMap(\.label))
        XCTAssertFalse(
            names.contains("attenuationScale"),
            "attenuationScale was removed in M5.6 — Lambertian dot-product " +
            "falloff replaces it. Found stored fields: \(names)"
        )
    }

    func testCustomIntensityAndAmbientArePreserved() {
        let params = LightingParameters(
            panelSize: panel,
            light1Position: SIMD3<Float>(100, 200, 200),
            light1Color: SIMD3<Float>(1, 0, 0),
            light1Intensity: 1.7,
            light2Position: SIMD3<Float>(300, 400, 200),
            light2Color: SIMD3<Float>(0, 0, 1),
            light2Intensity: 1.1,
            ambientColor: SIMD3<Float>(0.20, 0.20, 0.20)
        )
        XCTAssertEqual(params.light1Intensity, 1.7, accuracy: 1e-6)
        XCTAssertEqual(params.light2Intensity, 1.1, accuracy: 1e-6)
        XCTAssertEqual(params.ambientColor.x, 0.20, accuracy: 1e-6)
    }
}
