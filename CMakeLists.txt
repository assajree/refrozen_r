cmake_minimum_required(VERSION 3.25)
project(reFrozen CXX C)

# x86recomp (pinned, with patches/x86recomp applied): scripts/setup_tools.sh.
set(X86RECOMP_DIR "${CMAKE_CURRENT_SOURCE_DIR}/tools/x86recomp" CACHE PATH "")
set(CMAKE_LINK_DEPENDS_NO_SHARED ON)  # no relink when only a runtime library changes
enable_testing()
add_subdirectory("${X86RECOMP_DIR}" x86recomp)

# REFROZEN_DYNAMIC_MODULE (experimental, the first-run builder's proof of
# concept; no release step uses it until first-run setup and packaging
# exist): refrozen is only the launcher and loads the game module, built on
# the player's Mac by scripts/poc/build_module.sh, at run time. Both carry
# REFROZEN_MODULE_STAMP.
option(REFROZEN_DYNAMIC_MODULE "experimental: load the game module at run time" OFF)

if(REFROZEN_DYNAMIC_MODULE)
  execute_process(COMMAND git -C "${CMAKE_CURRENT_SOURCE_DIR}" rev-parse --short=12 HEAD
                  OUTPUT_VARIABLE _rf OUTPUT_STRIP_TRAILING_WHITESPACE)
  execute_process(COMMAND git -C "${X86RECOMP_DIR}" rev-parse --short=12 "HEAD^{tree}"
                  OUTPUT_VARIABLE _x86 OUTPUT_STRIP_TRAILING_WHITESPACE)
  set(REFROZEN_MODULE_STAMP "${_rf}-${_x86}" CACHE STRING "")
  add_executable(refrozen src/main.cpp)
  target_compile_definitions(refrozen PRIVATE REFROZEN_DYNAMIC_MODULE
    REFROZEN_MODULE_STAMP="${REFROZEN_MODULE_STAMP}")
  # The app starts the game by replacing itself with this launcher, so macOS
  # asks the launcher for local network access: give it an Info.plist (its
  # name, a stable identity, the usage description), embedded as
  # __TEXT,__info_plist since the launcher is not a bundle.
  configure_file(src/launcher-Info.plist.in "${CMAKE_CURRENT_BINARY_DIR}/launcher-Info.plist" @ONLY)
  target_link_options(refrozen PRIVATE
    "LINKER:-sectcreate,__TEXT,__info_plist,${CMAKE_CURRENT_BINARY_DIR}/launcher-Info.plist")
  set_property(TARGET refrozen APPEND PROPERTY LINK_DEPENDS "${CMAKE_CURRENT_BINARY_DIR}/launcher-Info.plist")
