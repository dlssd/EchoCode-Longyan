# EchoCode Longyan · 百炼配音工作台（macOS 通用版 + Windows x64）

**简体中文** · [English](README.en.md) · [更新记录](CHANGELOG.md) · [详细功能说明](docs/VOICE-STUDIO.md) · [反馈问题](https://github.com/dlssd/EchoCode-Longyan/issues) · [MIT](LICENSE)

### 下载安装包（v1.1.0 · 全平台适配）

| 平台 | 适用设备 | 安装包下载 | 校验文件 |
| --- | --- | --- | --- |
| **macOS 通用版** | **Apple 芯片（M1/M2/M3/M4）+ Intel 芯片 Mac**（macOS 14+） | [**EchoCode-Longyan-1.1.0-macos-universal.dmg**](https://github.com/dlssd/EchoCode-Longyan/releases/download/v1.1.0/EchoCode-Longyan-1.1.0-macos-universal.dmg) | [SHA-256](https://github.com/dlssd/EchoCode-Longyan/releases/download/v1.1.0/EchoCode-Longyan-1.1.0-macos-universal.dmg.sha256) |
| **Windows 独立版** | **Windows 10 / 11（64 位）**（双击即用，无需装 Python） | [**EchoCode-Longyan-1.1.0-windows-x64.exe**](https://github.com/dlssd/EchoCode-Longyan/releases/download/v1.1.0/EchoCode-Longyan-1.1.0-windows-x64.exe) | [SHA-256](https://github.com/dlssd/EchoCode-Longyan/releases/download/v1.1.0/EchoCode-Longyan-1.1.0-windows-x64.exe.sha256) |

> 面向视频创作者与 AI 协作流程的阿里云百炼（Model Studio）配音工作台：整段连贯合成不破坏语境、自动生成精确到 0.01 秒的时间轴与 SRT 字幕、内置 88 个官方 3.1 音色与免费试音台；macOS 版同时保留独立隔离的 T3 Code 龙颜朗读组件。

**安全提示**：本软件由个人开源维护，安装包未经商业代码签名/Apple 公证，系统可能弹出安全提示。请核对发布页 SHA-256 校验值，或直接审阅源码自行构建。[Apple 安全说明](https://support.apple.com/zh-cn/102445)

![配音工作台主界面：整段连贯合成、语速音调调节与可点击跳转的逐句时间轴](docs/studio-zh.png)

## 核心功能

- **跨平台原生体验**：
  - **macOS（Apple Silicon + Intel 通用二进制）**：原生 SwiftUI 桌面应用，密钥加密存于 macOS 钥匙串。
  - **Windows 10 / 11（64 位独立 `.exe`）**：零外部依赖，双击即开独立应用窗口，密钥使用 Windows 原生 **DPAPI** 加密保存（绝不明文落盘）。
- **整段自然合成 + 自动精准时间轴**：直接粘贴整段或整篇科普文案，不在逗号/句号处强行切段，保留自然上下文语调；开启百炼流式字级时间戳（`word_timestamp_enabled`），合成后自动输出：
  - 音频文件：**WAV**（24kHz 无损，剪辑首选）或 **MP3**（轻巧通用）
  - **`timestamps.txt`**：人类与 AI 都能一眼看懂的逐句起止时间
  - **`subtitles.srt`**：标准字幕文件，直接拖进剪映 / Premiere / FFmpeg
  - **`timeline.json`**：含音频路径、分段参数、逐句与逐字毫秒级时间戳的结构化清单
- **可选多角色 / 分镜段落模式**：需要多角色对话、局部调语速或按画面时长对齐时，点击「+ 添加角色段落」或「按空行拆段」，每段独立设音色、语气、语速（`0.5×~2.0×`）、音调与目标秒数，自动提示「超长 / 偏短 / 已对齐」。
- **内置 88 个官方百炼 3.1 音色库 + 试音台**：默认置顶龙颜（`longyan_v3.1`），涵盖旁白科普、温暖陪伴、磁性男声、有声故事、方言多语、童声与英文双语。支持**免费播放官方样音**（0 Token 消耗）、自定义台词实时试音、收藏音色，以及随时添加自定义/复刻音色 ID。
- **语气预设与情绪标签**：内置 9 种常用语气预设、自定义自然语言指令（自动按百炼权重计字提醒 100 字符上限），以及一键插入 `[excited]`、`[serious]`、`[very fast]`、`[laughing]` 等官方情绪与拟声标签。
- **双向 AI 联动**：
  - **工作台 → AI**：一键「复制时间轴给 AI」，直接粘贴音频路径与逐句时间轴给 T3 Code / GPT / Claude 做视频剪辑或节奏微调。
  - **AI → 本地配音**：macOS 版内置 `echo-voice` CLI，Windows/Linux 可直接通过 `python windows/echo_studio.py synth ...` 调用，让任意 AI 助手直接生成配音和精确时间轴。
- **百炼快捷直达 & 异常中文诊断**：一键跳转免费额度、模型用量、API Key 管理与官方音色库；内置「测试连接 & 异常诊断」，把阿里云错误码翻译成清晰的中文排查建议。

![百炼 88 音色库与试音台：免费样音试听、实时试读台词与收藏筛选](docs/audition-zh.png)

## 快速开始

### macOS（Apple 芯片 & Intel 芯片）

1. 下载并打开 `EchoCode-Longyan-1.1.0-macos-universal.dmg`，将 `EchoCode.app` 拖入「应用程序」后打开。
2. 或从源码构建（需 Xcode Command Line Tools 与 Node.js 22+）：
   ```sh
   git clone https://github.com/dlssd/EchoCode-Longyan.git
   cd EchoCode-Longyan
   bash build.sh
   open .build/EchoCode.app
   ```

### Windows 10 / 11（64 位）

1. 直接下载 `EchoCode-Longyan-1.1.0-windows-x64.exe`，双击即用（自动以独立应用窗口打开）。
2. 或从源码直接运行（只需 Python 3.10+，无需安装任何第三方库）：
   ```powershell
   git clone https://github.com/dlssd/EchoCode-Longyan.git
   cd EchoCode-Longyan
   python windows\echo_studio.py
   ```

### 连接阿里云百炼（仅保存于本机加密存储）

1. 在[百炼控制台](https://bailian.console.aliyun.com/cn-beijing/model/settings/api-key)创建华北 2（北京）地域专用 API Key，建议仅授权 `qwen-audio-3.1-tts-flash`。
2. 如希望只使用免费额度，请先在[北京地域免费额度页](https://bailian.console.aliyun.com/cn-beijing/costing-balance/free-quota)核对并开启对应模型的「免费额度用完即停」。
3. 打开 EchoCode →「API 与设置」，填入北京业务空间 ID 与 API Key，保存后点「测试连接 & 异常诊断」。

![API 连接体检、百炼控制台快捷直达与 AI 联动设置](docs/settings-zh.png)

## T3 Code 朗读扩展（macOS 可选 · 独立隔离）

如果你在 Apple 芯片 Mac 上同时使用 `T3 Code (Beta) 0.1.16`，可在 EchoCode「API 与设置」底部安装 T3 朗读组件。组件通过本机按需工具 `T3Longyan`（监听 `127.0.0.1:49873`，空闲 5 秒退出）运行，与配音工作台完全隔离，关闭 EchoCode 后 T3 朗读依然可用。

## 隐私、费用与开源许可

- **密钥安全**：本仓库与发布包中**不包含任何个人账号、API Key 或业务空间 ID**。用户自行填写的密钥在 macOS 上仅存于钥匙串，在 Windows 上仅通过系统原生 DPAPI 加密保存于当前用户目录。
- **云端费用**：合成与实时试音时文字会发送到阿里云百炼，按账号免费额度或套餐计费；点击音色库中的「▶ 样音」播放阿里云官方样音不消耗个人额度。
- **官方参考**：[百炼非实时语音合成](https://help.aliyun.com/zh/model-studio/non-realtime-tts-user-guide) · [Qwen-Audio-TTS HTTP API](https://help.aliyun.com/zh/model-studio/qwen-audio-tts-http-api) · [官方音色库](https://help.aliyun.com/zh/model-studio/qwen-audio-tts-voice-list)

原创代码采用 [MIT](LICENSE) 开源许可，署名 dlssd。T3 Code 相关片段见 [第三方声明](THIRD_PARTY_NOTICES.md)。许可不包含阿里云百炼服务、账号、音色使用权或免费额度。
