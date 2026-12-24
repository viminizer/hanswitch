import Foundation
import HanswitchCore

/// Read isolated decisions from stdin. Never start the event tap or load saved vocabulary.
func evaluate(_ policy: DetectionPolicy) {
    let engine = TypingContext(isWord: isWord, suggestions: spellingSuggestions)
    engine.policy = policy
    while let line = readLine() {
        let fields = line.split(separator: "\t")
        guard fields.count == 4, ["en", "ko"].contains(fields[0]),
              ["0", "1", "ko"].contains(fields[1]), ["0", "1"].contains(fields[2]),
              fields[3].utf8.count <= 100,
              fields[3].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "'") }) else {
            print("skip")
            continue
        }
        let keys = String(fields[3])
        let start = DispatchTime.now().uptimeNanoseconds
        let result = engine.replacement(keys: keys, koreanMode: fields[0] == "ko", afterEnglish: fields[1] == "1",
                                        afterKorean: fields[1] == "ko", manual: fields[2] == "1")
        let elapsed = DispatchTime.now().uptimeNanoseconds - start
        print(result == nil ? "keep" : "switch", elapsed)
    }
}
