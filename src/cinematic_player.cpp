// Native Warcraft III cinematic player for R36H / playOS (ARM64 + Mali-G31 GLES 3.2).
// Decodes Blizzard's RIFF AVI Movies/*.mpq (BLZ0 MPEG-4 + MP3 44.1 kHz) via FFmpeg,
// renders YUV420P directly through GlesDevice's BT.601 shader with 100% original Letterbox,
// and composites crisp TTF subtitles (MPQ FRIZQT__.TTF + NotoLoopedThai-Regular.ttf fallback).

#include "cinematic_player.h"

#include <SDL3/SDL.h>

#include <algorithm>
#include <atomic>
#include <cctype>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <string>
#include <thread>
#include <vector>

#ifdef REFROZEN_HAVE_FFMPEG_CINEMATIC
extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/avutil.h>
#include <libavutil/channel_layout.h>
#include <libavutil/frame.h>
#include <libavutil/rational.h>
}
#endif

#define STB_TRUETYPE_IMPLEMENTATION
#define STBTT_STATIC
#include "third_party/stb_truetype.h"

#include "runtime/gfx/device.h"
#include "runtime/gfx/osk.h"
#include "runtime/hle/present.h"
#include "runtime/hle/user32_window.h"
#include "runtime/log.h"
#include "runtime/runtime.h"

namespace recomp::gen {
void f_6F525F40(::recomp::Ctx& c);
void f_6F52BF90(::recomp::Ctx& c);
void f_6F52BFB0(::recomp::Ctx& c);
void f_6F6BADA0(::recomp::Ctx& c);
void f_6F6BB1D0(::recomp::Ctx& c);
void f_6F6BB2E0(::recomp::Ctx& c);
void f_6F6EB570(::recomp::Ctx& c);
void f_6F6EB576(::recomp::Ctx& c);
void f_6F6EB71A(::recomp::Ctx& c);
void f_6F6EB720(::recomp::Ctx& c);
}  // namespace recomp::gen

