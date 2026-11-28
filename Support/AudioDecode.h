#include <stdint.h>

// Caller owns the returned mono PCM and releases it with free().
int32_t kg_decode_vorbis(const uint8_t *bytes, int32_t length, int32_t maxFrames,
                         int32_t *sampleRate, float **pcm);
