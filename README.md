# Agent 额度

在 macOS 桌面上并排查看 Codex 和 Google Antigravity 的剩余额度及重置倒计时。
应用在菜单栏运行，卡片使用原生 WidgetKit，可从「编辑小组件」添加。

![横向蓝色圆环卡片示意](docs/preview.png)

## 功能

- 中号显示 Codex 和 Gemini 的 5 小时、每周额度。超大号另外显示 Antigravity 的 Claude / GPT 共用额度。
- 50% 及以上用亮蓝，高于 20% 且低于 50% 用淡紫，20% 及以下用橘红。
- 超过 24 小时按天和小时显示，24 小时以内按小时和分钟显示。
- 默认每两小时向服务查询，可从桌面卡片或菜单栏手动刷新，也可在菜单栏启用登录时启动。
- 连接失败时保留最后成功的额度和时间，并标明更新失败。卡片通过稳定的窗口标识匹配额度。
- 使用本机登录的官方 CLI，仅保存显示所需的本地快照。仓库不包含账号、凭据或真实额度。

## 构建和使用

[下载完整源码压缩包](agent-quota-widget-2.0-source.zip)

需要 macOS 15 或更新版本、Xcode Command Line Tools、Python 3，以及已登录的 Codex CLI 和 Antigravity CLI。
如果尚未安装开发工具，运行 `xcode-select --install`。请通过官方渠道安装 CLI，并在本机完成账号登录。
[Codex CLI](https://developers.openai.com/codex/cli) · [Antigravity CLI](https://antigravity.google/docs/cli/getting-started)

在仓库目录运行：

```sh
bash scripts/build.sh
# Apple 芯片和 Intel 双架构
bash scripts/build.sh --universal
```

把 `build/Agent 额度.app` 拖进「应用程序」，打开一次。
然后在桌面空白处右键 → **编辑小组件** → 搜索 **Agent 额度**，选择中号或超大号。
顶部菜单栏的仪表盘图标可以刷新、切换查询频率、启用登录启动或退出。

如果额度读取失败，可在终端分别运行 `codex login status` 和 `agy usage --json` 核对 CLI 登录及网络连通性。
小组件显示速度由 WidgetKit 调度，查询完成后系统可能稍晚才重绘。网络不可用时，保留上次成功读数。

构建脚本生成用于本机运行的临时签名应用。分发预编译应用给其他人，需要考虑 macOS Gatekeeper。
用于正式对外分发的构建应使用 Developer ID Application 签名，并提交 Apple 公证。
[Apple 分发说明](https://developer.apple.com/macos/distribution/)

## 代码和测试

- `Sources/App.swift`负责菜单栏、登录启动和额度刷新。
- `Sources/Widget.swift`定义原生卡片及 WidgetKit 时间线。
- `Sources/WidgetStore.swift`处理共享快照和额度窗口匹配。
- `Sources/quota.py`调用两家 CLI，查询限额。
- `bash scripts/test.sh`验证窗口重排、缺项、旧快照兼容和快照时间戳。测试不登录账号或调用服务。

项目源码采用 [MIT 许可证](LICENSE)。品牌素材见 [第三方声明](THIRD_PARTY_NOTICES.md)。