namespace refrozen {
namespace {

std::atomic<bool> g_classic_mode{false};

constexpr const char* kWar3MiscKey = "HKCU\\Software\\Blizzard Entertainment\\Warcraft III\\Misc";
constexpr const char* kWar3GameplayKey =
    "HKCU\\Software\\Blizzard Entertainment\\Warcraft III\\Gameplay";
constexpr const char* kWar3SoundKey = "HKCU\\Software\\Blizzard Entertainment\\Warcraft III\\Sound";

// Game.dll global addresses in GxVideo.cpp (1.26a):
constexpr uint32_t kGuestCaptionPathBuf = 0x6FACBD78u;  // char[0x104]
constexpr uint32_t kGuestMoviePathBuf = 0x6FACBE80u;    // char[0x104]
constexpr uint32_t kGuestMuteAudio = 0x6FACC094u;       // uint32_t
constexpr uint32_t kGuestMovieDone = 0x6FACC6B4u;       // uint32_t
constexpr uint32_t kGuestCaptionsVec = 0x6FACC6C8u;     // TSGrowableArray<CaptionEntry>
constexpr uint32_t kGuestCaptionsCount = 0x6FACC6CCu;   // uint32_t
constexpr uint32_t kGuestCaptionsData = 0x6FACC6D0u;    // CaptionEntry* (20 bytes each)

std::string ToLowerAscii(const std::string& s) {
  std::string out = s;
  for (char& ch : out) ch = char(std::tolower(static_cast<unsigned char>(ch)));
  return out;
}

// Resolves a guest Windows movie path (e.g. "C:\Program Files\Warcraft III\Movies\IntroX.mpq"
// or "Movies\IntroX.mpq") case-insensitively under recomp::g_proc->game_dir.
std::string ResolveHostMoviePath(const char* guest_path) {
  if (!guest_path || !*guest_path || !recomp::g_proc) return {};
  std::string p = guest_path;
  for (char& ch : p) {
    if (ch == '\\') ch = '/';
  }
  // Extract relative portion starting from "movies/" if present, else strip drive/guest_dir.
  std::string low = ToLowerAscii(p);
  std::string rel;
  if (size_t pos = low.find("/movies/"); pos != std::string::npos) {
    rel = p.substr(pos + 1);
  } else if (low.rfind("movies/", 0) == 0) {
    rel = p;
  } else {
    // Strip guest_dir prefix if it matches.
    std::string gdir = recomp::Game().guest_dir;
    for (char& ch : gdir) {
      if (ch == '\\') ch = '/';
    }
    if (ToLowerAscii(p).rfind(ToLowerAscii(gdir), 0) == 0) {
      rel = p.substr(gdir.size());
      while (!rel.empty() && rel.front() == '/') rel.erase(rel.begin());
    } else {
      rel = p;
    }
  }

  namespace fs = std::filesystem;
  fs::path cur(recomp::g_proc->game_dir);
  std::error_code ec;
  if (fs::exists(cur / rel, ec)) return (cur / rel).string();

  // Walk path components case-insensitively.
  size_t start = 0;
  while (start < rel.size()) {
    size_t slash = rel.find('/', start);
    std::string comp = (slash == std::string::npos) ? rel.substr(start) : rel.substr(start, slash - start);
    start = (slash == std::string::npos) ? rel.size() : slash + 1;
    if (comp.empty() || comp == ".") continue;
    fs::path direct = cur / comp;
    if (fs::exists(direct, ec)) {
      cur = direct;
      continue;
    }
    std::string comp_low = ToLowerAscii(comp);
    bool found = false;
    for (const auto& entry : fs::directory_iterator(cur, ec)) {
      if (ToLowerAscii(entry.path().filename().string()) == comp_low) {
        cur = entry.path();
        found = true;
        break;
      }
    }
    if (!found) return {};
  }
  return fs::is_regular_file(cur, ec) ? cur.string() : std::string{};
}

// Extracts the base filename stem (e.g. "IntroX" from "...\Movies\IntroX.mpq").
std::string ExtractMovieStem(const char* guest_path) {
  if (!guest_path) return {};
  std::string s = guest_path;
  size_t sep = s.find_last_of("\\/");
  if (sep != std::string::npos) s = s.substr(sep + 1);
  size_t dot = s.find_last_of('.');
  if (dot != std::string::npos) s = s.substr(0, dot);
  return s;
}

// Reads a file from the loaded Storm MPQ archives into host memory using game.dll's Storm wrappers.
bool ReadFileFromMpq(recomp::Ctx& c, const char* mpq_path, std::vector<uint8_t>& out) {
  if (!mpq_path || !*mpq_path || !recomp::g_proc) return false;
  uint8_t* B = recomp::g_proc->mem.base();
  const uint32_t saved_esp = c.esp;
  const uint32_t saved_eax = c.eax, saved_ecx = c.ecx, saved_edx = c.edx;

  // Allocate small stack frame for path string, handle out, and bytesRead out.
  uint32_t path_len = uint32_t(std::strlen(mpq_path)) + 1;
  uint32_t frame = (path_len + 32u + 15u) & ~15u;
  c.esp -= frame;
  uint32_t g_handle_ptr = c.esp;
  uint32_t g_read_ptr = c.esp + 4;
  uint32_t g_path = c.esp + 16;
  std::memcpy(B + g_path, mpq_path, path_len);
  std::memset(B + g_handle_ptr, 0, 8);

  // SFileOpenFile(mpq_path, &handle) -> 0x6F6EB576 (__stdcall, 2 args)
  c.esp -= 4; *reinterpret_cast<uint32_t*>(B + c.esp) = g_handle_ptr;
  c.esp -= 4; *reinterpret_cast<uint32_t*>(B + c.esp) = g_path;
  c.esp -= 4; *reinterpret_cast<uint32_t*>(B + c.esp) = 0xDEADBEEFu;
  recomp::gen::f_6F6EB576(c);
  uint32_t ok = c.eax;
  uint32_t handle = *reinterpret_cast<uint32_t*>(B + g_handle_ptr);
  if (!ok || !handle) {
    c.esp = saved_esp; c.eax = saved_eax; c.ecx = saved_ecx; c.edx = saved_edx;
    return false;
  }

  // SFileGetFileSize(handle, NULL) -> 0x6F6EB720 (__stdcall, 2 args)
  c.esp -= 4; *reinterpret_cast<uint32_t*>(B + c.esp) = 0u;
  c.esp -= 4; *reinterpret_cast<uint32_t*>(B + c.esp) = handle;
  c.esp -= 4; *reinterpret_cast<uint32_t*>(B + c.esp) = 0xDEADBEEFu;
  recomp::gen::f_6F6EB720(c);
  uint32_t fsize = c.eax;

  bool success = false;
  if (fsize > 0 && fsize < (16u << 20)) {
    uint32_t g_buf = recomp::g_proc->vm.Reserve(0, fsize, false);
    if (g_buf && recomp::g_proc->vm.Commit(g_buf, fsize, recomp::Prot::RW)) {
      // SFileReadFile(handle, buf, fsize, &read, NULL) -> 0x6F6EB71A (__stdcall, 5 args)
      c.esp -= 4; *reinterpret_cast<uint32_t*>(B + c.esp) = 0u;
      c.esp -= 4; *reinterpret_cast<uint32_t*>(B + c.esp) = g_read_ptr;
      c.esp -= 4; *reinterpret_cast<uint32_t*>(B + c.esp) = fsize;
      c.esp -= 4; *reinterpret_cast<uint32_t*>(B + c.esp) = g_buf;
      c.esp -= 4; *reinterpret_cast<uint32_t*>(B + c.esp) = handle;
      c.esp -= 4; *reinterpret_cast<uint32_t*>(B + c.esp) = 0xDEADBEEFu;
      recomp::gen::f_6F6EB71A(c);
      uint32_t nread = *reinterpret_cast<uint32_t*>(B + g_read_ptr);
      if (nread > 0 && nread <= fsize) {
        out.assign(B + g_buf, B + g_buf + nread);
        success = true;
      }
      recomp::g_proc->vm.Release(g_buf, false);
    } else if (g_buf) {
      recomp::g_proc->vm.Release(g_buf, false);
    }
  }

  // SFileCloseFile(handle) -> 0x6F6EB570 (__stdcall, 1 arg)
  c.esp -= 4; *reinterpret_cast<uint32_t*>(B + c.esp) = handle;
  c.esp -= 4; *reinterpret_cast<uint32_t*>(B + c.esp) = 0xDEADBEEFu;
  recomp::gen::f_6F6EB570(c);

  c.esp = saved_esp; c.eax = saved_eax; c.ecx = saved_ecx; c.edx = saved_edx;
  return success;
}

bool ReadHostFile(const std::string& path, std::vector<uint8_t>& out) {
  std::ifstream f(path, std::ios::binary | std::ios::ate);
  if (!f) return false;
  std::streamsize sz = f.tellg();
  if (sz <= 0 || sz > (32 << 20)) return false;
  f.seekg(0, std::ios::beg);
  out.resize(size_t(sz));
  return bool(f.read(reinterpret_cast<char*>(out.data()), sz));
}

// ---- Subtitle Font & Thai Combining-Mark Rasterizer -------------------------

struct FontFace {
  std::vector<uint8_t> ttf;
  stbtt_fontinfo info{};
  bool loaded = false;

