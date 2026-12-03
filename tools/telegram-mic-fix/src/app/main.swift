// Telegram Mic Fix
//
// Makes Telegram for Mac record voice messages at the right speed from microphones that can't run
// at 48 kHz, like the JOUNIVO USB mic (44.1 kHz only).
//
// The bug: Telegram records from the system's default input. If that mic offers 48 kHz it uses it;
// otherwise it records at the mic's own rate, but its encoder always assumes 48 kHz (it only
// converts 16 and 24 kHz itself). 44.1 kHz audio therefore plays 9% fast and 1.5 semitones high.
// Source: github.com/TelegramMessenger/telegram-macos, packages/TelegramMedia/Sources/AudioRecorder.swift
//
// What this app does, and nothing else:
//  1. While Telegram is the active app and the default input is a mic Telegram would get wrong,
//     it switches the default input to "Telegram Mic Fix", a 48 kHz virtual mic from the bundled
//     driver. As soon as another app becomes active, it switches back.
//  2. While something records from "Telegram Mic Fix", it plays your real mic into it, converted
//     to 48 kHz. When the recording stops, it closes your mic.
// Turned off (menu bar → Turn Off), it does neither.
//
// In Vibe Toolkit it has no menu bar icon of its own: the Vibe Toolkit menu (a Hammerspoon hub)
// shows it and controls it through distributed notifications (see "Vibe Toolkit" below). Without
// the hub, it shows its own tuning fork icon.

import AppKit
import AVFoundation
import AudioToolbox
import CoreAudio
import Synchronization

// MARK: - Settings

let appID = Bundle.main.bundleIdentifier ?? "local.telegram-mic-fix"
let appVersion = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "dev"
let fixUID = "TelegramMicFix_UID"     // the 48 kHz virtual mic Telegram records from
let feedUID = "TelegramMicFix_2_UID"  // its hidden twin: whatever is played into it comes out of the mic
let telegramIDs: Set<String> = ["ru.keepcoder.Telegram"]

/// Apps that may be recording from your mic when the input switches (bundle ID prefixes). Wispr
/// Flow keeps the mic open all the time, and System Settings → Sound keeps it open for its input
/// level meter for as long as that page is open (even in the background). Anything else recording
/// from it, like a call in Zoom, Meet or Teams, stops the switch so that app's audio is never
/// touched. To add an app:
///   defaults write local.telegram-mic-fix extraIgnoredRecorders -array com.example.app
func ignoredRecorders() -> [String] {
    ["com.electron.wispr-flow", "com.apple.Sound-Settings.extension", "com.apple.systempreferences", appID]
        + Array(telegramIDs)
        + (UserDefaults.standard.stringArray(forKey: "extraIgnoredRecorders") ?? [])
}

// MARK: - Log (~/Library/Logs/Telegram Mic Fix.log, kept under ~1 MB)

let logURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Logs/Telegram Mic Fix.log")
let logStamp: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
    return f
}()

func log(_ message: String) {
    let line = Data("\(logStamp.string(from: Date())) \(message)\n".utf8)
    let fm = FileManager.default
    if let size = (try? fm.attributesOfItem(atPath: logURL.path))?[.size] as? Int, size > 512_000 {
        let old = logURL.deletingLastPathComponent().appendingPathComponent("Telegram Mic Fix.old.log")
        try? fm.removeItem(at: old)
        try? fm.moveItem(at: logURL, to: old)
    }
    if let h = try? FileHandle(forWritingTo: logURL) {
        h.seekToEndOfFile()
        h.write(line)
        try? h.close()
    } else {
        try? fm.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? line.write(to: logURL)
    }
}

func khz(_ rate: Float64) -> String {
    rate.truncatingRemainder(dividingBy: 1000) == 0 ? "\(Int(rate / 1000)) kHz" : String(format: "%.1f kHz", rate / 1000)
}

// MARK: - Core Audio helpers

enum CA {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func addr(_ s: AudioObjectPropertySelector,
                     _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func get<T>(_ id: AudioObjectID, _ s: AudioObjectPropertySelector,
                       _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, initial: T) -> T? {
        var a = addr(s, scope)
        var v = initial
        var size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(id, &a, 0, nil, &size, &v) == noErr ? v : nil
    }

    static func array<T>(_ id: AudioObjectID, _ s: AudioObjectPropertySelector,
                         _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, zero: T) -> [T] {
        var a = addr(s, scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &a, 0, nil, &size) == noErr, size > 0 else { return [] }
        var v = [T](repeating: zero, count: Int(size) / MemoryLayout<T>.stride)
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, &v) == noErr else { return [] }
        return Array(v.prefix(Int(size) / MemoryLayout<T>.stride))
    }

