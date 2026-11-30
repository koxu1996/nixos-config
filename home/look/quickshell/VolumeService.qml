// VolumeService.qml: the output volume for Volume.qml and the volume keys (IPC), so both
// move along the same curve. The level is what the slider shows (0 to 1): even in dB,
// RANGE_DB from the quietest step to the top, so every 5% step is the same 3 dB, the same
// change to the ear. PipeWire's own volume is cubic (Quickshell and wpctl show cbrt of the
// linear gain: 60·log10(v) dB), which crowds the quiet end into the bottom of the slider.
// The top is 0 dB at the hardware: the MacBook's headphone jack (CS42L84) goes to +12 dB,
// and PipeWire maps its 100% there, so for the jack the level tops out 12 dB below that.
// IPC: `quickshell ipc -c bar call volume up|down|mute`.
// Keep braces out of this header: Quickshell stops looking for `pragma Singleton` at the first one.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

Singleton {
    id: root

    // ---- Sink --------------------------------------------------------------
    // The raw speaker output must never be driven directly (no DSP, no limiter).
    function isRawSpeaker(node) {
        const text = `${node.name} ${node.description} ${node.nickname}`;
        return node.name.startsWith("alsa_output.") && /speaker|j413|pro-output/i.test(text);
    }

    // The DSP sink in front of the MacBook's speakers ("MacBook Air J413 Speakers").
    readonly property PwNode dspSink: {
        for (const node of Pipewire.nodes.values) {
            if (node.audio && node.isSink && !node.isStream
                    && node.description.includes("J413") && !isRawSpeaker(node))
                return node;
        }
        return null;
    }

    // The default output (headphones once they're plugged in), unless that is the raw
    // speaker: then the DSP sink in front of it.
    readonly property PwNode sink: {
        const preferred = Pipewire.defaultAudioSink;
        if (preferred && !isRawSpeaker(preferred)) return preferred;
        return dspSink;
    }

    readonly property bool isDsp: sink !== null && sink === dspSink

    PwObjectTracker { objects: root.sink ? [root.sink] : [] }

    // ---- Curve -------------------------------------------------------------
    readonly property real rangeDb: 60

    // Where the level's 100% sits in PipeWire's gain: 0 dB, or lower when the hardware
    // goes above 0 dB at PipeWire's 100%.
    readonly property real topDb: /^alsa_output\.platform-sound\..*Headphones/.test(sink?.name ?? "") ? -12 : 0

    // PipeWire (cubic) volume -> level, and back.
    function levelOf(v) {
        if (v <= 0) return 0;
        return Math.max(0, Math.min(1, 1 + (60 * Math.log10(v) - topDb) / rangeDb));
    }
    function volumeOf(level) {
        if (level <= 0) return 0;
        return Math.pow(10, (topDb - rangeDb * (1 - Math.min(1, level))) / 60);
    }

    // ---- State -------------------------------------------------------------
    readonly property bool available: sink?.audio != null
    readonly property real level: available ? levelOf(sink.audio.volume) : 0
    readonly property bool muted: available && sink.audio.muted
    readonly property bool silent: !available || muted || level <= 0.001
    readonly property int percent: Math.round(level * 100)
    // 0, 1 or 2 sound waves; -1 = speaker with a cross.
    readonly property int waves: silent ? -1 : level < 0.34 ? 0 : level < 0.67 ? 1 : 2

    function setLevel(l, unmute) {
        if (!available) return;
        const clamped = Math.max(0, Math.min(1, l)); // never above the top
        sink.audio.volume = volumeOf(clamped);
        if (unmute && clamped > 0 && sink.audio.muted) sink.audio.muted = false;
    }

    // Moves by delta and snaps to the 5% grid (3 dB steps).
    function stepLevel(delta) {
        setLevel(Math.round((level + delta) * 20) / 20, false);
    }

    function toggleMute() {
        if (available) sink.audio.muted = !sink.audio.muted;
    }

    IpcHandler {
        target: "volume"
        function up(): void { root.stepLevel(0.05); }
        function down(): void { root.stepLevel(-0.05); }
        function mute(): void { root.toggleMute(); }
    }
}