  bool Init(std::vector<uint8_t> data) {
    if (data.empty()) return false;
    ttf = std::move(data);
    int off = stbtt_GetFontOffsetForIndex(ttf.data(), 0);
    if (off < 0 || !stbtt_InitFont(&info, ttf.data(), off)) {
      ttf.clear();
      return false;
    }
    loaded = true;
    return true;
  }
};

struct SubtitleRenderer {
  FontFace latin;
  FontFace thai;
  bool initialized = false;

  void EnsureInit(recomp::Ctx& c) {
    if (initialized) return;
    initialized = true;

    std::vector<uint8_t> buf;
    if (ReadFileFromMpq(c, "Fonts\\FRIZQT__.TTF", buf) ||
        ReadFileFromMpq(c, "Fonts\\ARIALN.TTF", buf)) {
      if (latin.Init(std::move(buf))) {
        std::fprintf(stderr, "cinematic: loaded MPQ subtitle font (%zu bytes)\n", latin.ttf.size());
      }
    }

    const char* thai_candidates[] = {
        "fonts/NotoLoopedThai-Regular.ttf",
        "/roms/ports/refrozen/fonts/NotoLoopedThai-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansThai-Regular.ttf",
        "/usr/share/fonts/truetype/tlwg/Garuda.ttf",
    };
    for (const char* p : thai_candidates) {
      std::vector<uint8_t> tb;
      if (ReadHostFile(p, tb) && thai.Init(std::move(tb))) {
        std::fprintf(stderr, "cinematic: loaded Thai subtitle font %s (%zu bytes)\n", p,
                     thai.ttf.size());
        break;
      }
    }
    if (!latin.loaded && thai.loaded) {
      // Fallback: use Thai font for Latin too if MPQ font wasn't found.
      latin.Init(thai.ttf);
    }
  }

  static bool IsThaiCodepoint(uint32_t cp) { return cp >= 0x0E00u && cp <= 0x0E7Fu; }
  static bool IsThaiUpperVowel(uint32_t cp) {
    return cp == 0x0E31u || (cp >= 0x0E34u && cp <= 0x0E37u) || cp == 0x0E47u || cp == 0x0E4Du;
  }
  static bool IsThaiLowerVowel(uint32_t cp) { return cp >= 0x0E38u && cp <= 0x0E3Au; }
  static bool IsThaiToneOrSign(uint32_t cp) {
    return (cp >= 0x0E48u && cp <= 0x0E4Cu) || cp == 0x0E4Eu;
  }
  static bool IsThaiCombining(uint32_t cp) {
    return IsThaiUpperVowel(cp) || IsThaiLowerVowel(cp) || IsThaiToneOrSign(cp);
  }
  static bool IsThaiTallAscender(uint32_t cp) {
    return cp == 0x0E1Bu || cp == 0x0E1Du || cp == 0x0E1Fu || cp == 0x0E2Cu;  // ป ฝ ฟ ฬ
  }

  const FontFace* PickFace(uint32_t cp, float& px_size) const {
    if (IsThaiCodepoint(cp) && thai.loaded) {
      px_size = 21.0f;
      return &thai;
    }
    if (latin.loaded && stbtt_FindGlyphIndex(&latin.info, int(cp)) != 0) {
      px_size = 18.0f;
      return &latin;
    }
    if (thai.loaded && stbtt_FindGlyphIndex(&thai.info, int(cp)) != 0) {
      px_size = 20.0f;
      return &thai;
    }
    return latin.loaded ? &latin : (thai.loaded ? &thai : nullptr);
  }

  float MeasureLine(const std::vector<uint32_t>& cps) const {
    float w = 0.0f;
    for (uint32_t cp : cps) {
      if (IsThaiCombining(cp)) continue;
      float px = 18.0f;
      const FontFace* face = PickFace(cp, px);
      if (!face) continue;
      float scale = stbtt_ScaleForPixelHeight(&face->info, px);
      int adv = 0, lsb = 0;
      stbtt_GetCodepointHMetrics(&face->info, int(cp), &adv, &lsb);
      w += float(adv) * scale;
    }
    return w;
  }

  // Word-wraps raw lines (from game.dll captions) into <= 3 display lines within max_w pixels.
  std::vector<std::vector<uint32_t>> WrapLines(const std::vector<std::vector<uint32_t>>& raw_lines,
                                               float max_w) const {
    std::vector<std::vector<uint32_t>> out;
    for (const auto& line : raw_lines) {
      if (line.empty()) continue;
      if (MeasureLine(line) <= max_w) {
        out.push_back(line);
        continue;
      }
      // Split by spaces when available, otherwise break cleanly by codepoint cluster.
      std::vector<uint32_t> cur;
      size_t i = 0;
      while (i < line.size()) {
        size_t j = i;
        while (j < line.size() && line[j] != ' ') j++;
        std::vector<uint32_t> word(line.begin() + long(i), line.begin() + long(j));
        std::vector<uint32_t> cand = cur;
        if (!cand.empty()) cand.push_back(' ');
        cand.insert(cand.end(), word.begin(), word.end());
        if (!cur.empty() && MeasureLine(cand) > max_w) {
          out.push_back(std::move(cur));
          cur.clear();
          if (MeasureLine(word) > max_w) {
            // Long unspaced word (e.g. Thai sentence): split by grapheme cluster.
            for (size_t k = 0; k < word.size(); k++) {
              cur.push_back(word[k]);
              bool next_comb = (k + 1 < word.size() && IsThaiCombining(word[k + 1]));
              if (!next_comb && MeasureLine(cur) > max_w && cur.size() > 1) {
                out.push_back(std::move(cur));
                cur.clear();
              }
            }
          } else {
            cur = std::move(word);
          }
        } else {
          cur = std::move(cand);
        }
        i = (j < line.size()) ? j + 1 : j;
      }
      if (!cur.empty()) out.push_back(std::move(cur));
    }
    if (out.size() > 3) out.resize(3);
    return out;
  }

