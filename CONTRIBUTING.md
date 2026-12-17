# 参与 EchoCode

这里维护的是 macOS 上的独立朗读扩展。请勿提交 T3 Code 安装包、生成的前端、业务空间编号、密钥、配对文件、真实对话、日志或录音。

## 报告问题

在 Issues 写明 macOS、T3 Code 和 EchoCode 版本。用虚构短文说明操作步骤、预期结果和实际结果。播放异常请注明速度、是否暂停过、是否刚跨段。

## 提交改进

1. 在 GitHub 点击 Fork，将自己的副本克隆到本机。
2. 用 `git switch -c fix/playback` 开分支。一次只改一个问题。
3. 在项目根目录运行下面的测试。前三项使用模拟音频，最后一项需要本机已安装 T3 Code (Beta) 0.1.16。构建阶段会读取应用资源，不会调用百炼。
4. 用 `git diff` 检查内容，只暂存本次修改的文件。提交并推送分支后，在 GitHub 点击 Compare & pull request，目标选本项目的 main。写明解决的问题和验证方法。

```sh
node Tests/playback.cjs
node Tests/timeline.cjs
node --check Tools/rates.cjs
node Tools/frontend.cjs --stage
node Tests/rates.cjs "$HOME/Library/Application Support/EchoCode/T3-Longyan-stage/assets"
```

Swift 部分用 `bash build.sh` 和 `bash Tools/build-voice.sh` 验证。不要在开发测试时替换自己正在使用的前端。分享截图前检查侧栏、用户名和项目路径。

## Contributing in English

Please include macOS, T3 and EchoCode versions, a fictional input, expected behavior and actual results. For playback issues, mention the rate, any pauses and segment boundaries. Never include private chats, credentials, generated frontend files or logs with personal information.

Fork this repository, create a branch for one change, and run the offline checks above. The staged frontend and rate tests require T3 Code (Beta) 0.1.16. Build the Swift components with `bash build.sh` and `bash Tools/build-voice.sh`. Review your diff, push the branch and open a pull request targeting this repository’s main branch. Describe the issue and how you verified your fix.
