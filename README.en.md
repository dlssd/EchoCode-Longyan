# EchoCode Longyan

[简体中文](README.md) · **English** · [Report an issue](https://github.com/dlssd/EchoCode-Longyan/issues) · [MIT](LICENSE)

![Illustration of the playback controls, buffer and speed selector](docs/player-en.png)

## Why I built this

I use Gemini to coordinate several coding assistants. A long reply often mixes progress logs, test results and a decision I need to make. When I step away from the screen, I want to hear two things first. **What changed? What needs my attention?**

I used to copy each reply into ChatGPT to hear it read aloud. Now I play the full reply in T3 Code or open EchoCode for a short briefing in Mandarin.

— [dlssd](https://github.com/dlssd)

![Two ways to listen. Use T3 Code for full replies and EchoCode for short briefings.](docs/modes-en.png)

## Quick start

This independent community project targets **T3 Code (Beta) 0.1.16 on Apple silicon, macOS 14+**. It has no official affiliation with T3 Code or Alibaba Cloud. Build from the main branch. The adapter expects specific asset names and may fail on other releases.

**Privacy and cost.** Longyan is a cloud voice. Text goes to Alibaba Cloud Model Studio for synthesis. No local voice model is required. Check your [Beijing quota](https://bailian.console.aliyun.com/cn-beijing/costing-balance/free-quota) first. To avoid paid usage, enable the model’s free-tier-only switch and confirm it is active before testing. Calls may incur charges otherwise.

### 1 · Build EchoCode

Install Xcode Command Line Tools. For the optional T3 controls, also install Node.js 22+ and Python 3. The adapter expects T3 at `/Applications/T3 Code (Beta).app`.

```sh
git clone https://github.com/dlssd/EchoCode-Longyan.git
cd EchoCode-Longyan
bash build.sh
open .build/EchoCode.app
```

### 2 · Connect a voice

Create a [Beijing API key](https://bailian.console.aliyun.com/cn-beijing/model/settings/api-key) restricted to `qwen-audio-3.1-tts-flash`. In EchoCode, open **语音设置** (Voice settings), enter the workspace ID and key, and select **存入钥匙串并试听** to save to macOS Keychain and play a sample. Never post keys or workspace details.

For a briefing, select a task and click **龙颜读简报**. Press ⌘N to paste a reply if the list is empty. The app UI is primarily Chinese.

### 3 · Add playback to T3 Code

Review the scripts first. A custom frontend can access connected environments and run commands with your privileges. From the same folder, generate a local frontend copy and register the on-demand helper for your macOS user.

```sh
node Tools/frontend.cjs
bash Tools/build-voice.sh
bash Tools/install-voice.sh
```

In **View → Use Custom Frontend**, select the folder below. Under **Settings → Voice → Read aloud**, choose **百炼云端 · 龙颜** and play the preview. Then click Read aloud below a reply. Keep the generated files and pairing data private.

```text
~/Library/Application Support/EchoCode/T3-Longyan
```

**You can quit EchoCode.** T3 playback continues to work. macOS listens on 127.0.0.1:49873 and starts T3Longyan on demand. The helper exits after five idle seconds. Keychain may ask for permission the first time or after an update.

## Playback

| Control | Behavior |
| --- | --- |
| 0.75× to 2× | Change speed without restarting the reply |
| −10 and +10 | Skip ten seconds of original audio, estimated across ungenerated sections |
| Drag the slider | Request the target segment on release without generating every skipped segment |
| ≈ beside the time | Estimated duration at normal speed. Progress follows text position and sentence highlighting uses approximate timing. |

New segments can take a few seconds. The player prefetches one segment. Requests already sent may count toward usage. A short-lived in-memory cache reuses up to 24 segments or 16 MiB for five minutes.

## How briefings work

EchoCode reads the latest 24 matching runs from the local T3 SQLite database every six seconds in read-only mode. It defaults to Gemini / Antigravity coordinator replies, excluding marked delegated tasks. Waiting and failed runs get status cues. It cannot verify what each agent actually completed.

Local rules extract decisions, results, remaining risks and next steps. The Gemini prompt button provides a structured Chinese template. Check the source before acting on important details. No separate AI summarizer runs by default.

Automatic briefing playback is off by default. Enabling it sends new briefings to Alibaba Cloud. Redaction is imperfect. The optional ChatGPT handoff copies the full selected reply and prompt to the clipboard for you to review and send manually.

## Restore the original frontend

Use **View → Restore Bundled Frontend** before upgrading T3. The original app bundle remains intact. To disable the helper and move its launch configuration out of LaunchAgents, run the following.

```sh
launchctl bootout "gui/$(id -u)/io.github.dlssd.T3Longyan"
mv "$HOME/Library/LaunchAgents/io.github.dlssd.T3Longyan.plist" "$HOME/Library/Application Support/EchoCode/"
```

## Community and license

[Report a bug](https://github.com/dlssd/EchoCode-Longyan/issues) with a fictional example and your version numbers. See the [contribution guide](CONTRIBUTING.md#contributing-in-english) and the [T3 community discussion on playback](https://github.com/pingdotgg/t3code/discussions/52651).

Original code © 2026 dlssd, [MIT](LICENSE). See [third-party notices](THIRD_PARTY_NOTICES.md) for T3 Code snippets. Cloud services, voice rights and quotas are separate.
