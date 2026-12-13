// Warmup benchmark for the whisper.cpp engine. Links the vendored xcframework
// directly so each phase can be timed in a fresh process.
//
//   warmbench --model M --wav W [--gpu 0|1] [--flash 0|1] [--warm none|silence|encode|clip]
//             [--runs N] [--threads T] [--idle SECONDS] [--nocache 0|1] [--quiet 0|1]
//
// Prints one JSON line on stdout. whisper.cpp's own log goes to stderr.
import Foundation
import whisper

func now() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e6 }

var opts: [String: String] = [:]
var it = CommandLine.arguments.dropFirst().makeIterator()
while let k = it.next() { if k.hasPrefix("--"), let v = it.next() { opts[String(k.dropFirst(2))] = v } }
// --coldcopy SRC DST: write DST with F_NOCACHE so none of its pages are in the
// page cache. The first read of DST then comes from disk, which is the only way
// to get a cold-file sample without root (`purge` needs sudo).
if CommandLine.arguments.count == 4, CommandLine.arguments[1] == "--coldcopy" {
    let src = open(CommandLine.arguments[2], O_RDONLY)
    let dst = open(CommandLine.arguments[3], O_WRONLY | O_CREAT | O_TRUNC, 0o644)
    precondition(src >= 0 && dst >= 0)
    _ = fcntl(dst, F_NOCACHE, 1)
    let cap = 16 << 20
    let buf = UnsafeMutableRawPointer.allocate(byteCount: cap, alignment: 16384)
    while true {
        let n = read(src, buf, cap)
        if n <= 0 { break }
        precondition(write(dst, buf, n) == n)
    }
    _ = fcntl(dst, F_FULLFSYNC)
    close(src); close(dst)
    exit(0)
}
let model = opts["model"]!
let wavPath = opts["wav"]!
let gpu = (opts["gpu"] ?? "1") == "1"
let flash = (opts["flash"] ?? "1") == "1"
let warm = opts["warm"] ?? "none"
let runs = Int(opts["runs"] ?? "3")!
let threads = Int32(opts["threads"] ?? "\(max(1, ProcessInfo.processInfo.activeProcessorCount - 2))")!
let idle = Double(opts["idle"] ?? "0")!
let lang = opts["lang"] ?? "en"

if (opts["quiet"] ?? "0") == "1" { whisper_log_set({ _, _, _ in }, nil) }

func readWav(_ path: String) -> [Float] {
    let d = try! Data(contentsOf: URL(fileURLWithPath: path))
    var off = 12
    while off + 8 <= d.count {
        let id = String(data: d[off..<off + 4], encoding: .ascii)!
        let size = Int(d[off + 4]) | Int(d[off + 5]) << 8 | Int(d[off + 6]) << 16 | Int(d[off + 7]) << 24
        if id == "data" {
            let body = d[(off + 8)..<min(off + 8 + size, d.count)]
            return body.withUnsafeBytes { raw in
                raw.bindMemory(to: Int16.self).map { Float($0) / 32768.0 }
            }
        }
        off += 8 + size + (size & 1)
    }
    fatalError("no data chunk")
}

func params() -> whisper_full_params {
    var p = whisper_full_default_params(WHISPER_SAMPLING_GREEDY)
    p.print_realtime = false; p.print_progress = false; p.print_timestamps = false
    p.n_threads = threads
    p.no_context = true
    p.entropy_thold = 3.0
    p.temperature_inc = 0.2
    return p
}

func full(_ ctx: OpaquePointer, _ samples: [Float]) -> String {
    var p = params()
    return lang.withCString { l in
        p.language = lang == "auto" ? nil : l
        let r = samples.withUnsafeBufferPointer { whisper_full(ctx, p, $0.baseAddress, Int32($0.count)) }
        precondition(r == 0)
        var t = ""
        for i in 0..<whisper_full_n_segments(ctx) { t += String(cString: whisper_full_get_segment_text(ctx, i)) }
        return t
    }
}

let samples = readWav(wavPath)