    static func string(_ id: AudioObjectID, _ s: AudioObjectPropertySelector) -> String? {
        var a = addr(s)
        var v: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, &v) == noErr, let r = v else { return nil }
        return r.takeRetainedValue() as String
    }

    static func device(uid: String) -> AudioDeviceID? {
        var a = addr(kAudioHardwarePropertyTranslateUIDToDevice)
        var cf = uid as CFString
        var d = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let st = AudioObjectGetPropertyData(system, &a, UInt32(MemoryLayout<CFString>.size), &cf, &size, &d)
        return st == noErr && d != kAudioObjectUnknown ? d : nil
    }

    static func uid(_ d: AudioDeviceID) -> String? { string(d, kAudioDevicePropertyDeviceUID) }
    static func name(_ d: AudioDeviceID) -> String { string(d, kAudioObjectPropertyName) ?? "audio device \(d)" }
    static var devices: [AudioDeviceID] { array(system, kAudioHardwarePropertyDevices, zero: AudioDeviceID(0)) }
    static var inputDevices: [AudioDeviceID] { devices.filter(hasInput) }
    static var defaultInput: AudioDeviceID {
        Self.get(system, kAudioHardwarePropertyDefaultInputDevice, initial: AudioDeviceID(0)) ?? 0
    }

    @discardableResult
    static func setDefaultInput(_ d: AudioDeviceID) -> OSStatus {
        var a = addr(kAudioHardwarePropertyDefaultInputDevice)
        var v = d
        return AudioObjectSetPropertyData(system, &a, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &v)
    }

    static func hasInput(_ d: AudioDeviceID) -> Bool {
        var a = addr(kAudioDevicePropertyStreamConfiguration, kAudioObjectPropertyScopeInput)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(d, &a, 0, nil, &size) == noErr, size > 0 else { return false }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: 16)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(d, &a, 0, nil, &size, raw) == noErr else { return false }
        let list = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return list.contains { $0.mNumberChannels > 0 }
    }

    static func rates(_ d: AudioDeviceID) -> [AudioValueRange] {
        array(d, kAudioDevicePropertyAvailableNominalSampleRates, zero: AudioValueRange())
    }

    static func nominalRate(_ d: AudioDeviceID) -> Float64 {
        get(d, kAudioDevicePropertyNominalSampleRate, initial: Float64(0)) ?? 0
    }

    static func isAlive(_ d: AudioDeviceID) -> Bool {
        (get(d, kAudioDevicePropertyDeviceIsAlive, initial: UInt32(0)) ?? 0) != 0
    }

    static func isRunningSomewhere(_ d: AudioDeviceID) -> Bool {
        (get(d, kAudioDevicePropertyDeviceIsRunningSomewhere, initial: UInt32(0)) ?? 0) != 0
    }

    static func isBuiltIn(_ d: AudioDeviceID) -> Bool {
        get(d, kAudioDevicePropertyTransportType, initial: UInt32(0)) == kAudioDeviceTransportTypeBuiltIn
    }

    /// The rate Telegram for Mac records at on this device: the first available rate whose
    /// minimum is 48000, otherwise the first one listed (AudioRecorder.swift, Telegram 13.2).
    static func telegramRate(_ d: AudioDeviceID) -> Float64? {
        let table = rates(d)
        guard let first = table.first else { return nil }
        return (table.first { $0.mMinimum == 48000 } ?? first).mMaximum
    }

    /// Telegram encodes at 48 kHz and converts only 16 and 24 kHz; any other rate plays at the wrong speed.
    static func telegramGetsWrong(_ d: AudioDeviceID) -> Bool {
        guard let r = telegramRate(d) else { return false }
        return ![48000, 16000, 24000].contains(r)
    }

    struct Recorder { let pid: pid_t; let bundle: String }

    /// Processes currently recording from this device.
    static func recorders(on d: AudioDeviceID) -> [Recorder] {
        array(system, kAudioHardwarePropertyProcessObjectList, zero: AudioObjectID(0)).compactMap { p in
            guard (get(p, kAudioProcessPropertyIsRunningInput, initial: UInt32(0)) ?? 0) != 0,
                  array(p, kAudioProcessPropertyDevices, kAudioObjectPropertyScopeInput, zero: AudioObjectID(0)).contains(d)
            else { return nil }
            return Recorder(pid: get(p, kAudioProcessPropertyPID, initial: pid_t(0)) ?? 0,
                            bundle: string(p, kAudioProcessPropertyBundleID) ?? "")
        }
    }

    /// Where the input goes when the mic we switched away from is gone: the built-in mic, else any mic.
    static func fallbackInput(excluding skip: AudioDeviceID?) -> AudioDeviceID? {
        let mics = inputDevices.filter { $0 != skip }
        return mics.first(where: isBuiltIn) ?? mics.first
    }

    @discardableResult
    static func listen(_ id: AudioObjectID, _ s: AudioObjectPropertySelector,
                       _ handler: @escaping () -> Void) -> AudioObjectPropertyListenerBlock? {
        var a = addr(s)
        let block: AudioObjectPropertyListenerBlock = { _, _ in handler() }
        return AudioObjectAddPropertyListenerBlock(id, &a, DispatchQueue.main, block) == noErr ? block : nil
    }

    static func unlisten(_ id: AudioObjectID, _ s: AudioObjectPropertySelector, _ block: @escaping AudioObjectPropertyListenerBlock) {
        var a = addr(s)
        AudioObjectRemovePropertyListenerBlock(id, &a, DispatchQueue.main, block)
    }
}

func appNames(_ recorders: [CA.Recorder]) -> String {
    let names = recorders.map { r in
        NSRunningApplication(processIdentifier: r.pid)?.localizedName ?? (r.bundle.isEmpty ? "process \(r.pid)" : r.bundle)
    }
    return Array(Set(names)).sorted().joined(separator: ", ")
}

// MARK: - Audio units

func makeHAL() -> AudioUnit? {
    var desc = AudioComponentDescription(componentType: kAudioUnitType_Output,
                                         componentSubType: kAudioUnitSubType_HALOutput,
                                         componentManufacturer: kAudioUnitManufacturer_Apple,
                                         componentFlags: 0, componentFlagsMask: 0)
    guard let comp = AudioComponentFindNext(nil, &desc) else { return nil }
    var unit: AudioUnit?
    return AudioComponentInstanceNew(comp, &unit) == noErr ? unit : nil
}

func setProp<T>(_ u: AudioUnit, _ p: AudioUnitPropertyID, _ scope: AudioUnitScope,
                _ element: AudioUnitElement, _ value: T) -> OSStatus {
    var v = value
    return AudioUnitSetProperty(u, p, scope, element, &v, UInt32(MemoryLayout<T>.size))
}