  // Renders UTF-32 lines into an RGBA8 canvas (w x h) with crisp 1px black outline and white fill.
  void Render(const std::vector<std::vector<uint32_t>>& raw_lines, int w, int h,
              std::vector<uint8_t>& rgba_out) const {
    rgba_out.assign(size_t(w) * size_t(h) * 4, 0);
    if (!latin.loaded && !thai.loaded) return;

    auto lines = WrapLines(raw_lines, float(w - 32));
    if (lines.empty()) return;

    std::vector<uint8_t> alpha(size_t(w) * size_t(h), 0);
    const int line_h = 26;
    const int total_h = int(lines.size()) * line_h;
    int start_y = (h - total_h) / 2 + 18;
    if (start_y < 20) start_y = 20;

    for (size_t li = 0; li < lines.size(); li++) {
      const auto& cps = lines[li];
      float lw = MeasureLine(cps);
      float pen_x = std::floor((float(w) - lw) * 0.5f);
      int baseline_y = start_y + int(li) * line_h;

      float base_x = pen_x;
      float base_adv = 10.0f;
      uint32_t base_cp = 0;
      bool has_upper_vowel = false;

      for (uint32_t cp : cps) {
        float px = 18.0f;
        const FontFace* face = PickFace(cp, px);
        if (!face) continue;
        float scale = stbtt_ScaleForPixelHeight(&face->info, px);
        int glyph = stbtt_FindGlyphIndex(&face->info, int(cp));
        int adv = 0, lsb = 0;
        stbtt_GetGlyphHMetrics(&face->info, glyph, &adv, &lsb);

        int gw = 0, gh = 0, gxoff = 0, gyoff = 0;
        uint8_t* bmp = stbtt_GetGlyphBitmap(&face->info, scale, scale, glyph, &gw, &gh, &gxoff, &gyoff);

        int draw_x = int(std::lround(pen_x)) + gxoff;
        int draw_y = baseline_y + gyoff;

        if (IsThaiCombining(cp)) {
          // Anchor combining mark cleanly relative to the preceding base consonant.
          float anchor_x = base_x + base_adv * 0.55f - float(gw) * 0.5f;
          if (IsThaiTallAscender(base_cp) && !IsThaiLowerVowel(cp)) anchor_x -= 2.5f;
          draw_x = int(std::lround(anchor_x));
          if (IsThaiUpperVowel(cp)) {
            has_upper_vowel = true;
          } else if (IsThaiToneOrSign(cp) && has_upper_vowel) {
            draw_y -= int(std::lround(px * 0.22f));
          }
        } else {
          base_x = pen_x;
          base_adv = float(adv) * scale;
          base_cp = cp;
          has_upper_vowel = false;
          pen_x += base_adv;
        }

        if (bmp && gw > 0 && gh > 0) {
          for (int yy = 0; yy < gh; yy++) {
            int dy = draw_y + yy;
            if (dy < 1 || dy >= h - 1) continue;
            for (int xx = 0; xx < gw; xx++) {
              int dx = draw_x + xx;
              if (dx < 1 || dx >= w - 1) continue;
              uint8_t a = bmp[yy * gw + xx];
              uint8_t& dst = alpha[size_t(dy) * size_t(w) + size_t(dx)];
              if (a > dst) dst = a;
            }
          }
        }
        if (bmp) stbtt_FreeBitmap(bmp, nullptr);
      }
    }

    // Composite 1px black outline + soft drop shadow + crisp white glyph fill.
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        uint8_t fg = alpha[size_t(y) * size_t(w) + size_t(x)];
        uint8_t bg = 0;
        for (int oy = -1; oy <= 1; oy++) {
          int sy = y + oy;
          if (sy < 0 || sy >= h) continue;
          for (int ox = -1; ox <= 1; ox++) {
            int sx = x + ox;
            if (sx < 0 || sx >= w) continue;
            uint8_t n = alpha[size_t(sy) * size_t(w) + size_t(sx)];
            if (n > bg) bg = n;
          }
        }
        if (fg == 0 && bg == 0) continue;
        // White text over black outline: out_a = max(fg, bg), out_rgb = fg / out_a.
        uint8_t out_a = (fg > bg) ? fg : bg;
        uint8_t out_rgb = uint8_t((uint32_t(fg) * 255u) / uint32_t(out_a));
        size_t idx = (size_t(y) * size_t(w) + size_t(x)) * 4;
        rgba_out[idx + 0] = out_rgb;
        rgba_out[idx + 1] = out_rgb;
        rgba_out[idx + 2] = out_rgb;
        rgba_out[idx + 3] = out_a;
      }
    }
  }
};

SubtitleRenderer g_sub_renderer;

struct CaptionLine {
  float start_sec = 0.0f;
  float end_sec = 0.0f;
  std::vector<uint32_t> codepoints;
};

