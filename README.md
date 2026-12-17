# EchoCode Longyan · 龙颜中文朗读

**简体中文** · [English](README.en.md) · [更新记录](CHANGELOG.md) · [反馈问题](https://github.com/dlssd/EchoCode-Longyan/issues) · [MIT](LICENSE)

[**下载 Mac 安装包 · Apple 芯片 · 1.9 MB**](https://github.com/dlssd/EchoCode-Longyan/releases/download/v0.6.0/EchoCode-Longyan-0.6.0-arm64.dmg) · [SHA-256 校验文件](https://github.com/dlssd/EchoCode-Longyan/releases/download/v0.6.0/EchoCode-Longyan-0.6.0-arm64.dmg.sha256) · [安装说明](Tools/QuickStart.txt)

**macOS 14 及以上。** 安装包使用临时签名，未经 Apple 公证，系统可能阻止打开。请保留系统安全保护，参阅 [Apple 说明](https://support.apple.com/zh-cn/102445)。

1. 打开 DMG，把 EchoCode 拖进「应用程序」再启动。无需编译或安装开发工具。
2. 打开「语音设置」，填写自己的百炼北京业务空间 ID 和密钥，点「存入钥匙串并试听」。朗读文字会发给百炼，可能计费。
3. 要接入匹配的 T3 Code (Beta) 0.1.16，点「安装 T3 朗读组件」→「复制前端路径」，在 T3「查看 → 使用自定义前端」粘贴并选择信任的前端，随后选择「百炼云端 · 龙颜」。已有安装不会被覆盖。
4. 卸载前先恢复 T3 内置前端，再点「停用并移除」。仅适用于本安装器创建的组件。

![播放器示意图，支持变速、前后跳转 10 秒和分段缓冲](docs/player-zh.png)

## 我为什么做这个工具

我常用 Gemini 协调几个编程助手。任务结束后，回复里有过程、测试结果和要我拍板的事情。我想知道的往往只有两件事，**做到哪了？接下来需要我决定什么？**

以前我把长回复复制到 ChatGPT，再点朗读。现在想听全文，我就在 T3 Code 的回复下点一下。只想听重点，就打开 EchoCode 听简报。

— [dlssd](https://github.com/dlssd)

![两种用法示意图，T3 Code 读正文，EchoCode 读简报](docs/modes-zh.png)

## 第一次使用

**适配范围**　Apple 芯片 Mac、macOS 14+、T3 Code (Beta) 0.1.16。下方命令供希望自行编译的用户使用。其他版本可能无法匹配前端资源。项目独立维护，未经 T3 Code 或阿里云官方认证。

**云端费用**　龙颜由阿里云百炼合成，不用下载语音模型。朗读文字会发给百炼。请先核对[北京地域免费额度](https://bailian.console.aliyun.com/cn-beijing/costing-balance/free-quota)，如只接受免费用量，请先开启该模型的「免费额度用完即停」并确认生效。没有可用额度且保护未开启时可能收费。

### 1 · 从源码构建（DMG 用户跳过）

源码构建需 Xcode Command Line Tools 和 Node.js 22+。手动安装脚本另需 Python 3，并确认 T3 安装在 `/Applications/T3 Code (Beta).app`。以下命令在终端运行。

```sh
git clone https://github.com/dlssd/EchoCode-Longyan.git
cd EchoCode-Longyan
bash build.sh
open .build/EchoCode.app
```

### 2 · 连接百炼并试听

在[百炼控制台](https://bailian.console.aliyun.com/cn-beijing/model/settings/api-key)创建专用密钥，建议只授权 `qwen-audio-3.1-tts-flash`。在 EchoCode 的「语音设置」输入北京业务空间 ID 和密钥，点「存入钥匙串并试听」。密钥留在 macOS 钥匙串。不要把它写进源码、截图或 Issues。

只想听简报，到这里就可以了。选一条任务，点「龙颜读简报」。没有匹配的会话时，按 ⌘N 粘贴文字试用。

### 3 · 手动安装（已在应用内安装请跳过）

在刚才的项目目录执行以下命令。脚本会生成本机前端副本，并注册当前用户的按需启动工具。自定义前端能访问已连接环境并以你的权限执行命令，请先审阅脚本，确认信任后再启用。

```sh
node Tools/frontend.cjs
bash Tools/build-voice.sh
bash Tools/install-voice.sh
```

在 T3 的「查看 → 使用自定义前端」选择下列目录。在「设置 → 语音 → 朗读」选「百炼云端 · 龙颜」，先点「播放试听」，再回到回复下方点朗读。

```text
~/Library/Application Support/EchoCode/T3-Longyan
```

**可以完全退出 EchoCode。** T3 朗读仍然可用，自动简报会停止。请勿分享本机生成的目录或配对文件。

## 怎样控制播放

| 操作 | 效果 |
| --- | --- |
| 改成 0.75×～2× | 直接改变播放速度，保留当前位置 |
| 点 −10 或 +10 | 按原速音频前后跳 10 秒，跨未生成段时为估算位置 |
| 拖动进度条 | 松手后请求目标段，跳过的中间段无需依次合成 |
| 看时间旁的 ≈ | 总时长尚未确定。进度按文本位置计算，高亮按段内时长估算 |

首次播放或跳到没生成的段落可能要等几秒。播放器提前准备下一段，已发出的请求仍可能计入额度。在同一窗口重播会优先使用短期内存缓存，复用期限 5 分钟，上限 16 MiB、24 段。

## 摘要如何生成

普通回复使用本机规则识别小标题、语句和关键词，过滤常见代码块、链接和重复片段，截取重点。内容超过六万字时只分析头尾。原文页保留整条回复。摘录可能遗漏上下文、否定词或后续更正，需回看原文确认，尤其是发布、付款和删除等决定。

要让主控自己组织语言，点左下角「给 Gemini 的简报指令」，把它与下一次任务一起发给主控。EchoCode 会优先解析以下格式。未按格式返回时自动回到规则摘录。

> 【等你决定】是否批准将预览版发布到正式站？
> 【本轮结果】已修复导出，28 项测试通过。
> 【尚未解决】还没在真机验证横屏。
> 【下一步】先用手机检查，再决定发布时间。
> 【简报结束】

## 数据、费用与适用范围

- 在本机每六秒以只读方式查询 T3 Code 0.1.16 的 `~/.t3/userdata/statev2.sqlite`，筛选最近 24 轮，取最后一条非流式助手消息。按线程标记排除委派任务。等待或失败状态会给出提醒。内部表结构可能变化，兼容性受 T3 版本影响。这里不替你执行批准操作，也不监听麦克风。
- 默认不上传对话。ChatGPT 路径把**整条选中的回复和提示**放到系统剪贴板，可能被剪贴板历史或跨设备同步读取。粘贴前检查敏感内容。应用不会主动读取剪贴板、浏览器凭据或 T3 密钥。
- 缓存未命中时，所选文字会分段发送给百炼。开启「自动发给百炼播报」会自动发送新任务简报，默认关闭。简单脱敏无法保证过滤所有敏感信息。合成按账户套餐及额度计费。仅在本机同步列表不会产生调用。
- [T3 朗读文档](https://github.com/pingdotgg/t3code/blob/v0.1.16/docs/user/composer.md) · [千问接口](https://help.aliyun.com/zh/model-studio/non-realtime-tts-user-guide) · [官方音色库](https://help.aliyun.com/zh/model-studio/qwen-audio-tts-voice-list)

## 退出与恢复

T3 通过本机 127.0.0.1:49873 分段请求音频。macOS 的 launchd 保留监听端口，仅在请求到达时启动 T3Longyan。工具从钥匙串读取语音专用密钥，调用百炼。最后一个请求处理完且空闲 5 秒后退出。首次使用或更新工具时，钥匙串可能要求授权。退出 EchoCode 后不再同步简报，T3 朗读不受影响。句子高亮通过 T3 原有的文本定位接口实现。

要停用按需启动，请先恢复 T3 内置前端，再运行下面两条命令。第二条会将启动配置移动到 EchoCode 数据目录。

```sh
launchctl bootout "gui/$(id -u)/io.github.dlssd.T3Longyan"
mv "$HOME/Library/LaunchAgents/io.github.dlssd.T3Longyan.plist" "$HOME/Library/Application Support/EchoCode/"
```

升级 T3 前建议从「查看 → 恢复内置前端」切回官方版本。原版应用文件保持不变。

## 社区与许可

欢迎用虚构短文[反馈问题](https://github.com/dlssd/EchoCode-Longyan/issues)或[提交改进](CONTRIBUTING.md)。社区中也有人讨论过[朗读时间轴和缓冲体验](https://github.com/pingdotgg/t3code/discussions/52651)。

原创代码采用 [MIT](LICENSE)，署名 dlssd。T3 Code 相关片段见[第三方声明](THIRD_PARTY_NOTICES.md)。许可不包含云端服务、账号、音色使用权或免费额度。