func monoFormat(_ rate: Float64, int16: Bool = false) -> AudioStreamBasicDescription {
    int16
        ? AudioStreamBasicDescription(mSampleRate: rate, mFormatID: kAudioFormatLinearPCM,
                                      mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
                                      mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2,
                                      mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0)
        : AudioStreamBasicDescription(mSampleRate: rate, mFormatID: kAudioFormatLinearPCM,
                                      mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
                                      mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4,
                                      mChannelsPerFrame: 1, mBitsPerChannel: 32, mReserved: 0)
}

func check(_ status: OSStatus, _ what: String) -> Bool {
    if status != noErr { log("error: \(what) failed (\(status))") }
    return status == noErr
}

func dispose(_ u: AudioUnit?) {
    guard let u else { return }
    AudioOutputUnitStop(u)
    AudioUnitUninitialize(u)
    AudioComponentInstanceDispose(u)
}

/// Single-producer, single-consumer sample FIFO between the mic thread and the feed thread.
final class Ring {
    private let mask: Int
    private let buf: UnsafeMutablePointer<Float>
    private let head = Atomic<Int>(0)  // frames written (mic side)
    private let tail = Atomic<Int>(0)  // frames read (feed side)
    private var primed = false         // feed side only

    init(capacityPow2 n: Int) {
        mask = n - 1
        buf = .allocate(capacity: n)
        buf.initialize(repeating: 0, count: n)
    }

    /// Only while neither side is running.
    func reset() {
        head.store(0, ordering: .sequentiallyConsistent)
        tail.store(0, ordering: .sequentiallyConsistent)
        primed = false
    }

    func write(_ src: UnsafePointer<Float>, _ n: Int) {
        let h = head.load(ordering: .relaxed)
        guard h + n - tail.load(ordering: .acquiring) <= mask + 1 else { return }  // feed stalled: drop
        for k in 0..<n { buf[(h + k) & mask] = src[k] }
        head.store(h + n, ordering: .releasing)
    }

    /// `prime`: frames to collect before playing (absorbs jitter and clock drift).
    /// `maxFill`: if the mic's clock runs ahead and more than this piles up, skip back to `prime`.
    func read(into dst: UnsafeMutablePointer<Float>, _ n: Int, prime: Int, maxFill: Int) {
        var t = tail.load(ordering: .relaxed)
        let h = head.load(ordering: .acquiring)
        if !primed {
            guard h - t >= prime else { dst.update(repeating: 0, count: n); return }
            primed = true
        }
        if h - t > maxFill { t = h - prime }
        let take = min(h - t, n)
        for k in 0..<take { dst[k] = buf[(t + k) & mask] }
        if take < n {  // ran dry: pad with silence and refill before resuming
            (dst + take).update(repeating: 0, count: n - take)
            primed = false
        }
        tail.store(t + take, ordering: .releasing)
    }
}

/// Plays a real mic into the hidden feed device, converting it to the feed's 48 kHz. The audio
/// unit can't change the sample rate on input, so the mic is read at its own rate; the output
/// side does the conversion.
final class Bridge {
    private(set) var running = false
    private(set) var source: AudioDeviceID = 0
    private(set) var sourceName = ""
    private(set) var sourceRate: Float64 = 0
    private(set) var since = Date()
    fileprivate var micUnit: AudioUnit?
    private var feedUnit: AudioUnit?
    fileprivate let ring = Ring(capacityPow2: 1 << 16)
    fileprivate let scratch = UnsafeMutablePointer<Float>.allocate(capacity: 16384)
    fileprivate var prime = 0
    fileprivate var maxFill = 0

    func start(source src: AudioDeviceID, feed: AudioDeviceID) -> Bool {
        stop()
        let rate = CA.nominalRate(src)
        guard rate > 0 else { log("error: can't read \(CA.name(src))'s sample rate"); return false }
        ring.reset()
        prime = Int(rate * 0.035)
        maxFill = Int(rate * 0.25)
        let me = Unmanaged.passUnretained(self).toOpaque()

        guard let mic = makeHAL() else { log("error: no audio unit"); return false }
        guard check(setProp(mic, kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Input, 1, UInt32(1)), "enable mic input"),
              check(setProp(mic, kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Output, 0, UInt32(0)), "disable mic output"),
              check(setProp(mic, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, src), "select mic"),
              check(setProp(mic, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 1, monoFormat(rate)), "mic format"),
              check(setProp(mic, kAudioOutputUnitProperty_SetInputCallback, kAudioUnitScope_Global, 0,
                            AURenderCallbackStruct(inputProc: micInput, inputProcRefCon: me)), "mic callback"),
              check(AudioUnitInitialize(mic), "open mic")
        else { dispose(mic); return false }

        guard let out = makeHAL() else { dispose(mic); return false }
        guard check(setProp(out, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, feed), "select feed"),
              check(setProp(out, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, monoFormat(rate)), "feed format"),
              check(setProp(out, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0,
                            AURenderCallbackStruct(inputProc: feedRender, inputProcRefCon: me)), "feed callback"),
              check(AudioUnitInitialize(out), "open feed")
        else { dispose(mic); dispose(out); return false }

        micUnit = mic
        feedUnit = out
        guard check(AudioOutputUnitStart(out), "start feed"), check(AudioOutputUnitStart(mic), "start mic") else {
            stop()
            return false
        }
        running = true
        source = src
        sourceName = CA.name(src)
        sourceRate = rate
        since = Date()
        return true
    }

    func stop() {
        dispose(micUnit)
        dispose(feedUnit)
        micUnit = nil
        feedUnit = nil
        running = false
    }
}