// Loads captions via game.dll's own MPQ parser (f_6F52BFB0) and snapshots them to host memory,
// then frees the guest caption array via f_6F52BF90 so guest heap stays clean.
std::vector<CaptionLine> LoadGuestCaptions(recomp::Ctx& c, const char* guest_caption_path) {
  std::vector<CaptionLine> out;
  if (!guest_caption_path || !*guest_caption_path || !recomp::g_proc) return out;
  uint8_t* B = recomp::g_proc->mem.base();

  // Copy path into game.dll's s_captionPath buffer (0x6FACBD78).
  size_t len = std::min<size_t>(std::strlen(guest_caption_path), 0x103);
  std::memcpy(B + kGuestCaptionPathBuf, guest_caption_path, len);
  B[kGuestCaptionPathBuf + len] = 0;

  const uint32_t saved_esp = c.esp;
  const uint32_t saved_eax = c.eax, saved_ecx = c.ecx, saved_edx = c.edx;

  // Call f_6F52BFB0(ecx = 0x6FACBD78)
  c.ecx = kGuestCaptionPathBuf;
  c.esp -= 4; *reinterpret_cast<uint32_t*>(B + c.esp) = 0xDEADBEEFu;
  recomp::gen::f_6F52BFB0(c);

  uint32_t count = *reinterpret_cast<uint32_t*>(B + kGuestCaptionsCount);
  uint32_t data_ptr = *reinterpret_cast<uint32_t*>(B + kGuestCaptionsData);
  if (count > 0 && count < 4096 && data_ptr) {
    out.reserve(count);
    for (uint32_t i = 0; i < count; i++) {
      uint32_t entry = data_ptr + i * 20u;
      float t0 = 0.0f, t1 = 0.0f;
      std::memcpy(&t0, B + entry + 0, 4);
      std::memcpy(&t1, B + entry + 4, 4);
      uint32_t wstr = *reinterpret_cast<uint32_t*>(B + entry + 8);
      if (!wstr) continue;
      CaptionLine cl;
      cl.start_sec = t0;
      cl.end_sec = t1;
      for (uint32_t k = 0; k < 512; k++) {
        uint16_t ch = *reinterpret_cast<uint16_t*>(B + wstr + k * 2u);
        if (ch == 0) break;
        if (ch == '\r' || ch == '\n') continue;
        cl.codepoints.push_back(uint32_t(ch));
      }
      if (!cl.codepoints.empty()) out.push_back(std::move(cl));
    }
  }

  // Free guest caption allocations via f_6F52BF90(ecx = 0x6FACC6C8).
  c.ecx = kGuestCaptionsVec;
  c.esp -= 4; *reinterpret_cast<uint32_t*>(B + c.esp) = 0xDEADBEEFu;
  recomp::gen::f_6F52BF90(c);

  c.esp = saved_esp; c.eax = saved_eax; c.ecx = saved_ecx; c.edx = saved_edx;
  return out;
}

#ifdef REFROZEN_HAVE_FFMPEG_CINEMATIC
void ConvertAudioToS16Interleaved(const AVFrame* af, std::vector<int16_t>& pcm_out) {
  const int n = af->nb_samples;
  const int ch = af->ch_layout.nb_channels > 0 ? af->ch_layout.nb_channels : 2;
  const int out_ch = (ch == 1) ? 1 : 2;
  pcm_out.resize(size_t(n) * size_t(out_ch));

  auto clamp16 = [](float v) -> int16_t {
    if (v >= 1.0f) return 32767;
    if (v <= -1.0f) return -32768;
    return int16_t(v * 32767.0f);
  };

  if (af->format == AV_SAMPLE_FMT_FLTP) {
    const float* l = reinterpret_cast<const float*>(af->data[0]);
    const float* r = (out_ch == 2 && af->data[1]) ? reinterpret_cast<const float*>(af->data[1]) : l;
    for (int i = 0; i < n; i++) {
      pcm_out[size_t(i) * out_ch] = clamp16(l[i]);
      if (out_ch == 2) pcm_out[size_t(i) * 2 + 1] = clamp16(r[i]);
    }
  } else if (af->format == AV_SAMPLE_FMT_FLT) {
    const float* s = reinterpret_cast<const float*>(af->data[0]);
    for (int i = 0; i < n; i++) {
      pcm_out[size_t(i) * out_ch] = clamp16(s[size_t(i) * ch]);
      if (out_ch == 2) pcm_out[size_t(i) * 2 + 1] = clamp16(s[size_t(i) * ch + (ch > 1 ? 1 : 0)]);
    }
  } else if (af->format == AV_SAMPLE_FMT_S16P) {
    const int16_t* l = reinterpret_cast<const int16_t*>(af->data[0]);
    const int16_t* r = (out_ch == 2 && af->data[1]) ? reinterpret_cast<const int16_t*>(af->data[1]) : l;
    for (int i = 0; i < n; i++) {
      pcm_out[size_t(i) * out_ch] = l[i];
      if (out_ch == 2) pcm_out[size_t(i) * 2 + 1] = r[i];
    }
  } else if (af->format == AV_SAMPLE_FMT_S16) {
    const int16_t* s = reinterpret_cast<const int16_t*>(af->data[0]);
    if (ch == out_ch) {
      std::memcpy(pcm_out.data(), s, size_t(n) * size_t(out_ch) * sizeof(int16_t));
    } else {
      for (int i = 0; i < n; i++) {
        pcm_out[size_t(i) * out_ch] = s[size_t(i) * ch];
        if (out_ch == 2) pcm_out[size_t(i) * 2 + 1] = s[size_t(i) * ch + 1];
      }
    }
  } else {
    std::memset(pcm_out.data(), 0, pcm_out.size() * sizeof(int16_t));
  }
}
#endif

}  // namespace

void SetClassicMode(bool classic) { g_classic_mode.store(classic, std::memory_order_relaxed); }
bool IsClassicMode() { return g_classic_mode.load(std::memory_order_relaxed); }

