// meetnotes-aec: offline acoustic echo cancellation for meetnotes recordings.
//
//   stdin : interleaved stereo s16le @ 16 kHz, L = microphone, R = call audio
//   stdout: mono s16le @ 16 kHz, the microphone with the call's echo removed
//
// Without a headset the laptop speakers play the call and the mic records it
// again, ~18 dB under the call itself, so whisper transcribes the other side a
// second time as "Me". The R channel is exactly what the speakers played (the
// sink monitor), from the same clock as the mic, which is the ideal far-end
// reference for WebRTC's AEC3: the same canceller PipeWire's live
// module-echo-cancel uses, run after the fact instead. AEC3 finds the
// speaker->mic delay itself (tested: 90 ms laptop speakers and a 374 ms
// device both cancelled ~30 dB with no hint).
//
// Built by ./build into ~/.local/bin/meetnotes-aec.
#include <modules/audio_processing/include/audio_processing.h>

#include <cstdint>
#include <cstdio>
#include <vector>

int main() {
    constexpr int kRate = 16000;
    constexpr int kFrame = kRate / 100;  // APM works on 10 ms frames

    webrtc::AudioProcessing* apm = webrtc::AudioProcessingBuilder().Create();
    if (!apm) {
        std::fprintf(stderr, "meetnotes-aec: couldn't create AudioProcessing\n");
        return 1;
    }
    webrtc::AudioProcessing::Config cfg;
    cfg.echo_canceller.enabled = true;
    cfg.echo_canceller.mobile_mode = false;  // full AEC3, not the AECM lite one
    cfg.high_pass_filter.enabled = true;     // AEC3 expects DC/rumble removed
    // No noise suppression or AGC: whisper copes with noise better than with
    // the artefacts those leave behind.
    apm->ApplyConfig(cfg);

    const webrtc::StreamConfig mono(kRate, 1);
    std::vector<int16_t> in(2 * kFrame), mic(kFrame), ref(kFrame), out(kFrame);
    size_t got;
    while ((got = std::fread(in.data(), 2 * sizeof(int16_t), kFrame, stdin)) > 0) {
        // Zero-pad the last partial frame; only `got` samples are written back.
        std::fill(in.begin() + 2 * got, in.end(), 0);
        for (int i = 0; i < kFrame; i++) {
            mic[i] = in[2 * i];
            ref[i] = in[2 * i + 1];
        }
        if (apm->ProcessReverseStream(ref.data(), mono, mono, ref.data()) != 0 ||
            apm->ProcessStream(mic.data(), mono, mono, out.data()) != 0) {
            std::fprintf(stderr, "meetnotes-aec: processing failed\n");
            return 1;
        }
        if (std::fwrite(out.data(), sizeof(int16_t), got, stdout) != got) {
            std::fprintf(stderr, "meetnotes-aec: write failed\n");
            return 1;
        }
        if (got < static_cast<size_t>(kFrame)) break;
    }
    return std::ferror(stdin) ? 1 : 0;
}
