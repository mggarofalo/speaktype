// wrapperbench MODEL WAV warm|nowarm LOCKFILE  -> one JSON line
import Foundation
import WhisperCPP

func now() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e6 }
let a = CommandLine.arguments
let warm = a[3] == "warm"
let threads = Int32(max(1, ProcessInfo.processInfo.activeProcessorCount - 2))
whisper_log_set({ _, _, _ in }, nil)

let d = try! Data(contentsOf: URL(fileURLWithPath: a[2]))
// 16 kHz mono s16 WAV; the data chunk does not start at byte 44 in these files.
let dataAt = d.range(of: Data("data".utf8))!.upperBound + 4
let samples: [Float] = Data(d[dataAt...]).withUnsafeBytes { $0.bindMemory(to: Int16.self).map { Float($0) / 32768 } }

let fd = open(a[4], O_RDWR | O_CREAT, 0o644)
flock(fd, LOCK_EX)
var t = now()
var ctx: WhisperCPPContext? = try! WhisperCPPContext(modelPath: a[1], useGPU: true)
let loadMs = now() - t
t = now()
if warm { ctx!.warmUp(threads: threads) }
let warmMs = now() - t
var runs: [Double] = []
var text = ""
for _ in 0..<3 {
    t = now()
    text = try! ctx!.transcribe(
        samples: samples, language: "en", initialPrompt: nil, threads: threads, noContext: true
    ).text
    runs.append(now() - t)
}
flock(fd, LOCK_UN)
ctx = nil  // whisper_free before exit, or ggml's Metal teardown asserts
let out: [String: Any] = ["warm": warm, "load_ms": loadMs, "warm_ms": warmMs, "run_ms": runs, "text": text]
print(String(data: try! JSONSerialization.data(withJSONObject: out, options: [.sortedKeys]), encoding: .utf8)!)
