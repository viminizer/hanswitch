import Foundation

/// Probability of Korean given the physical 2-Set keys. The language detector
/// combines this evidence with spelling, context and explicit layout choices.
struct LayoutModel: Decodable {
    private let weights: [Double]
    private let ratios: [String: Double]

    static let bundled: LayoutModel? = {
        guard let model = try? JSONDecoder().decode(LayoutModel.self, from: Data(layoutWeights.utf8)),
              model.weights.count == 4, !model.ratios.isEmpty else { return nil }
        return model
    }()

    func koreanScore(_ keys: String) -> Double? {
        guard (2...40).contains(keys.utf8.count),
              keys.allSatisfy({ $0.isASCII && $0.isLetter }) else { return nil }
        let bytes = Array(("^" + keys.lowercased() + "$").utf8)
        var logOdds = weights[0] + weights[3] * Double(min(keys.utf8.count, 12)) / 12
        for n in 2...3 {
            let count = bytes.count - n + 1
            var sum = 0.0
            for i in 0..<count {
                let gram = String(decoding: bytes[i..<(i + n)], as: UTF8.self)
                sum += ratios[gram, default: 0]
            }
            logOdds += weights[n - 1] * sum / Double(count)
        }
        return 1 / (1 + exp(-logOdds))
    }
}
