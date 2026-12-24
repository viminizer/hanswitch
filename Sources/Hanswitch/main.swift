import Foundation
import HanswitchCore

let version = "0.2.22"
umask(0o077)
if CommandLine.arguments.contains("--version") { print(version); exit(0) }
if CommandLine.arguments.contains("--evaluate") { evaluate(); exit(0) }
if CommandLine.arguments.contains("--test") { test(); exit(0) }

if var saved = loadVocabulary(vocabURL) {
    if removeKnownTypos(from: &saved) { saveVocabulary(saved) }
    context.vocab = saved
    context.saveVocabulary = saveVocabulary
}
context.onEdit = retype
context.onReset = { undoFocus = nil }
setvbuf(stdout, nil, _IOLBF, 0)
startMonitoring()
print("hanswitch \(version) running. Ctrl+C to stop.")
CFRunLoopRun()
