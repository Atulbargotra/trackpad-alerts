// buzz: plays one short haptic pattern on the trackpad's motor, then exits.
//
//   buzz done         two crisp taps, rising: a task finished
//   buzz long         one long buzz: a task ran a long time, look back
//   buzz busy         a soft tick: still working
//   buzz pass         three rising taps: a test or build passed
//   buzz approval     three insistent buzzes: the agent needs you
//   buzz error        one long low rumble: something failed
//   buzz morse 127    the digits in Morse: short for dots, long for dashes
//   buzz tap          a single tap
//
// Uses the same private MultitouchSupport calls as nospeaker (https://github.com/os6/nospeaker).
// Needs a Force Touch trackpad (MacBook, or Magic Trackpad 2 or newer).

import Foundation

let mt = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
func sym<T>(_ name: String, _: T.Type) -> T? {
    guard let mt, let p = dlsym(mt, name) else { return nil }
    return unsafeBitCast(p, to: T.self)
}

typealias CreateList = @convention(c) () -> Unmanaged<CFArray>?
typealias GetID = @convention(c) (UnsafeMutableRawPointer, UnsafeMutablePointer<UInt64>) -> Int32
typealias IsBuiltIn = @convention(c) (UnsafeMutableRawPointer) -> Bool
typealias ActuatorCreate = @convention(c) (UInt64) -> Unmanaged<CFTypeRef>?
typealias ActuatorOpen = @convention(c) (CFTypeRef) -> Int32
typealias ActuatorClose = @convention(c) (CFTypeRef) -> Int32
typealias ActuationCreate = @convention(c) (CFDictionary, Int32) -> UnsafeMutableRawPointer?
typealias ActuationPlay = @convention(c) (UnsafeMutableRawPointer, UnsafeMutableRawPointer, UInt32, Float, Float) -> Int32

let createList = sym("MTDeviceCreateList", CreateList.self)
let getID = sym("MTDeviceGetDeviceID", GetID.self)
let isBuiltIn = sym("MTDeviceIsBuiltIn", IsBuiltIn.self)
let actuatorCreate = sym("MTActuatorCreateFromDeviceID", ActuatorCreate.self)
let actuatorOpen = sym("MTActuatorOpen", ActuatorOpen.self)
let actuatorClose = sym("MTActuatorClose", ActuatorClose.self)
let actuationCreate = sym("MTActuationCreateFromDictionary", ActuationCreate.self)
let actuationPlay = sym("MTActuationActuate", ActuationPlay.self)

// Kept alive for the whole run: the device list and the open motor.
var deviceList: CFArray?
var motorRef: CFTypeRef?
var motorPointer: UnsafeMutableRawPointer?

/// Opens the built-in trackpad's motor first, else any other Force Touch trackpad's.
func openMotor() -> Bool {
    guard let createList, let getID, let actuatorCreate, let actuatorOpen else { return false }
    guard let list = createList()?.takeRetainedValue(), CFArrayGetCount(list) > 0 else { return false }
    deviceList = list
    var ids: [(id: UInt64, builtIn: Bool)] = []
    for i in 0..<CFArrayGetCount(list) {
        guard let raw = CFArrayGetValueAtIndex(list, i) else { continue }
        let dev = UnsafeMutableRawPointer(mutating: raw)
        var id: UInt64 = 0
        if getID(dev, &id) == 0 { ids.append((id, isBuiltIn?(dev) ?? false)) }
    }
    for d in ids.sorted(by: { $0.builtIn && !$1.builtIn }) {
        if let ref = actuatorCreate(d.id)?.takeRetainedValue(), actuatorOpen(ref) == 0 {
            motorRef = ref
            motorPointer = Unmanaged.passUnretained(ref as AnyObject).toOpaque()
            return true
        }
    }
    return false
}

/// One tone for `ms` at `level` (0...1). Returns straight away: the motor plays it for `ms`.
func pulse(hz: Double, ms: Double, level: Float) {
    guard let motorPointer, let actuationCreate, let actuationPlay else { return }
    let shape: [String: Any] = [
        "BaseWaveform": ["Type": "Gaussian", "Amplitude": 0.0, "DurationMS": ms],
        "Tones": [["Type": "Sine", "Amplitude": 1.0, "DurationMS": ms, "DelayMS": 0.0, "FrequencykHz": hz / 1000]],
    ]
    guard let act = actuationCreate(shape as CFDictionary, 0) else { return }
    _ = actuationPlay(act, motorPointer, 0, min(1, max(0, level)), 0)
    Unmanaged<AnyObject>.fromOpaque(act).release()
}

/// One pulse, then waits until it has finished.
func tap(hz: Double, ms: Double, level: Float) {
    pulse(hz: hz, ms: ms, level: level)
    gap(ms)
}

func gap(_ ms: Double) { usleep(useconds_t(ms * 1000)) }

func fail(_ message: String, code: Int32) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(code)
}

/// International Morse for one digit.
func morseCode(_ digit: Character) -> String? {
    ["0": "-----", "1": ".----", "2": "..---", "3": "...--", "4": "....-", "5": ".....",
     "6": "-....", "7": "--...", "8": "---..", "9": "----."][digit]
}

/// Each digit in Morse: a dot is a short pulse, a dash a long one. A dot-length gap follows every symbol, and
/// three dot-lengths separate digits.
func sendMorse(_ digits: String) {
    let dot = 70.0
    for (i, digit) in digits.enumerated() {
        if i > 0 { gap(2 * dot) }
        for symbol in morseCode(digit) ?? "" {
            pulse(hz: 200, ms: symbol == "." ? dot : 3 * dot, level: 1)
            gap(dot)
        }
    }
}

let args = Array(CommandLine.arguments.dropFirst())
let pattern = args.first ?? "tap"
let known = ["done", "long", "busy", "pass", "approval", "error", "morse", "tap"]
guard known.contains(pattern) else {
    fail("buzz: unknown pattern \"\(pattern)\". Use one of: \(known.joined(separator: ", "))", code: 64)
}
if pattern == "morse" {
    guard args.count == 2, !args[1].isEmpty, args[1].allSatisfy({ morseCode($0) != nil }) else {
        fail("buzz: morse needs digits, like: buzz morse 127", code: 64)
    }
}
guard openMotor() else {
    fail("buzz: no Force Touch trackpad found, or its haptic motor could not be opened.", code: 1)
}

switch pattern {
case "done":
    tap(hz: 180, ms: 22, level: 0.8)
    gap(110)
    tap(hz: 260, ms: 30, level: 1)
case "long":
    tap(hz: 120, ms: 1200, level: 0.9)
case "busy":
    tap(hz: 240, ms: 15, level: 0.3)
case "pass":
    tap(hz: 200, ms: 20, level: 0.8)
    gap(60)
    tap(hz: 260, ms: 20, level: 0.9)
    gap(60)
    tap(hz: 330, ms: 30, level: 1)
case "approval":
    for _ in 0..<3 {
        tap(hz: 150, ms: 70, level: 1)
        gap(90)
    }
case "error":
    tap(hz: 90, ms: 350, level: 1)
case "morse":
    sendMorse(args[1])
default:
    tap(hz: 200, ms: 20, level: 1)
}

// Let the last actuation finish before the process exits.
gap(150)
if let motorRef { _ = actuatorClose?(motorRef) }