private let micInput: AURenderCallback = { refCon, flags, time, bus, frames, _ in
    let b = Unmanaged<Bridge>.fromOpaque(refCon).takeUnretainedValue()
    guard let unit = b.micUnit, frames <= 16384 else { return noErr }
    var list = AudioBufferList(mNumberBuffers: 1,
                               mBuffers: AudioBuffer(mNumberChannels: 1, mDataByteSize: frames * 4,
                                                     mData: UnsafeMutableRawPointer(b.scratch)))
    let st = AudioUnitRender(unit, flags, time, bus, frames, &list)
    if st == noErr { b.ring.write(b.scratch, Int(frames)) }
    return st
}

private let feedRender: AURenderCallback = { refCon, _, _, _, frames, ioData in
    let b = Unmanaged<Bridge>.fromOpaque(refCon).takeUnretainedValue()
    guard let ioData, let p = UnsafeMutableAudioBufferListPointer(ioData).first?.mData?
        .assumingMemoryBound(to: Float.self) else { return noErr }
    b.ring.read(into: p, Int(frames), prime: b.prime, maxFill: b.maxFill)
    return noErr
}

// MARK: - The app

@MainActor
final class Controller: NSObject, NSMenuDelegate {
    let defaults = UserDefaults.standard
    let bridge = Bridge()
    var statusItem: NSStatusItem?
    var fix: AudioDeviceID?
    var feed: AudioDeviceID?
    var fixListener: AudioObjectPropertyListenerBlock?
    var note = ""  // why the last switch didn't happen, shown in the menu
    var replacedBy: AudioDeviceID = 0  // the mic that last took over from Telegram Mic Fix without us (logged once)
    var pendingStop: DispatchWorkItem?
    /// Telegram often stops and restarts its recorder within a fraction of a second (e.g. a tap on
    /// the mic button), so the mic stays open this long after recording stops. A restart within it
    /// starts with no gap, instead of the ~0.15 s it takes to open the mic.
    let linger: TimeInterval = 2