bool PlayCinematic(recomp::Ctx& c, const char* guest_movie_path,
                   const char* guest_caption_path, bool mute_audio) {
  if (!guest_movie_path || !*guest_movie_path) return false;
  if (recomp::g_proc) {
    uint8_t* B = recomp::g_proc->mem.base();
    *reinterpret_cast<uint32_t*>(B + kGuestMovieDone) = 0u;
    *reinterpret_cast<uint32_t*>(B + kGuestMuteAudio) = mute_audio ? 1u : 0u;
  }

#ifndef REFROZEN_HAVE_FFMPEG_CINEMATIC
  std::fprintf(stderr, "cinematic: FFmpeg not compiled in; skipping %s\n", guest_movie_path);
  if (recomp::g_proc) {
    *reinterpret_cast<uint32_t*>(recomp::g_proc->mem.base() + kGuestMovieDone) = 1u;
  }
  return false;
#else
  std::string host_path = ResolveHostMoviePath(guest_movie_path);
  if (host_path.empty()) {
    std::fprintf(stderr, "cinematic: movie file not found for '%s'\n", guest_movie_path);
    std::fflush(stderr);
    if (recomp::g_proc) {
      *reinterpret_cast<uint32_t*>(recomp::g_proc->mem.base() + kGuestMovieDone) = 1u;
    }
    return false;
  }

  // Respect in-game Subtitles setting: if caller passed a caption path, use it;
  // if caller passed "" (e.g. startup intro) and Subtitles is enabled, try UI\Captions\<stem>.txt.
  std::string cap_path = guest_caption_path ? guest_caption_path : "";
  if (cap_path.empty()) {
    uint32_t sub_on = 0;
    if (recomp::GetRegistryDword(kWar3GameplayKey, "subtitle", &sub_on) && sub_on != 0) {
      std::string stem = ExtractMovieStem(guest_movie_path);
      if (!stem.empty()) cap_path = "UI\\Captions\\" + stem + ".txt";
    }
  }
  std::vector<CaptionLine> captions = LoadGuestCaptions(c, cap_path.c_str());
  if (!captions.empty()) {
    g_sub_renderer.EnsureInit(c);
  }

  AVFormatContext* fmt = nullptr;
  if (avformat_open_input(&fmt, host_path.c_str(), nullptr, nullptr) < 0) {
    std::fprintf(stderr, "cinematic: avformat_open_input failed for %s\n", host_path.c_str());
    return false;
  }
  if (avformat_find_stream_info(fmt, nullptr) < 0) {
    avformat_close_input(&fmt);
    return false;
  }

  int v_idx = av_find_best_stream(fmt, AVMEDIA_TYPE_VIDEO, -1, -1, nullptr, 0);
  int a_idx = av_find_best_stream(fmt, AVMEDIA_TYPE_AUDIO, -1, -1, nullptr, 0);
  if (v_idx < 0) {
    avformat_close_input(&fmt);
    return false;
  }

  AVStream* vst = fmt->streams[v_idx];
  const AVCodec* vdec = avcodec_find_decoder(vst->codecpar->codec_id);
  AVCodecContext* vctx = vdec ? avcodec_alloc_context3(vdec) : nullptr;
  if (!vctx || avcodec_parameters_to_context(vctx, vst->codecpar) < 0) {
    if (vctx) avcodec_free_context(&vctx);
    avformat_close_input(&fmt);
    return false;
  }
  vctx->thread_count = 2;
  if (avcodec_open2(vctx, vdec, nullptr) < 0) {
    avcodec_free_context(&vctx);
    avformat_close_input(&fmt);
    return false;
  }

  AVCodecContext* actx = nullptr;
  SDL_AudioStream* audio_stream = nullptr;
  uint64_t audio_bytes_fed = 0;
  int audio_bytes_per_sec = 0;
  if (a_idx >= 0 && !mute_audio && !recomp::Background()) {
    AVStream* ast = fmt->streams[a_idx];
    const AVCodec* adec = avcodec_find_decoder(ast->codecpar->codec_id);
    if (adec) {
      actx = avcodec_alloc_context3(adec);
      if (actx && avcodec_parameters_to_context(actx, ast->codecpar) >= 0 &&
          avcodec_open2(actx, adec, nullptr) >= 0) {
        if (SDL_InitSubSystem(SDL_INIT_AUDIO)) {
          const int ch = (actx->ch_layout.nb_channels == 1) ? 1 : 2;
          const int rate = actx->sample_rate > 0 ? actx->sample_rate : 44100;
          SDL_AudioSpec spec{SDL_AUDIO_S16LE, ch, rate};
          audio_stream = SDL_OpenAudioDeviceStream(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, &spec,
                                                   nullptr, nullptr);
          if (audio_stream) {
            audio_bytes_per_sec = rate * ch * 2;
            uint32_t sfx_vol = 100;
            if (recomp::GetRegistryDword(kWar3SoundKey, "sfxvolume", &sfx_vol) && sfx_vol <= 100) {
              SDL_SetAudioStreamGain(audio_stream, float(sfx_vol) / 100.0f);
            }
            SDL_ResumeAudioStreamDevice(audio_stream);
          }
        }
      } else if (actx) {
        avcodec_free_context(&actx);
      }
    }
  }

  const double v_tb = av_q2d(vst->time_base);
  const double fps_est =
      (vst->avg_frame_rate.num > 0 && vst->avg_frame_rate.den > 0) ? av_q2d(vst->avg_frame_rate) : 24.0;
  const double frame_dur = (fps_est > 1.0 && fps_est < 120.0) ? (1.0 / fps_est) : (1.0 / 24.0);

  std::fprintf(stderr, "cinematic: playing %s (%dx%d @ %.2f fps, audio=%s, captions=%zu)\n",
               host_path.c_str(), vctx->width, vctx->height, fps_est,
               audio_stream ? "on" : (mute_audio ? "muted" : "off"), captions.size());
  std::fflush(stderr);

  AVPacket* pkt = av_packet_alloc();
  AVFrame* vframe = av_frame_alloc();
  AVFrame* aframe = av_frame_alloc();
  std::vector<int16_t> pcm_buf;

  // Subtitle rendering cache (640x93 bottom letterbox bar on 640x480).
  const int sub_w = 640, sub_h = 93, sub_x = 0, sub_y = 387;
  std::vector<uint8_t> sub_rgba;
  std::vector<uint32_t> active_cap_ids;
  uint64_t sub_gen = 0;

  recomp::BeginMovieInput();
  uint64_t t0_ns = SDL_GetTicksNS();
  uint64_t frames_shown = 0;
  uint64_t frames_dropped = 0;
  bool stop = false;
  bool eof = false;
  double next_fallback_pts = 0.0;

  auto get_clock_sec = [&]() -> double {
    if (audio_stream && audio_bytes_per_sec > 0 && audio_bytes_fed > 0) {
      int queued = SDL_GetAudioStreamQueued(audio_stream);
      if (queued < 0) queued = 0;
      uint64_t consumed = (uint64_t(queued) < audio_bytes_fed) ? (audio_bytes_fed - uint64_t(queued)) : 0;
      return double(consumed) / double(audio_bytes_per_sec);
    }
    return double(SDL_GetTicksNS() - t0_ns) / 1e9;
  };

  auto update_subtitles = [&](double pts) {
    if (captions.empty()) return;
    std::vector<uint32_t> cur_ids;
    for (uint32_t i = 0; i < captions.size(); i++) {
      if (pts >= double(captions[i].start_sec) && pts <= double(captions[i].end_sec)) {
        cur_ids.push_back(i);
      }
    }
    if (cur_ids == active_cap_ids) return;
    active_cap_ids = std::move(cur_ids);
    sub_gen++;
    if (active_cap_ids.empty()) {
      sub_rgba.clear();
      return;
    }
    std::vector<std::vector<uint32_t>> raw_lines;
    raw_lines.reserve(active_cap_ids.size());
    for (uint32_t id : active_cap_ids) raw_lines.push_back(captions[id].codepoints);
    g_sub_renderer.Render(raw_lines, sub_w, sub_h, sub_rgba);
  };

  while (!stop) {
    recomp::MovieInputAction act = recomp::PollMovieInput();
    if (act != recomp::MovieInputAction::None) {
      stop = true;
      break;
    }

    int rd = eof ? AVERROR_EOF : av_read_frame(fmt, pkt);
    if (rd < 0) {
      if (!eof) {
        eof = true;
        avcodec_send_packet(vctx, nullptr);
        if (actx) avcodec_send_packet(actx, nullptr);
      } else {
        break;
      }
    } else {
      if (pkt->stream_index == a_idx && actx) {
        if (avcodec_send_packet(actx, pkt) >= 0) {
          while (avcodec_receive_frame(actx, aframe) == 0) {
            if (audio_stream) {
              ConvertAudioToS16Interleaved(aframe, pcm_buf);
              const int bytes = int(pcm_buf.size() * sizeof(int16_t));
              if (bytes > 0) {
                SDL_PutAudioStreamData(audio_stream, pcm_buf.data(), bytes);
                audio_bytes_fed += uint64_t(bytes);
              }
            }
            av_frame_unref(aframe);
          }
        }
        av_packet_unref(pkt);
        continue;
      }
      if (pkt->stream_index != v_idx) {
        av_packet_unref(pkt);
        continue;
      }
      int sres = avcodec_send_packet(vctx, pkt);
      av_packet_unref(pkt);
      if (sres < 0 && sres != AVERROR(EAGAIN)) continue;
    }

    while (!stop && avcodec_receive_frame(vctx, vframe) == 0) {
      double pts = next_fallback_pts;
      if (vframe->best_effort_timestamp != AV_NOPTS_VALUE) {
        pts = double(vframe->best_effort_timestamp) * v_tb;
      }
      next_fallback_pts = pts + frame_dur;

      // Pace video frame against master clock while polling input every 2-3 ms.
      while (!stop) {
        double clk = get_clock_sec();
        double diff = pts - clk;
        if (diff <= 0.004) break;
        recomp::MovieInputAction a2 = recomp::PollMovieInput();
        if (a2 != recomp::MovieInputAction::None) {
          stop = true;
          break;
        }
        uint32_t sleep_ms = (diff > 0.012) ? 4u : 2u;
        SDL_Delay(sleep_ms);
      }
      if (stop) {
        av_frame_unref(vframe);
        break;
      }

      double late = get_clock_sec() - pts;
      if (late > 0.055 && !eof && frames_shown > 0) {
        frames_dropped++;
        av_frame_unref(vframe);
        continue;
      }

      if (vframe->format == AV_PIX_FMT_YUV420P || vframe->format == AV_PIX_FMT_YUVJ420P) {
        update_subtitles(pts);
        recomp::gfx::Device::MovieFrameDesc desc{};
        desc.y_plane = vframe->data[0];
        desc.u_plane = vframe->data[1];
        desc.v_plane = vframe->data[2];
        desc.y_stride = vframe->linesize[0];
        desc.uv_stride = vframe->linesize[1];
        desc.video_w = vframe->width;
        desc.video_h = vframe->height;
        if (!sub_rgba.empty()) {
          desc.sub_rgba = sub_rgba.data();
          desc.sub_w = sub_w;
          desc.sub_h = sub_h;
          desc.sub_x = sub_x;
          desc.sub_y = sub_y;
          desc.sub_generation = sub_gen;
        }
        if (recomp::hle::PresentMovieOnCurrentContext(desc)) {
          frames_shown++;
        } else if (frames_shown == 0) {
          static bool warned_no_dev = false;
          if (!warned_no_dev) {
            warned_no_dev = true;
            std::fprintf(stderr, "cinematic: warning: PresentMovieOnCurrentContext returned false\n");
            std::fflush(stderr);
          }
        }
      }
      av_frame_unref(vframe);
    }
  }

  recomp::EndMovieInput();

  if (audio_stream) {
    SDL_ClearAudioStream(audio_stream);
    SDL_DestroyAudioStream(audio_stream);
  }
  av_frame_free(&vframe);
  av_frame_free(&aframe);
  av_packet_free(&pkt);
  if (actx) avcodec_free_context(&actx);
  avcodec_free_context(&vctx);
  avformat_close_input(&fmt);

  if (recomp::g_proc) {
    *reinterpret_cast<uint32_t*>(recomp::g_proc->mem.base() + kGuestMovieDone) = 1u;
  }
  std::fprintf(stderr, "cinematic: finished %s (shown=%llu dropped=%llu skipped=%d)\n",
               host_path.c_str(), static_cast<unsigned long long>(frames_shown),
               static_cast<unsigned long long>(frames_dropped), int(stop));
  std::fflush(stderr);
  return true;
#endif
}

