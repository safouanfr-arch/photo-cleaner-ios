import Foundation

struct QualityScore: Hashable, Sendable {
    let sharpness: Double
    let resolution: Double
    let exposure: Double
    let totalScore: Double
    let isLowQuality: Bool
}
