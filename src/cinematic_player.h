#pragma once

#include <cstdint>

namespace recomp {
struct Ctx;
}

namespace refrozen {

void SetClassicMode(bool classic);
bool IsClassicMode();

// Native FFmpeg + GLES 3.2 YUV420P + TTF subtitle cinematic player (replaces game.dll 0x6F52C940).
bool PlayCinematic(recomp::Ctx& c, const char* guest_movie_path,
                   const char* guest_caption_path, bool mute_audio);

// Startup intro movie handler (replaces game.dll 0x6F006750), separating RoC (-classic -> TutorialIn.mpq)
// and TFT (IntroX.mpq) with independent seenintromovie_roc / seenintromovie_tft registry keys.
void PlayStartupIntro(recomp::Ctx& c);

}  // namespace refrozen
