# EchoCode Longyan · Bailian Voiceover Studio (macOS Universal + Windows x64)

[简体中文](README.md) · **English** · [Changelog](CHANGELOG.md) · [Report an issue](https://github.com/dlssd/EchoCode-Longyan/issues) · [MIT](LICENSE)

### Downloads (v1.1.0 · Cross-Platform)

| Platform | Target Devices | Download | Checksum |
| --- | --- | --- | --- |
| **macOS Universal** | **Apple silicon (M1–M4) + Intel Mac** (macOS 14+) | [**EchoCode-Longyan-1.1.0-macos-universal.dmg**](https://github.com/dlssd/EchoCode-Longyan/releases/download/v1.1.0/EchoCode-Longyan-1.1.0-macos-universal.dmg) | [SHA-256](https://github.com/dlssd/EchoCode-Longyan/releases/download/v1.1.0/EchoCode-Longyan-1.1.0-macos-universal.dmg.sha256) |
| **Windows x64** | **Windows 10 / 11 (64-bit)** (standalone `.exe`, no Python required) | [**EchoCode-Longyan-1.1.0-windows-x64.exe**](https://github.com/dlssd/EchoCode-Longyan/releases/download/v1.1.0/EchoCode-Longyan-1.1.0-windows-x64.exe) | [SHA-256](https://github.com/dlssd/EchoCode-Longyan/releases/download/v1.1.0/EchoCode-Longyan-1.1.0-windows-x64.exe.sha256) |

> A voiceover studio powered by Alibaba Cloud Model Studio (Bailian) `qwen-audio-3.1-tts-flash`, built for Apple silicon Mac, Intel Mac, and Windows 10/11. Synthesize continuous full scripts without breaking prosody, export WAV/MP3 alongside 0.01s sentence/word timestamps (`timestamps.txt`, `subtitles.srt`, `timeline.json`), audition 88 built-in official v3.1 voices, and connect smoothly with AI video workflows.

**Security note**: Community-built binaries are ad-hoc signed / unsigned. Verify release SHA-256 checksums or build directly from source. See [Apple’s guidance](https://support.apple.com/en-us/102445).

![Voiceover Studio main workspace](docs/studio-zh.png)

## Key Features

- **Cross-Platform Support**:
  - **macOS Universal (`arm64` + `x86_64`)**: Native SwiftUI app running natively on both Apple silicon and Intel Macs, storing credentials in macOS Keychain.
  - **Windows 10 / 11 (`x64`)**: Zero-dependency standalone `.exe` launching in a clean Edge/Chrome desktop app window, encrypting credentials via native Windows **DPAPI** (`CryptProtectData`).
- **Continuous Natural Synthesis + Auto-Timestamps**: Paste full scripts without manually chopping sentences. Enables Bailian streaming word-level timestamps (`word_timestamp_enabled`) to export WAV/MP3 + `timestamps.txt`, `subtitles.srt`, and `timeline.json`.
- **Optional Multi-Speaker / Scene Blocks**: Add independent blocks only when you need multiple voices, localized speed (`0.5×–2.0×`), pitch tweaks, or target screen-duration alignment warnings.
- **88 Official Bailian v3.1 Voices + Audition Console**: Includes Longyan (`longyan_v3.1`) plus narration, companion, storytelling, dialect, character, and English voices. Preview official sample WAVs for free (0 tokens), audition custom lines live, star favorites, and add custom/cloned voice IDs.
- **Two-Way AI Workflow**: Copy exported file paths + timestamps directly to any AI assistant, or let AI call the local `echo-voice` CLI (macOS) / `windows/echo_studio.py synth` (Windows/Linux).
- **Optional Isolated T3 Code Read-Aloud (macOS)**: Preserves the on-demand `T3Longyan` helper and custom frontend installer for Apple silicon T3 Code (Beta) 0.1.16 in Settings.

![88-voice catalog and audition tool](docs/audition-zh.png)

## Build from Source

- **macOS (Universal `arm64 + x86_64`)**: `bash build.sh && open .build/EchoCode.app`
- **Windows / Linux (Python 3.10+, zero external packages)**: `python windows/echo_studio.py`

## Privacy, Cost & License

- This repository and its releases contain **zero personal credentials, API keys, or workspace IDs**. Your own credentials are encrypted locally via macOS Keychain or Windows DPAPI.
- Live synthesis sends script text to Alibaba Cloud Model Studio and counts against your quota; official sample previews consume 0 tokens.
- Original code © 2026 dlssd, [MIT](LICENSE). See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for T3 Code adapter notices.