void PlayStartupIntro(recomp::Ctx& c) {
  if (const char* skip = std::getenv("REFROZEN_SKIP_INTRO"); skip && std::atoi(skip) != 0) {
    return;
  }
  const bool classic = IsClassicMode();
  const char* reg_key = classic ? "seenintromovie_roc" : "seenintromovie_tft";
  uint32_t seen = 0;
  if (recomp::GetRegistryDword(kWar3MiscKey, reg_key, &seen) && seen != 0) {
    return;
  }

  const char* movie_rel = classic ? "Movies\\TutorialIn.mpq" : "Movies\\IntroX.mpq";
  std::string host_path = ResolveHostMoviePath(movie_rel);
  if (host_path.empty()) {
    recomp::SetRegistryDword(kWar3MiscKey, reg_key, 1u);
    return;
  }

  // Mirror original f_6F006750 pre/post audio suspend & restore sequence.
  uint8_t* B = recomp::g_proc->mem.base();
  auto call_void = [&](void (*fn)(recomp::Ctx&)) {
    c.esp -= 4; *reinterpret_cast<uint32_t*>(B + c.esp) = 0xDEADBEEFu;
    fn(c);
  };
  call_void(&recomp::gen::f_6F6BB1D0);

  uint32_t sub_on = 0;
  std::string cap_path;
  if (recomp::GetRegistryDword(kWar3GameplayKey, "subtitle", &sub_on) && sub_on != 0) {
    cap_path = classic ? "UI\\Captions\\TutorialIn.txt" : "UI\\Captions\\IntroX.txt";
  }
  PlayCinematic(c, movie_rel, cap_path.c_str(), false);

  call_void(&recomp::gen::f_6F525F40);
  c.ecx = c.eax;
  call_void(&recomp::gen::f_6F6BADA0);
  call_void(&recomp::gen::f_6F6BB2E0);

  recomp::SetRegistryDword(kWar3MiscKey, reg_key, 1u);
  recomp::SetRegistryDword(kWar3MiscKey, "seenintromovie", 1u);
}

}  // namespace refrozen