    var enabled: Bool {
        get { defaults.object(forKey: "enabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "enabled") }
    }
    /// We switched the default input to Telegram Mic Fix and still have to switch it back.
    var switched: Bool {
        get { defaults.bool(forKey: "switched") }
        set { defaults.set(newValue, forKey: "switched") }
    }
    /// The real mic we switched away from; it's what gets played into Telegram Mic Fix.
    var sourceUID: String? {
        get { defaults.string(forKey: "sourceUID") }
        set { defaults.set(newValue, forKey: "sourceUID") }
    }
    var micAllowed: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }

    func start() {
        log("Telegram Mic Fix \(appVersion) started (\(enabled ? "on" : "off"))")
        // Sized to the icon, like other apps' menu bar icons (a fixed square adds extra padding).
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.menu = NSMenu()
        item.menu?.delegate = self
        statusItem = item
        listenToVibeToolkit()

        findDevices()
        CA.listen(CA.system, kAudioHardwarePropertyDevices) { [weak self] in MainActor.assumeIsolated { self?.devicesChanged() } }
        // The input also changes without an app switch: macOS hands it to AirPods when you put them
        // in and takes it back when you take them out. Check again every time.
        CA.listen(CA.system, kAudioHardwarePropertyDefaultInputDevice) { [weak self] in MainActor.assumeIsolated { self?.evaluate() } }
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            let front = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { self?.evaluate(front: front) }
        }
        ws.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.evaluate() }
        }
        ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.evaluate()
                self?.refreshBridge()
            }
        }
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                Task { @MainActor in
                    log("microphone access \(granted ? "allowed" : "denied")")
                    self.evaluate()
                    self.refreshBridge()
                }
            }
        } else if !micAllowed {
            log("no microphone access: allow it in System Settings → Privacy & Security → Microphone")
        }
        evaluate()  // also undoes a switch left behind if the app was killed
        refreshBridge()
        publish(force: true)  // a hub that's running answers, and the icon hides
    }

    func shutdown(_ why: String) {
        if bridge.running { bridge.stop() }
        if switched, let f = fix, CA.defaultInput == f { restoreInput(because: why) }
        log("Telegram Mic Fix stopped (\(why))")
    }

    func findDevices() {
        let newFix = CA.device(uid: fixUID)
        feed = CA.device(uid: feedUID)
        guard newFix != fix else { return }
        if let old = fix, let l = fixListener { CA.unlisten(old, kAudioDevicePropertyDeviceIsRunningSomewhere, l) }
        fixListener = nil
        if bridge.running { bridge.stop(); log("audio devices were reset; mic closed") }
        fix = newFix
        if let f = newFix {
            fixListener = CA.listen(f, kAudioDevicePropertyDeviceIsRunningSomewhere) { [weak self] in
                MainActor.assumeIsolated { self?.refreshBridge() }
            }
            log("found the Telegram Mic Fix device\(feed == nil ? ", but not its feed" : "")")
        } else {
            log("the Telegram Mic Fix device is missing: its driver isn't loaded")
        }
    }

    func devicesChanged() {
        findDevices()
        if bridge.running, !CA.isAlive(bridge.source) {
            log("\(bridge.sourceName) disconnected")
            bridge.stop()
        }
        evaluate()
        refreshBridge()
    }

    /// Switch the input to Telegram Mic Fix while Telegram is active; switch it back otherwise.
    func evaluate(front given: NSRunningApplication? = nil) {
        defer { updateIcon() }
        let front = given ?? NSWorkspace.shared.frontmostApplication
        if front?.bundleIdentifier == appID { return }  // our own menu or dialog: change nothing
        let inTelegram = telegramIDs.contains(front?.bundleIdentifier ?? "")
        let current = CA.defaultInput

        if let f = fix, current == f {
            guard switched else { return }  // you picked Telegram Mic Fix yourself: leave it alone
            let cameBack = replacedBy != 0
            replacedBy = 0
            let sourceGone = sourceUID.flatMap { CA.device(uid: $0) } == nil
            if !enabled { restoreInput(because: "turned off") }
            else if sourceGone { restoreInput(because: "mic disconnected") }
            else if !micAllowed { restoreInput(because: "no microphone access") }
            else if !inTelegram { restoreInput(because: cameBack ? "macOS made it the input again outside Telegram" : "left Telegram") }
            return
        }
        // The input moved off Telegram Mic Fix without us: usually macOS handing it to AirPods you
        // just put in. Telegram Mic Fix is still macOS's saved choice underneath, and macOS returns
        // to it when the AirPods come out. So stay `switched`: if that happens outside Telegram, the
        // branch above switches your mic back instead of leaving Telegram Mic Fix as everyone's input.
        if switched, current != replacedBy {
            replacedBy = current
            log("the input is now \(CA.name(current)), changed by macOS or by hand while Telegram Mic Fix was switched in")
        }

        // Why the last switch didn't happen only matters while Telegram is in front: an old reason
        // would contradict the mic you're using now.
        if !inTelegram { note = "" }
        guard enabled, inTelegram, let f = fix else { return }
        let name = CA.name(current)
        guard CA.hasInput(current), CA.telegramGetsWrong(current) else {
            leaveInput("\(name) works with Telegram as it is")
            return
        }
        guard micAllowed else { leaveInput("Needs microphone access"); return }
        guard feed != nil else { leaveInput("Its audio driver is incomplete: reinstall it with vibe-toolkit"); return }
        let ignore = ignoredRecorders()
        let busy = CA.recorders(on: current).filter { r in !ignore.contains { r.bundle.hasPrefix($0) } }
        if !busy.isEmpty {
            leaveInput("Not switching: \(appNames(busy)) is using \(name)")
            return
        }
        sourceUID = CA.uid(current)
        switched = true
        replacedBy = 0
        note = ""
        let st = CA.setDefaultInput(f)
        if st == noErr {
            log("Telegram active: input switched from \(name) (\(khz(CA.telegramRate(current) ?? 0))) to Telegram Mic Fix")
        } else {
            switched = false
            log("error: couldn't switch the input to Telegram Mic Fix (\(st))")
        }
    }

    /// Telegram is active but the input stays as it is. Says why in the menu, and in the log when
    /// the reason changes (the input is checked often, so repeating it would flood the log).
    func leaveInput(_ why: String) {
        if why != note { log("Telegram active, input left alone: \(why)") }
        note = why
    }

    func restoreInput(because why: String) {
        switched = false
        replacedBy = 0
        guard let back = sourceUID.flatMap({ CA.device(uid: $0) }) ?? CA.fallbackInput(excluding: fix) else {
            log("error: no mic to switch back to (\(why))")
            return
        }
        let st = CA.setDefaultInput(back)
        log("input switched back to \(CA.name(back)) (\(why))\(st == noErr ? "" : ", FAILED (\(st))")")
    }

    /// Run the bridge exactly while something records from Telegram Mic Fix.
    func refreshBridge() {
        defer { updateIcon() }
        guard let f = fix else { return }
        let wanted = enabled && CA.isRunningSomewhere(f)
        if wanted {
            pendingStop?.cancel()
            pendingStop = nil
        }
        if wanted && !bridge.running {
            let who = appNames(CA.recorders(on: f))
            guard let feed else { log("error: \(who) is recording, but the feed device is missing"); return }
            guard micAllowed else { log("error: \(who) is recording, but there's no microphone access"); return }
            guard let src = bridgeSource() else { log("error: \(who) is recording, but no mic was found"); return }
            let t0 = Date()
            if bridge.start(source: src, feed: feed) {
                let ms = Int(Date().timeIntervalSince(t0) * 1000)
                log("\(who.isEmpty ? "an app" : who) started recording: passing \(bridge.sourceName) through, \(khz(bridge.sourceRate)) → 48 kHz (mic opened in \(ms) ms)")
            }
        } else if !wanted && bridge.running && pendingStop == nil {
            if !enabled { closeMic(); return }
            let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.closeMic() } }
            pendingStop = work
            DispatchQueue.main.asyncAfter(deadline: .now() + linger, execute: work)
        }
    }

    func closeMic() {
        defer { updateIcon() }
        pendingStop?.cancel()
        pendingStop = nil
        guard bridge.running else { return }
        if enabled, let f = fix, CA.isRunningSomewhere(f) { return }  // recording again
        let secs = Date().timeIntervalSince(bridge.since)
        bridge.stop()
        log("recording stopped: mic closed (it was open \(String(format: "%.1f", secs)) s)")
    }

    func bridgeSource() -> AudioDeviceID? {
        if let u = sourceUID, let d = CA.device(uid: u), d != fix, CA.isAlive(d) { return d }
        let current = CA.defaultInput
        if current != fix, CA.hasInput(current) { return current }
        return CA.inputDevices.first { $0 != fix && CA.telegramGetsWrong($0) } ?? CA.fallbackInput(excluding: fix)
    }

    // MARK: Menu bar

    func updateIcon() {
        guard let button = statusItem?.button else { return }
        // A tuning fork: it fixes Telegram's pitch, and it can't be mistaken for the mic icons
        // next to it. Greyed out = off. (While recording, macOS shows its own orange mic indicator.)
        let image = NSImage(systemSymbolName: "tuningfork", accessibilityDescription: "Telegram Mic Fix")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 15, weight: .regular))
        image?.isTemplate = true
        button.image = image
        button.appearsDisabled = !enabled
        button.toolTip = "Telegram Mic Fix: " + (!enabled ? "off" : bridge.running ? "passing your mic to Telegram" : "on")
        publish()
    }

    // MARK: Vibe Toolkit
    //
    // The hub (Hammerspoon) says "local.vibe-toolkit.hub" every 20 s, with the apps it shows in
    // "showing". While that includes us, our own icon is hidden; a minute without it and the icon
    // comes back, so the app never runs unseen. The hub sends "local.telegram-mic-fix.command"
    // (on, off, showLog, allowMic, status), and we post "local.telegram-mic-fix.state" whenever
    // what its menu shows changes.
    static let hubBeat = Notification.Name("local.vibe-toolkit.hub")
    static let command = Notification.Name("local.telegram-mic-fix.command")
    static let state = Notification.Name("local.telegram-mic-fix.state")
    var lastHubBeat: Date?
    var lastPublished: [String: String] = [:]
    var inHub: Bool { lastHubBeat.map { Date().timeIntervalSince($0) < 60 } ?? false }

    func listenToVibeToolkit() {
        let dc = DistributedNotificationCenter.default()
        dc.addObserver(forName: Controller.hubBeat, object: nil, queue: .main) { [weak self] n in
            let showing = (n.userInfo?["showing"] as? String ?? "").split(separator: ",").map(String.init)
            MainActor.assumeIsolated {
                self?.lastHubBeat = showing.contains("telegram-mic-fix") ? Date() : nil
                self?.updateVisibility()
            }
        }
        dc.addObserver(forName: Controller.command, object: nil, queue: .main) { [weak self] n in
            let action = n.userInfo?["action"] as? String ?? ""
            MainActor.assumeIsolated { self?.handle(action) }
        }
        Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateVisibility() }
        }
        updateVisibility()
    }

    func handle(_ action: String) {
        switch action {
        case "on": if !enabled { log("turned on from Vibe Toolkit"); setEnabled(true) }
        case "off": if enabled { log("turned off from Vibe Toolkit"); setEnabled(false) }
        case "showLog": showLog()
        case "allowMic": openMicSettings()
        case "status": break
        default: log("unknown request from Vibe Toolkit: \(action)")
        }
        publish(force: true)
    }

    /// What the hub's menu shows: on/off, the status lines, and whether to offer microphone access.
    func publish(force: Bool = false) {
        let info: [String: String] = [
            // "micAllowed" = "0" only when access is missing *and* needed (the menu then offers it)
            "enabled": enabled ? "1" : "0", "micAllowed": needsMicAccess ? "0" : "1",
            "lines": statusLines().joined(separator: "\n"), "version": appVersion,
        ]
        guard force || info != lastPublished else { return }
        lastPublished = info
        DistributedNotificationCenter.default().postNotificationName(Controller.state, object: nil, userInfo: info, deliverImmediately: true)
    }

    func updateVisibility() {
        guard let item = statusItem else { return }
        let show = !inHub
        if item.isVisible != show {
            item.isVisible = show
            log(show ? "showing the tuning fork icon (Vibe Toolkit's menu isn't showing Telegram Mic Fix)"
                     : "Vibe Toolkit's menu shows Telegram Mic Fix: tuning fork icon hidden")
        }
    }

    /// What its menu says: one line about what it's doing, naming your mic once, and a second
    /// line only when you need to do something. Every case is in NOTES.md ("What its menu says").
    func statusLines() -> [String] {
        guard enabled else { return ["Off: Telegram records straight from your mic"] }
        guard let f = fix else { return ["Its audio driver isn't loaded", "Reinstall it: vibe-toolkit install telegram-mic-fix"] }
        // Recording through the fix (in the 2 s after a recording ends, it's the lines below).
        if bridge.running {
            let who = appNames(CA.recorders(on: f))
            if !who.isEmpty { return ["\(who) is recording \(bridge.sourceName) through the fix"] }
        }
        let current = CA.defaultInput
        // You chose Telegram Mic Fix as the Mac's input yourself (we didn't switch it for Telegram).
        if current == f && !switched {
            return ["Your Mac's input is set to Telegram Mic Fix"] + (micAllowed ? [] : ["Needs microphone access"])
        }
        // Your real mic: the one we switched away from, or the input.
        let mic = (switched && current == f ? sourceUID.flatMap { CA.device(uid: $0) } : nil) ?? current
        guard mic != 0, mic != f, CA.hasInput(mic) else { return ["No microphone connected"] }
        let name = CA.name(mic)
        guard CA.telegramGetsWrong(mic) else { return ["Not needed with \(name)"] }
        let line: String
        if switched && current == f {
            line = "Telegram will record \(name) through the fix"
        } else if note.hasPrefix("Not switching") || note.hasPrefix("Its audio driver") {
            line = note  // Telegram is in front, and this is why the input was left alone
        } else {
            line = "\(name): needs the fix"
        }
        return micAllowed ? [line] : [line, "Needs microphone access"]
    }

    /// Microphone access matters only when the fix has a mic to pass through: not with a mic
    /// Telegram handles itself.
    var needsMicAccess: Bool {
        guard enabled, !micAllowed, let f = fix else { return false }
        let current = CA.defaultInput
        if current == f { return true }
        return current != 0 && CA.hasInput(current) && CA.telegramGetsWrong(current)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func info(_ title: String) {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }
        func action(_ title: String, _ sel: Selector) {
            let item = NSMenuItem(title: title, action: sel, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        info("Telegram Mic Fix")
        statusLines().forEach(info)
        menu.addItem(.separator())
        if needsMicAccess { action("Allow Microphone Access…", #selector(openMicSettings)) }
        action(enabled ? "Turn Off" : "Turn On", #selector(toggle))
        action("Show Log", #selector(showLog))
        menu.addItem(.separator())
        action("Uninstall Telegram Mic Fix…", #selector(uninstall))
        info("Version \(appVersion)")
    }

    @objc func toggle() {
        log(enabled ? "turned off" : "turned on")
        setEnabled(!enabled)
    }

    func setEnabled(_ on: Bool) {
        enabled = on
        note = ""
        evaluate()
        refreshBridge()
    }

    @objc func showLog() {
        if !FileManager.default.fileExists(atPath: logURL.path) { log("log opened") }
        NSWorkspace.shared.open(logURL)
    }

    @objc func openMicSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
    }

    @objc func uninstall() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Uninstall Telegram Mic Fix?"
        alert.informativeText = """
            This removes the app, its audio driver, its settings and its log, and puts your \
            microphone input back. A Terminal window shows each step.

            macOS will ask for your password to remove the driver, and sound cuts out for a second.
            """
        alert.addButton(withTitle: "Uninstall")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        guard let script = Bundle.main.url(forResource: "uninstall", withExtension: "sh") else {
            log("error: uninstall.sh is missing from the app")
            return
        }
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("telegram-mic-fix-uninstall-\(getpid())")
        let command = dir.appendingPathComponent("Uninstall Telegram Mic Fix.command")
        do {
            try? fm.removeItem(at: dir)
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try fm.copyItem(at: script, to: command)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: command.path)
        } catch {
            log("error: couldn't prepare the uninstaller: \(error)")
            return
        }
        log("uninstall requested from the menu")
        NSWorkspace.shared.open([command], withApplicationAt: URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app"),
                                configuration: NSWorkspace.OpenConfiguration())
    }
}

// MARK: - Command line (used by install.sh, uninstall.sh and the self-test)

func cliStatus() {
    let fix = CA.device(uid: fixUID)
    let feed = CA.device(uid: feedUID)
    let current = CA.defaultInput
    let d = UserDefaults.standard
    print("version=\(appVersion)")
    print("driver=\(fix == nil ? "missing" : "loaded")")
    print("feed=\(feed == nil ? "missing" : "found")")
    if let fix {
        print("fixRates=\(CA.rates(fix).map { Int($0.mMinimum) })")
        print("fixRecorders=\(appNames(CA.recorders(on: fix)))")
    }
    print("defaultInput=\(CA.name(current))")
    print("defaultInputNeedsFix=\(CA.telegramGetsWrong(current))")
    print("defaultInputRecorders=\(appNames(CA.recorders(on: current)))")
    print("enabled=\(d.object(forKey: "enabled") as? Bool ?? true)")
    print("switched=\(d.bool(forKey: "switched"))")
    print("sourceUID=\(d.string(forKey: "sourceUID") ?? "")")
}

/// Puts the input back if it's still on Telegram Mic Fix (for uninstall.sh).
func cliRestore() {
    guard let fix = CA.device(uid: fixUID), CA.defaultInput == fix else { print("input: unchanged"); return }
    let d = UserDefaults.standard
    let back = d.string(forKey: "sourceUID").flatMap { CA.device(uid: $0) } ?? CA.fallbackInput(excluding: fix)
    d.set(false, forKey: "switched")
    if let back, CA.setDefaultInput(back) == noErr {
        print("input: switched back to \(CA.name(back))")
    } else {
        print("input: couldn't switch back")
    }
}

/// Records from the current default input exactly the way Telegram 13.2 does, and reports what
/// a test tone sounds like to the person receiving it. Launch it through LaunchServices so it
/// runs with this app's microphone permission:
///   open -n -g -W -a "Telegram Mic Fix" --args --selftest <seconds> <report.txt>
final class Capture {
    let capacity: Int
    let samples: UnsafeMutablePointer<Int16>
    let scratch = UnsafeMutablePointer<Int16>.allocate(capacity: 16384)
    var count = 0
    var unit: AudioUnit?
    init(capacity: Int) { self.capacity = capacity; samples = .allocate(capacity: capacity) }
}

private let captureInput: AURenderCallback = { refCon, flags, time, bus, frames, _ in
    let c = Unmanaged<Capture>.fromOpaque(refCon).takeUnretainedValue()
    guard let unit = c.unit, frames <= 16384 else { return noErr }
    var list = AudioBufferList(mNumberBuffers: 1,
                               mBuffers: AudioBuffer(mNumberChannels: 1, mDataByteSize: frames * 2,
                                                     mData: UnsafeMutableRawPointer(c.scratch)))
    let st = AudioUnitRender(unit, flags, time, bus, frames, &list)
    if st == noErr {
        let n = min(Int(frames), c.capacity - c.count)
        if n > 0 { (c.samples + c.count).update(from: c.scratch, count: n); c.count += n }
    }
    return st
}

func goertzel(_ x: ArraySlice<Float>, _ freq: Double, _ rate: Double) -> Double {
    let c = 2 * cos(2 * Double.pi * freq / rate)
    var s1 = 0.0, s2 = 0.0
    for v in x { let s = Double(v) + c * s1 - s2; s2 = s1; s1 = s }
    return s1 * s1 + s2 * s2 - c * s1 * s2
}

func writeWAV(_ samples: [Int16], rate: Int, to path: String) {
    var d = Data()
    func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
    func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
    let bytes = UInt32(samples.count * 2)
    d.append(contentsOf: Array("RIFF".utf8)); u32(36 + bytes); d.append(contentsOf: Array("WAVEfmt ".utf8))
    u32(16); u16(1); u16(1); u32(UInt32(rate)); u32(UInt32(rate * 2)); u16(2); u16(16)
    d.append(contentsOf: Array("data".utf8)); u32(bytes)
    samples.withUnsafeBytes { d.append(contentsOf: $0) }
    try? d.write(to: URL(fileURLWithPath: path))
}

func selfTest(seconds: Double, report: String) {
    var out: [String] = []
    defer { try? (out.joined(separator: "\n") + "\n").write(toFile: report, atomically: true, encoding: .utf8) }
    out.append("micAccess=\(AVCaptureDevice.authorizationStatus(for: .audio) == .authorized ? "allowed" : "NOT allowed")")
    let dev = CA.defaultInput
    out.append("defaultInput=\(CA.name(dev))")
    let table = CA.rates(dev)
    guard var pick = table.first else { out.append("error=no sample rates"); return }
    for r in table where r.mMinimum == 48000 { pick = r; break }
    out.append("rates=\(table.map { Int($0.mMinimum) }) telegramPicks=\(Int(pick.mMaximum))")
    // Telegram sets the rate with a 16-byte AudioValueRange and gives up if that fails.
    var a = CA.addr(kAudioDevicePropertyNominalSampleRate)
    let st = AudioObjectSetPropertyData(dev, &a, 0, nil, UInt32(MemoryLayout<AudioValueRange>.size), &pick)
    out.append("telegramSetRate=\(st == noErr ? "ok" : "FAILED \(st) (Telegram would record nothing)")")
    guard st == noErr else { return }
    let rate = pick.mMaximum

    let c = Capture(capacity: Int(rate * (seconds + 1)))
    guard let u = makeHAL() else { out.append("error=no audio unit"); return }
    c.unit = u
    let me = Unmanaged.passUnretained(c).toOpaque()
    guard check(setProp(u, kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Input, 1, UInt32(1)), "enable input"),
          check(setProp(u, kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Output, 0, UInt32(0)), "disable output"),
          check(setProp(u, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, dev), "select device"),
          check(setProp(u, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 1, monoFormat(rate, int16: true)), "format"),
          check(setProp(u, kAudioOutputUnitProperty_SetInputCallback, kAudioUnitScope_Global, 0,
                        AURenderCallbackStruct(inputProc: captureInput, inputProcRefCon: me)), "callback"),
          check(AudioUnitInitialize(u), "initialize"),
          check(AudioOutputUnitStart(u), "start")
    else { out.append("error=couldn't start recording (see log)"); dispose(u); return }
    let t0 = Date()
    RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
    dispose(u)
    c.unit = nil
    let n = c.count
    let elapsed = Date().timeIntervalSince(t0)
    out.append(String(format: "captured=%d frames in %.2f s (%.0f per second)", n, elapsed, Double(n) / elapsed))
    guard n > Int(rate) else { out.append("error=too little audio"); return }

    // Telegram's encoder treats these samples as 48 kHz (it only converts 16 and 24 kHz input).
    let pcm = Array(UnsafeBufferPointer(start: c.samples, count: n))
    writeWAV(pcm, rate: 48000, to: report + ".wav")
    let x = pcm.map { Float($0) / 32768 }
    let window = x[(n / 3)..<min(n, n / 3 + 24000)]
    var best = (f: 0.0, p: -1.0)
    for f in stride(from: 300.0, through: 3000.0, by: 4) {
        let p = goertzel(window, f, 48000); if p > best.p { best = (f, p) }
    }
    for f in stride(from: best.f - 4, through: best.f + 4, by: 0.1) {
        let p = goertzel(window, f, 48000); if p > best.p { best = (f, p) }
    }
    out.append(String(format: "toneHz=%.1f", best.f))

    // How long the start of the recording stays silent (real time, at the device's actual rate).
    let hop = Int(rate / 100)
    let rms: [Float] = stride(from: 0, to: n - hop, by: hop).map { i in
        var s: Float = 0
        for k in i..<(i + hop) { s += x[k] * x[k] }
        return (s / Float(hop)).squareRoot()
    }
    let steady = rms[(rms.count / 2)...].sorted()[rms.count / 4]
    let first = rms.firstIndex { $0 >= steady * 0.25 } ?? -1
    out.append(String(format: "steadyLevel=%.1f dBFS", 20 * log10(Double(max(steady, 1e-9)))))
    out.append("silentStartMs=\(first < 0 ? -1 : first * 10)")
}

// MARK: - Entry

let args = CommandLine.arguments
if args.contains("--status") { cliStatus(); exit(0) }
if args.contains("--restore-input") { cliRestore(); exit(0) }
if let i = args.firstIndex(of: "--selftest"), args.count > i + 2, let secs = Double(args[i + 1]) {
    selfTest(seconds: secs, report: args[i + 2])
    exit(0)
}

// One copy at a time (e.g. if the app is also opened from Finder).
if NSRunningApplication.runningApplications(withBundleIdentifier: appID)
    .contains(where: { $0.processIdentifier != getpid() }) {
    exit(0)
}

let controller = MainActor.assumeIsolated { Controller() }

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) { controller.start() }
    func applicationWillTerminate(_ notification: Notification) { controller.shutdown("quit") }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let appDelegate = AppDelegate()
app.delegate = appDelegate

// launchctl, logout and the uninstaller stop the app with a signal: switch the input back first.
var signalSources: [DispatchSourceSignal] = []
for sig in [SIGTERM, SIGINT, SIGHUP] {
    signal(sig, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    source.setEventHandler {
        MainActor.assumeIsolated { controller.shutdown("stopped") }
        exit(0)
    }
    source.resume()
    signalSources.append(source)
}
app.run()
