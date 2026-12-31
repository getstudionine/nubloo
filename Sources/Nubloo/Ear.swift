import AudioToolbox
import CoreAudio
import Foundation
import NublooCore

/// Listens to what the Mac plays while Pulse needs it. The sound itself is not changed, kept or sent anywhere.
/// macOS asks for permission the first time; without it there is only silence.
@MainActor
final class Ear: ObservableObject {
    struct Heard { var levels = [Float](repeating: 0, count: PulseMeter.bands), beat: Float = 0 }
    enum Trouble { case old, failed, silent }
    @Published private(set) var trouble: Trouble?
    @Published private(set) var listening = false
    private var line: AnyObject?, watch: AudioObjectPropertyListenerBlock?, startedAt = Date(), gaveUp = Date.distantPast

    var heard: Heard {
        guard #available(macOS 14.2, *), let l = line as? Line else { return Heard() }
        return l.read().heard
    }

    /// Called every two seconds. Starts and stops the listening, and notices when nothing is heard.
    func want(_ on: Bool) {
        guard #available(macOS 14.2, *) else { if on { set(.old) }; return }
        if on, !listening {
            guard Date().timeIntervalSince(gaveUp) > 10 else { return }
            line = Line()
            if line == nil { gaveUp = Date(); set(.failed) } else { listening = true; startedAt = Date(); set(nil); follow(true) }
        } else if !on, listening {
            line = nil; listening = false; follow(false); set(nil)
        } else if on, let l = line as? Line {
            if l.read().ever { set(nil) } else if Date().timeIntervalSince(startedAt) > 6 { set(.silent) }
        }
    }
    private func set(_ t: Trouble?) { if t != trouble { trouble = t } }

    /// Other headphones or speakers were chosen: listen there instead.
    private func follow(_ on: Bool) {
        var a = Self.output
        let system = AudioObjectID(kAudioObjectSystemObject)
        if on, watch == nil {
            let w: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                MainActor.assumeIsolated { guard let self, self.listening else { return }; self.want(false); self.want(true) }
            }
            if AudioObjectAddPropertyListenerBlock(system, &a, .main, w) == noErr { watch = w }
        } else if !on, let w = watch {
            AudioObjectRemovePropertyListenerBlock(system, &a, .main, w); watch = nil
        }
    }
    nonisolated fileprivate static var output: AudioObjectPropertyAddress {
        .init(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }
}

/// One tap on everything the Mac plays, read through a private device that nobody else sees.
@available(macOS 14.2, *)
private final class Line {
    private var tap = AudioObjectID(kAudioObjectUnknown), device = AudioObjectID(kAudioObjectUnknown), proc: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "com.studionine.nubloo.pulse", qos: .userInteractive), lock = NSLock()
    private var last = Ear.Heard(), ever = false

    func read() -> (heard: Ear.Heard, ever: Bool) { lock.lock(); defer { lock.unlock() }; return (last, ever) }

    init?() {
        var a = Ear.output, out = AudioObjectID(kAudioObjectUnknown), size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &out) == noErr else { return nil }
        a.mSelector = kAudioDevicePropertyDeviceUID
        var name: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(out, &a, 0, nil, &size, &name) == noErr, let uid = name?.takeRetainedValue() as String? else { return nil }

        let d = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        d.name = "Nubloo Pulse"; d.isPrivate = true; d.muteBehavior = .unmuted
        guard AudioHardwareCreateProcessTap(d, &tap) == noErr else { return nil }
        let parts: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Nubloo Pulse",
            kAudioAggregateDeviceUIDKey: "com.studionine.nubloo.pulse." + UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: uid,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: uid]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapDriftCompensationKey: true, kAudioSubTapUIDKey: d.uuid.uuidString]],
        ]
        guard AudioHardwareCreateAggregateDevice(parts as CFDictionary, &device) == noErr else { close(); return nil }
        a.mSelector = kAudioDevicePropertyNominalSampleRate
        var rate = 48_000.0
        size = UInt32(MemoryLayout<Double>.size)
        AudioObjectGetPropertyData(device, &a, 0, nil, &size, &rate)

        let meter = PulseMeter(rate: rate > 0 ? rate : 48_000)
        let made = AudioDeviceCreateIOProcIDWithBlock(&proc, device, queue) { [weak self] _, input, _, output, _ in
            for b in UnsafeMutableAudioBufferListPointer(output) { if let p = b.mData { memset(p, 0, Int(b.mDataByteSize)) } }
            // The tap is the last stream; a headset's own microphone would come before it.
            guard let b = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)).last, let p = b.mData, b.mNumberChannels > 0 else { return }
            let wide = Int(b.mNumberChannels), n = Int(b.mDataByteSize) / MemoryLayout<Float>.size / wide, x = p.assumingMemoryBound(to: Float.self)
            var mono = [Float](repeating: 0, count: n)
            for i in 0..<n { mono[i] = wide > 1 ? (x[i * wide] + x[i * wide + 1]) * 0.5 : x[i] }
            guard meter.feed(mono), let self else { return }
            self.lock.lock()
            self.last = Ear.Heard(levels: meter.levels, beat: meter.beat)
            if meter.hears { self.ever = true }
            self.lock.unlock()
        }
        guard made == noErr, let proc, AudioDeviceStart(device, proc) == noErr else { close(); return nil }
    }
    deinit { close() }

    private func close() {
        if device != kAudioObjectUnknown {
            if let proc { AudioDeviceStop(device, proc); AudioDeviceDestroyIOProcID(device, proc) }
            AudioHardwareDestroyAggregateDevice(device)
        }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        proc = nil; device = AudioObjectID(kAudioObjectUnknown); tap = AudioObjectID(kAudioObjectUnknown)
    }
}