namespace {

bool RasterizeOskThaiGlyph(uint32_t codepoint, float px_size,
                           uint8_t* rgba, int buf_w, int buf_h,
                           int box_x, int box_y, int box_w, int box_h,
                           uint8_t r, uint8_t g, uint8_t b, uint8_t a) {
  static std::mutex s_mu;
  static bool s_init = false;
  static refrozen::FontFace s_thai;
  std::lock_guard<std::mutex> lk(s_mu);
  if (!s_init) {
    s_init = true;
    const char* candidates[] = {
        "fonts/NotoLoopedThai-Regular.ttf",
        "/roms/ports/refrozen/fonts/NotoLoopedThai-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansThai-Regular.ttf",
        "/usr/share/fonts/truetype/tlwg/Garuda.ttf",
    };
    for (const char* p : candidates) {
      std::vector<uint8_t> tb;
      if (refrozen::ReadHostFile(p, tb) && s_thai.Init(std::move(tb))) {
        std::fprintf(stderr, "osk: loaded Thai font %s (%zu bytes)\n", p, s_thai.ttf.size());
        std::fflush(stderr);
        break;
      }
    }
  }
  if (!s_thai.loaded) return false;
  const int gi = stbtt_FindGlyphIndex(&s_thai.info, int(codepoint));
  if (gi == 0) return false;
  const float scale = stbtt_ScaleForPixelHeight(&s_thai.info, px_size);
  int gw = 0, gh = 0, gx0 = 0, gy0 = 0;
  unsigned char* bm = stbtt_GetGlyphBitmap(&s_thai.info, scale, scale, gi, &gw, &gh, &gx0, &gy0);
  if (!bm || gw <= 0 || gh <= 0) {
    if (bm) stbtt_FreeBitmap(bm, nullptr);
    return false;
  }
  const int dst_x = box_x + (box_w - gw) / 2;
  const int dst_y = box_y + (box_h - gh) / 2;
  for (int py = 0; py < gh; ++py) {
    const int ty = dst_y + py;
    if (ty < box_y || ty >= box_y + box_h || ty < 0 || ty >= buf_h) continue;
    for (int px = 0; px < gw; ++px) {
      const int tx = dst_x + px;
      if (tx < box_x || tx >= box_x + box_w || tx < 0 || tx >= buf_w) continue;
      const uint8_t cov = bm[py * gw + px];
      if (cov == 0) continue;
      const uint32_t sa = (uint32_t(cov) * uint32_t(a)) / 255u;
      const uint32_t inv = 255u - sa;
      uint8_t* dst = rgba + (size_t(ty) * size_t(buf_w) + size_t(tx)) * 4u;
      dst[0] = uint8_t((uint32_t(r) * sa + uint32_t(dst[0]) * inv) / 255u);
      dst[1] = uint8_t((uint32_t(g) * sa + uint32_t(dst[1]) * inv) / 255u);
      dst[2] = uint8_t((uint32_t(b) * sa + uint32_t(dst[2]) * inv) / 255u);
      dst[3] = uint8_t(std::min<uint32_t>(255u, uint32_t(dst[3]) + sa));
    }
  }
  stbtt_FreeBitmap(bm, nullptr);
  return true;
}

struct OskThaiFontRegistrar {
  OskThaiFontRegistrar() { recomp::gfx::SetOskThaiGlyphRasterizer(&RasterizeOskThaiGlyph); }
};
const OskThaiFontRegistrar g_osk_thai_font_registrar;

}  // namespace
