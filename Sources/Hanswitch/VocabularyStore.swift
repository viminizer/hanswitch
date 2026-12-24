import Foundation
import HanswitchCore

let vocabURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/hanswitch/vocab.json")

func loadVocabulary(_ url: URL) -> Vocab? {
    do { return try JSONDecoder().decode(Vocab.self, from: Data(contentsOf: url)) }
    catch CocoaError.fileReadNoSuchFile { return Vocab() }
    catch {
        print("Cannot read vocabulary. Saving is disabled to preserve the file.")
        return nil
    }
}

func saveVocabulary(_ vocab: Vocab) {
    do {
        try FileManager.default.createDirectory(at: vocabURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(vocab).write(to: vocabURL, options: .atomic)
    } catch { print("Could not save vocabulary.") }
}
