# 更新记录

## 1.0.0

- **全新升级为「百炼配音工作台」**：彻底与 T3 Code 任务列表解耦，专注于视频与 AI 协作配音流程，无需使用终端。
- **整段自然连贯合成 + 自动精确时间轴**：启用百炼 `word_timestamp_enabled` 字级/句级时间戳，一键导出 WAV / MP3 以及 `timestamps.txt`、`subtitles.srt`、`timeline.json`；右侧时间轴支持点击任意一句直接跳播试听。
- **可选多角色 / 分镜段落模式**：支持独立音色、语速（`0.5×~2.0×`）、音调、镜头备注与目标秒数对齐提示，WAV 多段支持自定义留白无损拼接。
- **内置 88 个官方百炼 3.1 音色库 + 试音台**：支持免费官方样音试听、自定义台词实时试音、9 种语气预设、自定义指令与快捷情绪标签、音色收藏以及添加自定义/复刻音色 ID。
- **双向 AI 联动与异常诊断**：支持一键复制时间轴给 AI、内置本机 `echo-voice` CLI 供 AI 直接调用、百炼控制台 4 个快捷直达入口与中文连接体检。
- **完整保留 T3 Code 龙颜朗读组件**：独立隔离，仅共用 macOS 钥匙串密钥。

## 0.6.0

- Apple silicon DMG with bilingual instructions, in-app T3 setup, version checks and removal.
- 提供 Apple 芯片版安装包、中文和英文说明、应用内安装、版本校验与移除。

## 0.5.1

- 中英文图文教程与贡献说明。原创代码采用 MIT 许可证，署名 dlssd。播放器逻辑未改动。
- Illustrated guides in Chinese and English, contribution instructions and an MIT license for original code. No playback changes.

## 0.5.0

- 支持按文字位置拖动进度条，向前或向后跳转 10 秒。
- 句子高亮按当前片段播放进度估算，长句和中英混读可能出现偏差。
- 保留 0.75× 到 2× 的原地变速、下一段预加载和短期缓存。
- 适配 T3 Code (Beta) 0.1.16 的 macOS 桌面版。其他版本请先检查资源结构，避免直接覆盖。
