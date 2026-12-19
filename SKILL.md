---
name: wx-extract
description: "从本机微信 4.x 数据库查询/导出聊天记录、会话、联系人、群成员、收藏、跨会话时间线、朋友圈、公众号文章与图片附件（Windows 版，含密钥自检、账号切换与一键恢复）。用户提到查微信聊天记录、导出某人的消息、微信搜索、会话列表、微信密钥失效/刷新、微信升级后读不了数据时使用。"
---

# wx-extract（Windows · 微信 4.x 本地数据工具包）

## 这是什么

一个免安装的 Windows 微信本地数据工具包：`scripts\wx-run.cmd`（由上游 `jackwener/wx-cli-again` v0.6.4 源码构建）负责解密并查询本机微信数据库，`scripts\wx-toolkit.ps1` 负责自检、账号切换、密钥刷新、全量导出、附件批量导出、版本校验与离线自测。
包内自带约 10.4 MB 的 `wx.exe` 以支持免安装/离线使用；如果用户介意体积，可把 `wx.exe` 移到 Skill 目录外（见下文「二进制位置」），脚本会自动定位。
**你（agent）只需要按下面的流程调用它，不要自己写代码解密数据库。**

适用：Windows 10/11 x64 + 微信 4.x（含 4.0 / 4.1+ / 4.2.x）已登录且正在运行。
不适用：macOS / Linux、微信 3.x、云端或手机上未同步到本机的历史消息。

## 触发场景（Triggers）

当用户提到以下需求时使用本 Skill：

- 微信聊天记录 / 导出微信消息 / 聊天记录备份 / 微信消息搜索
- 微信会话列表 / 未读消息 / 新消息 / 跨会话时间线 / 实时监听新消息
- 微信联系人 / 群成员 / 群昵称
- 微信收藏 / 朋友圈 / 公众号文章 / 图片附件 / 语音
- 微信 4.x 本地数据库 / 密钥失效 / 刷新密钥 / 换电脑 / 微信升级后读不了数据
- wechat history / export / search / contacts / favorites / wx-extract

## 定位包目录

