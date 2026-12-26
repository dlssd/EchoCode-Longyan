# EchoCode Longyan · Bailian Voiceover Studio & T3 Code Read-Aloud

[简体中文](README.md) · **English** · [Changelog](CHANGELOG.md) · [Report an issue](https://github.com/dlssd/EchoCode-Longyan/issues) · [MIT](LICENSE)

[**Download v1.0.0 for Apple silicon**](https://github.com/dlssd/EchoCode-Longyan/releases/download/v1.0.0/EchoCode-Longyan-1.0.0-arm64.dmg) · [SHA-256](https://github.com/dlssd/EchoCode-Longyan/releases/download/v1.0.0/EchoCode-Longyan-1.0.0-arm64.dmg.sha256) · [Quick start](Tools/QuickStart.txt)

> A native macOS voiceover studio powered by Alibaba Cloud Model Studio (Bailian) `qwen-audio-3.1-tts-flash`. Synthesize full scripts continuously without breaking prosody, automatically export WAV/MP3 audio alongside 0.01s sentence/word timestamps (`timestamps.txt`, `subtitles.srt`, `timeline.json`), audition 88 built-in official v3.1 voices, and connect effortlessly with AI video editing workflows. Includes the optional isolated T3 Code read-aloud extension.

**macOS 14+ (Apple silicon) · ad-hoc signed, not notarized by Apple.** Keep macOS security protections enabled. See [Apple’s guidance](https://support.apple.com/en-us/102445), or build directly from source.

![Voiceover Studio main workspace with continuous synthesis, speed/pitch controls, and clickable sentence timeline](docs/studio-zh.png)

## Key Features

- **Continuous Natural Synthesis + Exact Auto-Timestamps**: Paste a full script without manually chopping sentences. Enables Bailian streaming word-level timestamps (`word_timestamp_enabled`) to export:
  - Audio: **WAV** (24 kHz lossless) or **MP3**
  - **`timestamps.txt`**: Human- and AI-readable sentence timing (`[00:00.00 -> 00:03.42]`)
  - **`subtitles.srt`**: Standard SRT ready for CapCut / Jianying / Premiere / FFmpeg
  - **`timeline.json`**: Structured metadata with absolute audio paths, segment settings, and sentence/word millisecond offsets
- **Optional Multi-Speaker / Scene Blocks**: Add independent blocks only when you need multiple voices, localized speed changes (`0.5×–2.0×`), pitch tweaks, scene notes, or target screen-duration alignment warnings.
- **88 Official Bailian v3.1 Voices + Audition Console**: Includes Longyan (`longyan_v3.1`) plus curated narration, companion, storytelling, dialect, character, and English voices. Preview official sample WAVs for free (0 tokens), audition custom lines live with 9 tone presets or natural-language instructions, star favorites, and add custom/cloned voice IDs.
- **Two-Way AI Workflow**:
  - **Studio → AI**: One-click copy of exported audio paths + full timestamp table to paste into T3 Code / GPT / Claude.
  - **AI → Local Voice Engine**: Ships with `echo-voice` CLI (sharing the same macOS Keychain credentials) so any local AI assistant can synthesize voiceovers and timelines directly.
- **Bailian Console Shortcuts & Connection Diagnostics**: Direct links to Free Quota, Usage Statistics, API Keys, and Voice Docs, plus a built-in diagnostic test that translates API errors into clear troubleshooting tips.
- **Isolated T3 Code Read-Aloud Support (Optional)**: Preserves the on-demand `T3Longyan` helper and custom frontend installer for T3 Code (Beta) 0.1.16 in Settings.

![88-voice catalog and audition tool](docs/audition-zh.png)

## Quick Start

### 1 · Install DMG or Build from Source

Drag `EchoCode.app` into `/Applications`, or build from source (requires Xcode Command Line Tools and Node.js 22+):

```sh
git clone https://github.com/dlssd/EchoCode-Longyan.git
cd EchoCode-Longyan
bash build.sh
open .build/EchoCode.app
```

### 2 · Connect Alibaba Cloud Model Studio

1. Create a Beijing (`cn-beijing`) API key in [Model Studio](https://bailian.console.aliyun.com/cn-beijing/model/settings/api-key) scoped to `qwen-audio-3.1-tts-flash`.
2. Check your [free quota](https://bailian.console.aliyun.com/cn-beijing/costing-balance/free-quota) and enable free-tier-only protection if you want to avoid paid usage.
3. Open **EchoCode → API 与设置**, enter your Beijing Workspace ID and API Key, save to macOS Keychain, and click **测试连接 & 异常诊断**.

![API settings, Bailian shortcuts, and AI bridge](docs/settings-zh.png)

## Privacy, Cost & License

- Credentials stay in macOS Keychain and are never written to source files or exports.
- Live synthesis sends script text to Alibaba Cloud Model Studio and counts against your account quota; official sample previews do not consume tokens.
- Original code © 2026 dlssd, licensed under [MIT](LICENSE). See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for T3 Code adapter notices. Cloud services, voice rights, and quotas are separate.
