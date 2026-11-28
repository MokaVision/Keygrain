#include "AudioDecode.h"
#define STB_VORBIS_NO_STDIO
#include "ThirdParty/stb_vorbis.c"

int32_t kg_decode_vorbis(const uint8_t *bytes, int32_t length, int32_t maxFrames,
                         int32_t *sampleRate, float **pcm) {
    stb_vorbis *stream = stb_vorbis_open_memory(bytes, length, NULL, NULL);
    if (!stream) return 0;

    const stb_vorbis_info info = stb_vorbis_get_info(stream);
    const unsigned int frames = stb_vorbis_stream_length_in_samples(stream);
    if (!frames || frames > (unsigned int)maxFrames || info.sample_rate < 8000 ||
        info.sample_rate > 192000 || frames > info.sample_rate * 240 ||
        info.channels > 8) {
        stb_vorbis_close(stream);
        return 0;
    }

    float *samples = malloc(frames * sizeof(float));
    if (!samples) {
        stb_vorbis_close(stream);
        return 0;
    }

    const int decoded = stb_vorbis_get_samples_float_interleaved(stream, 1, samples, (int)frames);
    stb_vorbis_close(stream);
    if (!decoded) {
        free(samples);
        return 0;
    }
    *sampleRate = (int32_t)info.sample_rate;
    *pcm = samples;
    return decoded;
}