// The GPU is shared with other benchmark jobs. --lock PATH takes the same
// flock(2) lock that `/usr/bin/lockf PATH cmd` takes, but only around the timed
// sections, so an --idle sleep does not hold everyone else up.
let lockFd: Int32 = opts["lock"].map { open($0, O_RDWR | O_CREAT, 0o644) } ?? -1
var lockWaitMs = 0.0
func lockGPU() { if lockFd >= 0 { let t = now(); flock(lockFd, LOCK_EX); lockWaitMs += now() - t } }
func unlockGPU() { if lockFd >= 0 { flock(lockFd, LOCK_UN) } }
lockGPU()

// Optional: time a raw sequential read of the model file (page-cache state probe).
var readMs = -1.0
if let rc = opts["readprobe"], rc == "1" {
    let t = now()
    let fd = open(model, O_RDONLY)
    var buf = [UInt8](repeating: 0, count: 8 << 20)
    while read(fd, &buf, buf.count) > 0 {}
    close(fd)
    readMs = now() - t
}

let t0 = now()
var cp = whisper_context_default_params()
cp.use_gpu = gpu
cp.flash_attn = flash
guard let ctx = whisper_init_from_file_with_params(model, cp) else { fatalError("init failed") }
let initMs = now() - t0

var warmMs = 0.0
let tw = now()
switch warm {
case "none": break
case "silence":  // 1 s of zeros: whisper pads to 30 s, so the encoder runs in full
    _ = full(ctx, [Float](repeating: 0, count: 16000))
case "encode":  // encoder + a single decoder step, no sampling loop
    let z = [Float](repeating: 0, count: 16000)
    _ = z.withUnsafeBufferPointer { whisper_pcm_to_mel(ctx, $0.baseAddress, Int32($0.count), threads) }
    _ = whisper_encode(ctx, 0, threads)
    var toks: [whisper_token] = [whisper_token_sot(ctx)]
    _ = whisper_decode(ctx, &toks, 1, 0, threads)
case "clip":  // the real clip itself, as an upper bound on what warming can buy
    _ = full(ctx, samples)
default: fatalError("bad --warm")
}
if warm != "none" { warmMs = now() - tw }

if idle > 0 { unlockGPU(); Thread.sleep(forTimeInterval: idle); lockGPU() }

var runMs: [Double] = []
var text = ""
for _ in 0..<runs {
    let t = now()
    text = full(ctx, samples)
    runMs.append(now() - t)
}

// --idleseq 5,60,200: after the runs above, idle for each duration in turn in
// the SAME process and time three runs after each. Separates "how long was the
// model untouched" from process start-up effects. The lock wait is recorded on
// its own because it adds to the real idle time.
var idleSeq: [[String: Any]] = []
if let seq = opts["idleseq"] {
    for d in seq.split(separator: ",").compactMap({ Double($0) }) {
        unlockGPU()
        let t0 = now()
        Thread.sleep(forTimeInterval: d)
        lockGPU()
        let actualIdle = (now() - t0) / 1000
        var r: [Double] = []
        for _ in 0..<3 { let t = now(); text = full(ctx, samples); r.append(now() - t) }
        idleSeq.append(["idle_s": d, "actual_idle_s": actualIdle, "run_ms": r])
    }
}

var rss = mach_task_basic_info()
var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
_ = withUnsafeMutablePointer(to: &rss) {
    $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
    }
}

unlockGPU()
let tf = now()
whisper_free(ctx)
let freeMs = now() - tf

let out: [String: Any] = [
    "model": (model as NSString).lastPathComponent, "gpu": gpu, "flash": flash, "warm": warm,
    "read_ms": readMs, "init_ms": initMs, "warm_ms": warmMs, "run_ms": runMs, "free_ms": freeMs,
    "lock_wait_ms": lockWaitMs, "idle_seq": idleSeq, "rss_mb": Double(rss.resident_size) / 1048576.0, "threads": Int(threads), "text": text,
]
print(String(data: try! JSONSerialization.data(withJSONObject: out, options: [.sortedKeys]), encoding: .utf8)!)