else()
  # The recompiled modules, generated from the player's own files by scripts/lift.sh
  # (git-ignored). Re-run cmake after lifting.
  set(REFROZEN_GENERATED "${CMAKE_CURRENT_SOURCE_DIR}/game/generated/war3" CACHE PATH "")
  recomp_add_lifted(war3_lifted "${REFROZEN_GENERATED}")
  if(NOT TARGET war3_lifted)
    message(FATAL_ERROR "no lifted code in ${REFROZEN_GENERATED}: run scripts/lift.sh first")
  endif()
  # Game functions reFrozen replaces (config/game.manifest, msvcr80.manifest, mp3dec_asi.manifest).
  target_sources(war3_lifted PRIVATE src/replaced.cpp)
  find_package(PkgConfig QUIET)
  if(PkgConfig_FOUND)
    pkg_check_modules(REFROZEN_AVCODEC IMPORTED_TARGET libavcodec libavutil)
    pkg_check_modules(REFROZEN_AVFORMAT IMPORTED_TARGET libavformat libavcodec libavutil)
    pkg_check_modules(REFROZEN_JPEG IMPORTED_TARGET libjpeg)
  endif()
  if(REFROZEN_AVCODEC_FOUND)
    set_property(SOURCE src/replaced.cpp TARGET_DIRECTORY war3_lifted
      APPEND PROPERTY COMPILE_DEFINITIONS REFROZEN_HAVE_FFMPEG=1)
    set_property(SOURCE src/replaced.cpp TARGET_DIRECTORY war3_lifted
      APPEND PROPERTY INCLUDE_DIRECTORIES ${REFROZEN_AVCODEC_INCLUDE_DIRS})
  endif()
  if(REFROZEN_JPEG_FOUND)
    set_property(SOURCE src/replaced.cpp TARGET_DIRECTORY war3_lifted
      APPEND PROPERTY COMPILE_DEFINITIONS REFROZEN_HAVE_LIBJPEG=1)
    set_property(SOURCE src/replaced.cpp TARGET_DIRECTORY war3_lifted
      APPEND PROPERTY INCLUDE_DIRECTORIES ${REFROZEN_JPEG_INCLUDE_DIRS})
  endif()
  if(RECOMP_GFX_GLES_ONLY)
    set(_r36h_hot_gen
      gen_game_114.cpp gen_game_135.cpp gen_game_116.cpp gen_game_118.cpp
      gen_game_109.cpp gen_game_112.cpp gen_game_140.cpp gen_game_137.cpp
      gen_game_138.cpp gen_game_174.cpp gen_game_173.cpp gen_game_117.cpp
      gen_game_115.cpp gen_game_139.cpp gen_game_170.cpp gen_game_175.cpp
      gen_game_107.cpp gen_game_110.cpp gen_game_178.cpp gen_000.cpp
      gen_game_001.cpp gen_mp3dec_000.cpp gen_msvcr80_009.cpp gen_msvcr80_010.cpp)
    if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/config/r36h_hot_tus.cmake")
      include("${CMAKE_CURRENT_SOURCE_DIR}/config/r36h_hot_tus.cmake")
    endif()
    set(_r36h_hot_extra "")
    if(REFROZEN_PGO_GENERATE)
      target_compile_options(war3_lifted PRIVATE -fprofile-generate)
    elseif(REFROZEN_PGO_PROFILE AND EXISTS "${REFROZEN_PGO_PROFILE}")
      target_compile_options(war3_lifted PRIVATE
        "-fprofile-use=${REFROZEN_PGO_PROFILE}"
        -Wno-profile-instr-unprofiled -Wno-profile-instr-out-of-date
        -fsplit-machine-functions -mllvm -enable-ext-tsp-block-placement)
      set(_r36h_hot_extra ";-flto=thin")
    endif()
    set_source_files_properties(src/replaced.cpp TARGET_DIRECTORY war3_lifted
      PROPERTIES COMPILE_OPTIONS "-O3;-ffunction-sections;-ffp-contract=fast${_r36h_hot_extra}")
    foreach(_hf IN LISTS _r36h_hot_gen)
      if(EXISTS "${REFROZEN_GENERATED}/${_hf}")
        set_source_files_properties("${REFROZEN_GENERATED}/${_hf}" TARGET_DIRECTORY war3_lifted
          PROPERTIES COMPILE_OPTIONS "-O3;-ffunction-sections${_r36h_hot_extra}")
      endif()
    endforeach()
  endif()
  add_executable(refrozen src/main.cpp src/cinematic_player.cpp $<TARGET_OBJECTS:war3_lifted>)
  if(REFROZEN_AVFORMAT_FOUND)
    set_source_files_properties(src/cinematic_player.cpp PROPERTIES
      COMPILE_DEFINITIONS "REFROZEN_HAVE_FFMPEG_CINEMATIC=1"
      INCLUDE_DIRECTORIES "${REFROZEN_AVFORMAT_INCLUDE_DIRS}")
  endif()
  if(RECOMP_GFX_GLES_ONLY)
    if(REFROZEN_PGO_GENERATE)
      target_compile_definitions(refrozen PRIVATE REFROZEN_PGO_GENERATE=1)
      target_compile_options(refrozen PRIVATE -fprofile-generate)
      target_link_options(refrozen PRIVATE -fprofile-generate
        "LINKER:--export-dynamic-symbol=recomp_pgo_write_exe"
        "LINKER:--export-dynamic-symbol=recomp_pgo_reset_exe")
    elseif(REFROZEN_PGO_PROFILE AND EXISTS "${REFROZEN_PGO_PROFILE}")
      target_compile_options(refrozen PRIVATE
        "-fprofile-use=${REFROZEN_PGO_PROFILE}"
        -Wno-profile-instr-unprofiled -Wno-profile-instr-out-of-date
        -flto=thin)
      target_link_options(refrozen PRIVATE -flto=thin "LINKER:--thinlto-jobs=4")
    endif()
    if(NOT REFROZEN_PGO_GENERATE AND EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/config/r36h_hot_order.txt")
      target_link_options(refrozen PRIVATE
        "LINKER:--symbol-ordering-file=${CMAKE_CURRENT_SOURCE_DIR}/config/r36h_hot_order.txt"
        "LINKER:--no-warn-symbol-ordering")
    endif()
  endif()
endif()
target_compile_features(refrozen PRIVATE cxx_std_20)
target_include_directories(refrozen PRIVATE "${X86RECOMP_DIR}/src")
# The development default game folder; a dynamic-module launcher (the app's)
# uses the player's data folder instead (src/main.cpp) and names no build path.
if(NOT REFROZEN_DYNAMIC_MODULE)
  target_compile_definitions(refrozen PRIVATE
    REFROZEN_DEFAULT_GAME_DIR="${CMAKE_CURRENT_SOURCE_DIR}/game/native-install")
endif()
# recomp_opengl: game.dll imports opengl32.dll (its OpenGL renderer, "Gfx OpenGL").
if(RECOMP_GFX_GLES_ONLY)
  # Static runtime with WHOLE_ARCHIVE so every HLE static Registrar runs.
  target_link_libraries(refrozen PRIVATE
    "$<LINK_LIBRARY:WHOLE_ARCHIVE,recomp_runtime>"
    "$<LINK_LIBRARY:WHOLE_ARCHIVE,recomp_opengl>")
else()
  target_link_libraries(refrozen PRIVATE recomp_runtime recomp_opengl)
endif()
if(REFROZEN_AVFORMAT_FOUND)
  target_link_libraries(refrozen PRIVATE PkgConfig::REFROZEN_AVFORMAT)
elseif(REFROZEN_AVCODEC_FOUND)
  target_link_libraries(refrozen PRIVATE PkgConfig::REFROZEN_AVCODEC)
endif()
if(REFROZEN_JPEG_FOUND)
  target_link_libraries(refrozen PRIVATE PkgConfig::REFROZEN_JPEG)
endif()
