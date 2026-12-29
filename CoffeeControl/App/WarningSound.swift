import AppKit
import CoreAudio

/// The closed-lid warning at its own volume: always from the built-in speakers, even if the Mac is muted, turned down or
/// playing through headphones. The speakers are set for the length of the sound and put back afterwards.
@MainActor
final class WarningSound: NSObject, NSSoundDelegate {
    static let shared = WarningSound(speakers: .builtIn)
    nonisolated static let volumeRange: ClosedRange<Double> = 0.1...1, defaultVolume = 0.5

    /// Volume and mute of an output device; closures so that the self-test can use a stand-in.
    struct Speakers {
        var uid: String
        var volume: () -> Float?
        var setVolume: (Float) -> Void
        var muted: () -> Bool?
        var setMuted: (Bool) -> Void
    }

    private struct Changed { let before: Float, muted: Bool, level: Float, speakers: Speakers }

    private let findSpeakers: () -> Speakers?
    private var changed: Changed?
    private var sound: NSSound?

    init(speakers: @autoclosure @escaping () -> Speakers?) { findSpeakers = speakers }

    func play(volume: Double) {
        guard let sound = NSSound(named: "Sosumi")?.copy() as? NSSound else { return }
        stop()
        if let uid = raise(to: volume) { sound.playbackDeviceIdentifier = uid }
        sound.delegate = self
        self.sound = sound
        if !sound.play() { stop() }
    }

    /// Ends the sound and puts the speakers back – also when the app quits in the middle of it.
    func stop() {
        sound?.delegate = nil
        sound?.stop()
        sound = nil
        restore()
    }

    nonisolated func sound(_ sound: NSSound, didFinishPlaying flag: Bool) {
        MainActor.assumeIsolated { stop() }
    }

    /// Returns the device to play on; nil without built-in speakers (then the sound plays normally).
    func raise(to volume: Double) -> String? {
        guard let speakers = findSpeakers(), let before = speakers.volume() else { return nil }
        let level = Float(min(max(volume, Self.volumeRange.lowerBound), Self.volumeRange.upperBound))
        changed = Changed(before: before, muted: speakers.muted() ?? false, level: level, speakers: speakers)
        speakers.setVolume(level)
        speakers.setMuted(false)
        return speakers.uid
    }

    /// Someone changed the volume or muted during the sound: their setting stays.
    func restore() {
        guard let c = changed else { return }
        changed = nil
        guard let now = c.speakers.volume(), abs(now - c.level) < 0.02 else { return }
        let mutedNow = c.speakers.muted() ?? false
        c.speakers.setVolume(c.before)
        c.speakers.setMuted(c.muted || mutedNow)
    }
}

extension WarningSound.Speakers {
    static var builtIn: Self? {
        let uid = "BuiltInSpeakerDevice"
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyTranslateUIDToDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var name = uid as CFString, device = AudioObjectID(kAudioObjectUnknown), size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = withUnsafeMutablePointer(to: &name) {
            AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, UInt32(MemoryLayout<CFString>.size), $0, &size, &device)
        }
        guard status == noErr, device != kAudioObjectUnknown else { return nil }
        let id = device
        return Self(uid: uid,
                    volume: { get(id, kAudioDevicePropertyVolumeScalar, Float(0)) },
                    setVolume: { set(id, kAudioDevicePropertyVolumeScalar, $0) },
                    muted: { get(id, kAudioDevicePropertyMute, UInt32(0)).map { $0 != 0 } },
                    setMuted: { set(id, kAudioDevicePropertyMute, UInt32($0 ? 1 : 0)) })
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    }

    private static func get<T: BitwiseCopyable>(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector, _ initial: T) -> T? {
        var a = address(selector), value = initial, size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(id, &a, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func set<T: BitwiseCopyable>(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector, _ value: T) {
        var a = address(selector), value = value
        AudioObjectSetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<T>.size), &value)
    }
}
