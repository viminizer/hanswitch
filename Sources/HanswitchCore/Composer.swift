import Foundation

// MARK: - Hangul (2-Set layout)

let jamoForKey: [Character: Character] = [
    "q": "ㅂ", "w": "ㅈ", "e": "ㄷ", "r": "ㄱ", "t": "ㅅ", "y": "ㅛ", "u": "ㅕ", "i": "ㅑ", "o": "ㅐ", "p": "ㅔ",
    "a": "ㅁ", "s": "ㄴ", "d": "ㅇ", "f": "ㄹ", "g": "ㅎ", "h": "ㅗ", "j": "ㅓ", "k": "ㅏ", "l": "ㅣ",
    "z": "ㅋ", "x": "ㅌ", "c": "ㅊ", "v": "ㅍ", "b": "ㅠ", "n": "ㅜ", "m": "ㅡ",
    "Q": "ㅃ", "W": "ㅉ", "E": "ㄸ", "R": "ㄲ", "T": "ㅆ", "O": "ㅒ", "P": "ㅖ",
]
let cho = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ")
let jung = Array("ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ")
let jong = Array(" ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ")
let vowelPairs: [String: Character] = ["ㅗㅏ": "ㅘ", "ㅗㅐ": "ㅙ", "ㅗㅣ": "ㅚ", "ㅜㅓ": "ㅝ", "ㅜㅔ": "ㅞ", "ㅜㅣ": "ㅟ", "ㅡㅣ": "ㅢ"]
let finalPairs: [String: Character] = [
    "ㄱㅅ": "ㄳ", "ㄴㅈ": "ㄵ", "ㄴㅎ": "ㄶ", "ㄹㄱ": "ㄺ", "ㄹㅁ": "ㄻ", "ㄹㅂ": "ㄼ",
    "ㄹㅅ": "ㄽ", "ㄹㅌ": "ㄾ", "ㄹㅍ": "ㄿ", "ㄹㅎ": "ㅀ", "ㅂㅅ": "ㅄ",
]

func jamo(_ key: Character) -> Character? { jamoForKey[key] ?? jamoForKey[Character(key.lowercased())] }

package typealias Hangul = (text: String, valid: Bool, sizes: [Int])

/// Composes QWERTY keys into Hangul. `valid` is false if any jamo is left on its own.
/// `sizes` is how many keys made each output character.
package func compose(_ keys: String) -> Hangul {
    let j = keys.map { jamo($0) ?? $0 }
    let isVowel = { (i: Int) in i < j.count && jung.contains(j[i]) }
    var out = "", valid = true, i = 0, sizes: [Int] = []
    while i < j.count {
        let start = i
        defer { sizes.append(i - start) }
        if cho.contains(j[i]) && isVowel(i + 1) {
            let c = j[i]
            var v = j[i + 1]
            i += 2
            if isVowel(i), let p = vowelPairs["\(v)\(j[i])"] { v = p; i += 1 }
            var f: Character = " "
            if i < j.count, jong.contains(j[i]), !isVowel(i + 1) {
                f = j[i]; i += 1
                if i < j.count, let p = finalPairs["\(f)\(j[i])"], !isVowel(i + 1) { f = p; i += 1 }
            }
            let code = 0xAC00 + (cho.firstIndex(of: c)! * 21 + jung.firstIndex(of: v)!) * 28 + jong.firstIndex(of: f)!
            out.append(Character(UnicodeScalar(code)!))
        } else {
            // lone consonant pairs (ㄱㅅ → ㄳ) aren't merged like the IME does, so the
            // backspace count can be off by one for those. Only matters for gibberish in Korean mode.
            if !j[i].isNumber { valid = false } // digits sit next to Hangul fine (3시)
            if isVowel(i), isVowel(i + 1), let p = vowelPairs["\(j[i])\(j[i + 1])"] { out.append(p); i += 2 } else { out.append(j[i]); i += 1 }
        }
    }
    return (out, valid, sizes)
}
