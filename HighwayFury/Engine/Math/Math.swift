import simd

@inline(__always)
func clamp(_ value: Float, _ minValue: Float, _ maxValue: Float) -> Float {
    min(max(value, minValue), maxValue)
}

@inline(__always)
func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float {
    a + (b - a) * clamp(t, 0, 1)
}

@inline(__always)
func smoothstep(_ x: Float) -> Float {
    let t = clamp(x, 0, 1)
    return t * t * (3 - 2 * t)
}

extension SIMD3 where Scalar == Float {
    static let zero = SIMD3<Float>(0, 0, 0)
}