所有命令都**以包根目录为当前工作目录**执行。若用户未告知路径，先搜索 `wx-toolkit.ps1` 或 `scripts\wx-run.cmd`。
下文 `wx` 指 `scripts\wx-run.cmd`（`wx.exe` 的静默透传包装，调用前自动清理失效的 `daemon.lock`，避免 Windows 弹出黑色控制台窗口），`toolkit` 指：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\wx-toolkit.ps1 <命令>
```

**不要依赖 PATH 里的全局 wx**（可能版本不同）；**不要直接调用 `wx.exe`（包内或外部）**，否则 daemon 启动时可能闪出黑色控制台窗口。

### 二进制位置

`wx.exe` 不一定会留在包内 `bin\`。脚本按以下顺序解析（`toolkit bin` 可查看实际生效路径与校验）：

1. 环境变量 `WX_EXTRACT_BIN`
2. `%USERPROFILE%\.wx-cli\wx-extract.json` 的 `wx_exe`
3. 包内 `bin\wx.exe`
4. 默认外部目录 `%USERPROFILE%\.wx-cli\bin\wx.exe`

- 用户想减小 Skill 目录体积时，可把 `wx.exe` **移动**到 `%USERPROFILE%\.wx-cli\bin\wx.exe`（无需环境变量），或放到任意目录后设置 `WX_EXTRACT_BIN` / 运行 `toolkit set-bin -BinPath "D:\tools\wx.exe"`。
- 只把文件复制出去但包内原文件还在时，仍优先用包内文件；需要移动或删除包内 `bin\wx.exe`。
- 显式配置（环境变量/配置文件）指向无效路径时脚本会直接报错，不会静默回退；不要下载或使用来历不明的 `wx.exe`，移动后先 `toolkit bin` 确认 SHA256 与 `UPSTREAM.json` 一致。
- 外部 `wx.exe` 不会随 Skill 自动升级；升级时替换文件并同步 `UPSTREAM.json`。

## 绝对禁止（重要）

- **不要**把 `~\.wx-cli\all_keys.json` 的内容打印给用户、写进日志、或上传到任何地方；不要运行 `wx key list --show-secrets`。
- **不要**在未向用户说明并取得确认的情况下执行 `refresh` / `wx init --force`：它会只读扫描微信进程内存，并把明文密钥写入 `~\.wx-cli\all_keys.json`。
- **不要**修改或移动 `xwechat_files` 里的数据库文件；工具是只读打开。
- **不要**循环执行 `wx init --force`：失败时先 `check` 定位，再 `accounts` 确认账号目录。
- **不要**降级微信、不要 DLL 注入、不要重装/重新登录微信。
- 在 Windows 上 `--hook-seconds` 是 macOS 的 LLDB hook 参数，**Windows 无效，不要照做**。

## 标准工作流

1. **先自检**：`toolkit check`
   - 看到「结论：当前可用」→ 直接进第 3 步。
   - 显示「未初始化」/「密钥校验失败」/「db_dir 已失效」→ 进第 2 步。
2. **恢复密钥**（**敏感动作，先向用户说明并取得确认再执行**）：`toolkit refresh`
   - 多账号时先 `toolkit accounts`，再 `toolkit refresh -Account N`（或 `-DbDir "D:\...\db_storage"`）。
   - 恢复后重新 `toolkit check` 确认。
3. **查询**：`scripts\wx-run.cmd <命令> --json`（`--json` 便于解析；默认是 YAML）。
4. **全量导出**：`toolkit export -Chat "会话名" -Out "D:\out.md"`（内部已把条数上限拉到 1,000,000，并规避管道挂死）。
5. **其他常用封装**：收藏用 `toolkit favorites`，跨会话时间线用 `toolkit timeline`，图片附件批量导出用 `toolkit attachment-export`，切换账号用 `toolkit use -Account N`。

> 判断密钥是否真有效，**只看 `check` 里的逐库 HMAC 校验是否 N/N 通过**，不要用「命令有没有报错」判断。

## 命令速查

| 目的 | 命令 |
|---|---|
| 全面自检 | `toolkit check` |
| 列出账号目录 | `toolkit accounts` |
| 切换账号（不重新取钥） | `toolkit use -Account N`（或 `-DbDir PATH`） |
| 重新取钥 + 重建配置 | `toolkit refresh [-Account N \| -DbDir PATH]` |
| 版本 / 完整性校验 | `toolkit version` |
| 查看 wx.exe 实际路径/来源 | `toolkit bin` |
| 指定外部 wx.exe 路径 | `toolkit set-bin -BinPath "D:\tools\wx.exe"` |
| 检查上游新版本 | `toolkit check-update` |
| 离线自测 | `toolkit selftest` |
| 全量导出会话 | `toolkit export -Chat "会话名" -Out "D:\out.md" [-Format markdown\|txt\|json\|yaml] [-Since 2026-01-01 -Until 2026-04-15]` |
| 会话列表 | `scripts\wx-run.cmd sessions -n 50 --json` |
| 未读 / 新消息 | `scripts\wx-run.cmd unread --json` / `scripts\wx-run.cmd new-messages --json` |
| 聊天记录 | `scripts\wx-run.cmd history "张三" -n 100000 --json` |
| 全库搜索 | `scripts\wx-run.cmd search "关键词" -n 500 --json` |
| 跨会话时间线 | `toolkit timeline -Top 50 [-Since 2026-01-01 -Until 2026-04-15] [-Type text]` / `scripts\wx-run.cmd timeline -n 50 --json` |
| 实时监听新消息 | `scripts\wx-run.cmd watch --interval 1500 --json`（长驻前台，Ctrl+C 结束） |
| 统计总条数 | `scripts\wx-run.cmd stats "张三" --json` |
| 联系人 / 群成员 | `scripts\wx-run.cmd contacts --query "李" --json` / `scripts\wx-run.cmd members "群名" --json` |
| 收藏 | `toolkit favorites [-Query 词] [-Type text\|image\|article\|card\|video] [-Top N]` |
| 按日期过滤 | `--since 2026-01-01 --until 2026-04-15` |
| 朋友圈 | `scripts\wx-run.cmd sns-feed --json` / `sns-search "词" --json` / `sns-notifications --json` |
| 公众号文章 | `scripts\wx-run.cmd biz-articles -n 50 --json` |
| 图片附件列表 | `scripts\wx-run.cmd attachments "群名" --kind image --json` → `scripts\wx-run.cmd extract <id> -o out.jpg` |
| 图片附件批量导出 | `toolkit attachment-export -Chat "群名" -OutDir "D:\out" [-Top N] [-Since 2026-01-01 -Until 2026-04-15]` |
| 语音导出 | `scripts\wx-run.cmd media voice <svr_id> -o out.silk` |
| 诊断 / 密钥清单 | `scripts\wx-run.cmd doctor --json` / `scripts\wx-run.cmd key list --json` |
| daemon 管理 | `scripts\wx-run.cmd daemon status\|stop\|logs` |

**「全部」必须显式调大 `-n`**：`history` 默认 50、`search` 默认 20、`sessions` 默认 20、`export` 默认 500，不加会静默截断。用 `stats` 的 `total` 交叉核对。

**不要用管道/捕获 stdout 的方式直接调用 `bin\wx.exe export`**：daemon 会继承管道写端导致进程挂住。统一用 `toolkit export` 或 `scripts\wx-run.cmd export`（内部已改为临时文件捕获）。

## 过滤、分页与元数据

- `history` / `timeline` / `search` / `attachments` 支持 `--type`：`text|image|voice|video|card|sticker|location|link|file|appmsg|call|system|revoke|数字code`。
- `history` / `timeline` 支持 `--since` / `--until` / `--offset`；深分页优先用 `--after` 游标（通常传上一页最旧 timestamp）。
- `--with-meta` 返回更重的 freshness/source 元数据（如 `per_shard_latest`、`cache_mode_per_shard`）；`--debug-source` 额外暴露 `shard_paths`。
- `favorites` 返回裸数组（无 `meta`）；`timeline` 返回 `{"messages": [...], "meta": ...}`；`attachments` 返回 `{"attachments": [...], "meta": ...}`。

## 输出契约（上游原生，专为 agent 设计）

`sessions` / `unread` / `history` / `search` / `new-messages` / `stats` / `timeline` / `attachments` 的 stdout 是 wrapper（`timeline` 的数组字段是 `messages`，`attachments` 是 `attachments`；`favorites` 例外，为裸数组）：

```json
{"messages": [], "meta": {"status": "ok", "unknown_shards": [], "chat_latest_timestamp": 0, "session_last_timestamp": 0}}
```

- `meta.status = ok` → 结果可信
- `possibly_stale_unknown_shards` / `possibly_stale` → 有新分片或可能漏消息 → 跑 `toolkit refresh` 补齐密钥
- `windowed` → 本次是过滤后的局部视图，别当全量最新状态
- `chat_type`：`private` / `group` / `official_account` / `folded`，用于分流
- 群消息身份：`sender_username`（稳定 wxid）/ `sender_contact_display` / `sender_group_nickname`；展示优先用 `display`
- 引用消息（`type=57`）展开为两行，第二行以 `↳` 开头
- `--with-meta` 额外返回 `per_shard_latest` / `cache_mode_per_shard`；`--debug-source` 再暴露 `shard_paths`

## Windows 与版本注意事项

- **微信 4.1+ / 4.2.x 密钥**：0.6.4 已原生支持内存中 32 字节循环 XOR 混淆的 `x'<key><salt>'` 模式，`refresh` 直接走 `wx init --force`，不需要降级微信或第三方取钥脚本。
- **权限**：普通用户通常即可读取微信进程内存；若 `refresh` 报无法打开进程/读取失败，再让用户以管理员身份打开 PowerShell 重试，并排查安全软件拦截。
- **`wx doctor` 的通用文案**：它可能提示 `sudo wx key extract --hook-seconds 90` 或「本机 GUI Terminal」等 macOS 文案，Windows 上忽略，统一用 `toolkit refresh`。
- **多账号**：`accounts` 列出目录；`use -Account N` 可在现有密钥通过校验时直接切换账号目录（不重新取钥）；`refresh` 会重新扫描并把选定目录写入 `~\.wx-cli\config.json`，避免开错库。换电脑后不要拷 `~\.wx-cli`，直接 `refresh` 自动检测。
- **配置文件位置**：`C:\Users\<你>\.wx-cli\`（`config.json`、`all_keys.json`、daemon 日志与缓存）。包内不含任何密钥，可放心拷贝。注意上游查找顺序为 cwd → exe 目录 → `~/.wx-cli/`，在不可信目录运行前先看 `check` 的配置源提醒。
- **版本与完整性**：`UPSTREAM.json` 记录上游版本、commit 与 `wx.exe` SHA256；`toolkit bin` / `toolkit version` / `check` / `selftest` 会校验，并显示实际路径来源。`toolkit check-update` 对比上游 main 的 `Cargo.toml` 版本。
- **权限收紧**：`refresh` 成功后会自动把 `all_keys.json` ACL 收紧为当前用户 / SYSTEM / Administrators；`check` 会提示过宽 ACL。
- **daemon 首次查询才启动**：`daemon socket` 相关报错在第一次查询前属正常；无响应时 `scripts\wx-run.cmd daemon stop` 后任意查询会自动重启。
- 运行时放在中文路径没问题；`scripts\` 请保持在包内相对位置。`wx.exe` 可在包内 `bin\`，也可按上文解析顺序放在外部路径（含空格的路径请用英文双引号）。

## 已知边界与坑

- 只读本机数据库，不会从服务器或手机拉历史；更早记录没同步到这台电脑就查不到。
- 包内 `bin\wx.exe` 约 10.4 MB；移除后请确保默认外部目录或显式配置的外部路径仍有同一版本 `wx.exe`，否则所有查询/自检会报路径错误。
- `[语音]` / `[图片]` 只是占位文本，不是附件文件。需要附件走 `wx attachments` → `wx extract`；语音走 `wx media voice`。
- V2 `.dat` 图片解码：Windows/macOS 自动；Linux 上游不支持。
- 朋友圈只覆盖本地刷到过的帖子；公众号文章只覆盖本地 `biz_message_*.db` 分片。
- `all_keys.json` 是明文密钥，不要外传/上传网盘；`wx init --force` 直接写入该文件，不产生临时密钥文件。
- 上游已知问题：Windows 下 `wx doctor` 文本仍夹带 macOS `sudo`/LLDB 文案（忽略，统一用 `toolkit refresh`，健康摘要优先解析 `--json`）；`wx export` 管道捕获会挂死（统一用 `toolkit export` 或 `scripts\wx-run.cmd`）；daemon 启动时若存在失效的 `daemon.lock`，上游会用 `tasklist` 检查并弹出黑色控制台窗口（统一用 `scripts\wx-run.cmd` / `toolkit`，它们会先清理失效锁）；上游 README 未列出 `timeline`/`watch` 等命令，本 Skill 已补齐。

## 失效速查

| 现象 | 动作 |
|---|---|
| `check` 显示未初始化 / 密钥校验失败 | `toolkit refresh`（先征得用户同意） |
| `check` 提示 `wx.exe` 缺失或路径解析失败 | 运行 `toolkit bin` 查看检查过的路径；确认包内 `bin\wx.exe`、默认外部 `%USERPROFILE%\.wx-cli\bin\wx.exe`，或修正 `WX_EXTRACT_BIN` / `toolkit set-bin` |
| `check` 提示 `wx.exe` 与 `UPSTREAM.json` SHA256 不一致 | 核对是否替换过二进制；同步更新 `UPSTREAM.json` 或放回正确版本 |
| `check` 提示当前目录 `config.json` 覆盖默认配置 | 换到可信目录运行或删除该文件；必要时检查 `config.json` 内容 |
| `check` 提示 `all_keys.json` ACL 过宽 | 运行 `toolkit refresh` 或手动收紧 ACL（仅当前用户/SYSTEM/Administrators） |
| 换了一台电脑 | `toolkit refresh`（自动检测新账号目录） |
| 微信升级后 `refresh` 匹配 0 个 | 确认微信正在运行且已登录；`accounts` 确认账号目录；让微信产生一条新消息后重试 |
| 账号选错 | `toolkit accounts` → `toolkit use -Account N`（密钥已覆盖时）或 `toolkit refresh -Account N` |
| 导出只有几条 | 不要依赖默认 `-n`；用 `toolkit export` 或显式传大 `-n`，并用 `stats` 核对总数 |
| 需要批量导出图片附件 | `toolkit attachment-export -Chat "会话名" -OutDir "D:\out"` |
| daemon 无响应 | `scripts\wx-run.cmd daemon stop` 后重试 |
| 仍失败 | 不要反复重试；向用户报告 `check` 输出与 `wx doctor --json` 结果 |
