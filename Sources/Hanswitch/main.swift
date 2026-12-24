import Foundation
import HanswitchCore

let version = "0.2.28"
let policy: DetectionPolicy = CommandLine.arguments.contains("--rules-only") ? .rules :
    (CommandLine.arguments.contains("--shadow") ? .shadow : .assisted)
umask(0o077)
if CommandLine.arguments.contains("--version") { print(version); exit(0) }
if CommandLine.arguments.contains("--evaluate") { evaluate(policy); exit(0) }
if CommandLine.arguments.contains("--test") { test(policy: policy); exit(0) }

if var saved = loadVocabulary(vocabURL) {
    if removeKnownTypos(from: &saved) { saveVocabulary(saved) }
    context.vocab = saved
    context.saveVocabulary = saveVocabulary
}
context.policy = policy
context.onEdit = retype
context.onReset = {
    wordAnchor = nil
    previousAnchor = nil
    undoAnchor = nil
}
setvbuf(stdout, nil, _IOLBF, 0)
startMonitoring()
print("hanswitch \(version) running. Ctrl+C to stop.")
CFRunLoopRun()
