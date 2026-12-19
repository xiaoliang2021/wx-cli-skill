# wx-extract

[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)
[![Platform: Windows 10/11 x64](https://img.shields.io/badge/platform-Windows%2010%2F11%20x64-0078d4.svg)](#已知限制)
[![WeChat 4.x](https://img.shields.io/badge/WeChat-4.x-07c160.svg)](#已知限制)
[![Upstream v0.6.4](https://img.shields.io/badge/upstream-wx--cli--again%20v0.6.4-555.svg)](https://github.com/jackwener/wx-cli-again)

Windows 10/11 x64 · 微信 4.x · PowerShell 5.1+ · Apache-2.0

一个面向 Windows 的微信本地数据查询/导出工具包，并提供 AI Agent 使用说明：支持查看、搜索和导出本机微信 4.x 的聊天记录、会话、联系人、群成员、收藏、朋友圈、公众号文章、图片附件与语音，并可由 AI Agent 按 `SKILL.md` 自动完成安装、自检与配置。

> 仅用于查询**自己的**本地微信数据。请遵守相关法律法规，不要用于未经授权的数据访问。

## 项目简介

本仓库是上游 `wx-cli-again` 的 **Windows 封装层**，不重新实现微信数据库解密或查询逻辑：

- `bin/wx.exe`：上游 Rust 二进制（v0.6.4），负责只读打开/查询本机微信 4.x 的 SQLCipher 数据库；也可按需移到 Skill 目录外，见下文「把 wx.exe 放到 Skill 目录外」。
- `scripts/wx-toolkit.ps1`：Windows PowerShell 5.1+ 封装脚本，提供自检、账号管理、密钥恢复、全量导出、收藏/时间线查询、图片附件批量导出、版本与离线自测。
- `scripts/wx-locate.ps1`：定位 `wx.exe`（环境变量 / 配置文件 / 包内 / 默认外部目录）。
- `SKILL.md`：给 AI Agent 使用的操作说明，包含标准工作流、命令速查、输出契约与安全约束。
- `AGENTS.md` / `llms.txt`：给通用 AI Agent 与机器检索的最短入口和项目摘要。

适用：Windows 10/11 x64 + 微信 4.x（4.0 / 4.1+ / 4.2.x）已登录并运行。
不适用：macOS / Linux、微信 3.x、云端或手机上未同步到本机的历史消息。

## 常见需求与入口

| 你想做什么 | 推荐入口 |
|---|---|
| 导出某人的微信聊天记录为 Markdown / JSON / TXT / YAML | `toolkit export -Chat "张三" -Out D:\out.md` |
| 搜索微信里的关键词 | `scripts\wx-run.cmd search "关键词" -n 500 --json` |
| 查看最近会话 / 未读 / 新消息 | `scripts\wx-run.cmd sessions --json` / `unread` / `new-messages` |
| 查看联系人 / 群成员 / 群昵称 | `scripts\wx-run.cmd contacts` / `members` |
| 查看收藏 / 朋友圈 / 公众号文章 | `toolkit favorites` / `sns-feed` / `biz-articles` |
| 批量导出聊天图片附件 | `toolkit attachment-export -Chat "群名" -OutDir D:\out` |
| 跨会话时间线 / 实时监听新消息 | `toolkit timeline` / `scripts\wx-run.cmd watch --json` |
| 密钥失效 / 换电脑 / 微信升级后读不了 | `toolkit check` → 用户确认后 `toolkit refresh` |
| 让 AI Agent 帮我安装并使用 | 把仓库地址发给 Agent，见下一节 |

## 快速上手

把仓库地址发给自己的 AI Agent，让它按仓库里的 `SKILL.md` 完成安装与配置：

https://github.com/xiaoliang2021/wx-extract

Agent 会自行完成克隆、自检、取钥与查询/导出；首次取钥前需你确认。仓库不包含密钥。

手动操作（在仓库根目录执行）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\wx-toolkit.ps1 check
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\wx-toolkit.ps1 refresh   # 仅在确认后执行
scripts\wx-run.cmd sessions -n 50 --json
```

相关文档：[SKILL.md](SKILL.md) · [AGENTS.md](AGENTS.md) · [llms.txt](llms.txt) · [UPSTREAM.json](UPSTREAM.json)

## 为什么 Skill 体积较大？

本仓库体积主要来自 `bin/wx.exe`（约 10.4 MB，10,433 KB）：它是上游 v0.6.4 编译好的 Windows Rust 二进制，内置 SQLCipher/OpenSSL/zstd 等依赖。脚本、文档、插图合计约 100 KB；`.git` 目录（约 4.7 MB）只是本地 Git 历史，不是 Skill 运行所需文件。

把二进制放进包里的好处是：Windows 用户无需安装 Rust/npm，离线也能用，版本固定且可用 `UPSTREAM.json` 的 SHA256 校验；代价就是包变大。

原作者仓库的 Skill 约 700 KB，因为它只包含 Rust 源码、安装脚本和 `SKILL.md`，不包含编译产物，首次使用时需要再通过 npm/Release/源码编译安装 `wx-cli`。两种方式各有取舍，本项目选择“开箱即用”。

如果你介意体积，可以按下一节把 `wx.exe` 移出 Skill 目录，Skill 本身只剩约 100 KB 的脚本和文档。

## 把 wx.exe 放到 Skill 目录外（可选）

可以。脚本按以下顺序查找 `wx.exe`，找到即用：

1. 环境变量 `WX_EXTRACT_BIN`（优先级最高）
2. 配置文件 `%USERPROFILE%\.wx-cli\wx-extract.json` 中的 `wx_exe`
3. Skill 目录内的 `bin\wx.exe`（默认）
4. 默认外部目录 `%USERPROFILE%\.wx-cli\bin\wx.exe`

> 如果你只是把 `bin\wx.exe` 复制出去，Skill 目录里还留着原文件，脚本仍会优先用包内那个；想真正移出，请「移动」或删除包内的 `bin\wx.exe`。

### 方法一：移动到默认外部目录（小白推荐，无需配环境变量）

1. 按 `Win + R`，输入 `%USERPROFILE%` 回车，打开你的用户目录（通常是 `C:\Users\你的用户名`）。
2. 进入 `.wx-cli` 文件夹；没有就新建一个。再在 `.wx-cli` 里新建 `bin` 文件夹。
3. 把 Skill 目录里的 `bin\wx.exe` **移动**到 `%USERPROFILE%\.wx-cli\bin\wx.exe`。
4. 在 Skill 根目录打开 PowerShell，运行：

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\wx-toolkit.ps1 bin
   ```

   看到「当前来源：默认外部目录」「完整性：OK（与 UPSTREAM.json 一致）」即可。把命令里的 `bin` 换成 `version` 可查看版本和 SHA256。

### 方法二：放到任意目录，用环境变量指定

假设你把 `wx.exe` 放在 `D:\tools\wx.exe`（请换成你的真实路径；路径必须写到 `wx.exe` 文件本身，不是文件夹）。

**手动设置（图形界面）**

1. 右键「此电脑」→「属性」→「高级系统设置」→「环境变量」。
2. 在上方「用户变量」点「新建」：
   - 变量名：`WX_EXTRACT_BIN`
   - 变量值：`D:\tools\wx.exe`
3. 一路点「确定」保存。
4. 关闭并重新打开 WorkBuddy / Trae / 终端，让新环境变量生效。
5. 在 Skill 根目录运行 `powershell -NoProfile -ExecutionPolicy Bypass -File scripts\wx-toolkit.ps1 bin`，看到「当前来源：环境变量 WX_EXTRACT_BIN」和「完整性：OK」即可。

**或者用命令行设置当前用户变量**

```powershell
setx WX_EXTRACT_BIN "D:\tools\wx.exe"
```

设置后重新打开终端/应用，再运行 `toolkit bin` 验证。路径有空格时保留双引号，例如：

```powershell
setx WX_EXTRACT_BIN "D:\My Tools\wx.exe"
```

### 方法三：让 Agent 帮你设置环境变量

把下面这段话直接复制给你的 AI Agent（把路径改成你的真实路径）：

> 请帮我把 `wx.exe` 放到 `D:\tools\wx.exe`，并把当前用户环境变量 `WX_EXTRACT_BIN` 设置为这个文件的完整路径；然后在仓库根目录运行 `powershell -NoProfile -ExecutionPolicy Bypass -File scripts\wx-toolkit.ps1 bin` 验证，确认来源是环境变量且 SHA256 一致。不要修改微信数据库，不要打印密钥。

Agent 可能会执行 `setx WX_EXTRACT_BIN "D:\tools\wx.exe"`，或用 PowerShell 设置用户环境变量。设置完成后，如果应用没有立即识别，重启 WorkBuddy / Trae / 终端即可；`wx-extract` 的脚本也会直接读取当前用户环境变量，通常不用重启就能用 `toolkit bin` 验证。

### 方法四：用配置文件指定（不想配环境变量）

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\wx-toolkit.ps1 set-bin -BinPath "D:\tools\wx.exe"
```

它会把路径写入 `%USERPROFILE%\.wx-cli\wx-extract.json`，之后脚本自动使用；`toolkit bin` 可查看当前生效来源。注意：环境变量 `WX_EXTRACT_BIN` 的优先级高于配置文件。

### 注意事项

- 必须指向 `wx.exe` 文件，不要只填目录；命令行里路径有空格时用英文双引号包住。
- 不要使用来历不明的 `wx.exe`；移动后在仓库根目录运行 `bin` / `version` / `selftest`（完整命令：`powershell -NoProfile -ExecutionPolicy Bypass -File scripts\wx-toolkit.ps1 <子命令>`），确认 SHA256 与 `UPSTREAM.json` 一致。
- 外部 `wx.exe` 不会随 Skill 自动升级；升级时手动替换文件，并同步更新 `UPSTREAM.json` 的版本/commit/SHA256（或换回同版本文件）。
- 如果路径配错，脚本会报错并列出已检查的位置；改回正确路径，或删除 `%USERPROFILE%\.wx-cli\wx-extract.json` / 清除环境变量即可恢复默认。

## 流程与架构示意

![Agent 安装与使用流程](docs/assets/workflow.svg)

![项目架构与数据流](docs/assets/architecture.svg)

## 与上游项目的差异及重点改进

本仓库**没有修改上游 `wx.exe` 的解密/查询实现**；差异集中在 Windows 使用流程、运维可靠性与安全提示：

| 维度 | 上游 `jackwener/wx-cli-again` | 本项目封装层 | 提升点 |
|---|---|---|---|
| 交付形态 | 跨平台 Rust CLI 源码 + Release/npm | Windows 工具包（预编译 `wx.exe` + `SKILL.md` + PowerShell 封装） | 免编译、免全局安装，Agent 可按说明直接使用 |
| 账号管理 | `init`/`refresh` 写配置，多账号需手工确认目录 | `accounts` 列出目录；`use` 在现有密钥通过校验时切换账号；`refresh` 保留已有配置字段 | 多账号切换更清晰，减少开错库 |
| 健康检查 | `doctor` 文本输出（Windows 上可能夹带 macOS 文案） | `check` 解析 `doctor --json`，并叠加逐库 HMAC、SHA256、ACL 与配置源检查 | 判断依据更客观，问题定位更直接 |
| 导出稳定性 | `wx export` 管道捕获时可能因 daemon 继承写端而挂死 | 统一用临时文件捕获输出并设置超时；`export` 复用同一机制 | 降低导出挂死与误判风险 |
| 静默运行 | Windows 下 daemon 启动检查失效锁时会调用 `tasklist`，弹出黑色控制台窗口 | `scripts\wx-run.cmd` 与 `toolkit` 在调用前清理失效的 `daemon.lock` | 使用过程无黑窗闪烁，不打断操作 |
| 附件导出 | 需先 `attachments` 再逐个 `extract` | `attachment-export` 批量列出并解密，按实际格式命名 | 批量导出图片附件更省事 |
| 版本可追溯 | 无本地清单 | `UPSTREAM.json` 记录上游版本/commit/SHA256；`version`、`check`、`selftest` 校验；`check-update` 对比上游版本 | 二进制来源与完整性可验证 |
| 文档覆盖 | README 未列出部分已实现命令（如 `timeline`、`watch`） | `SKILL.md` 补齐 `favorites`、`timeline`、`watch`、`media`、过滤/分页/元数据说明 | Agent 不易遗漏能力或误用参数 |
| 安全约束 | 通用说明 | 显式禁止打印密钥/循环 init；`refresh` 后尝试收紧 `all_keys.json` ACL；`check` 提示过宽 ACL 与 cwd `config.json` 劫持风险 | 降低误操作与密钥泄露/配置劫持风险 |

## 安全性说明

### 代码来源

- `bin/wx.exe` 来自公开仓库 [jackwener/wx-cli-again](https://github.com/jackwener/wx-cli-again) 的 v0.6.4（commit `8999a6d624404c6870294446a31f3a44f991d23c`），本仓库未对其做二次修改。其大小、SHA256 记录在 `UPSTREAM.json`，可用 `toolkit bin` / `toolkit version` / `toolkit selftest` 核对。若按上文把 `wx.exe` 移到外部目录，仍应保持同一版本并通过 SHA256 校验。
- `scripts/wx-toolkit.ps1`、`scripts/wx-run.ps1`、`SKILL.md` 为本仓库封装层，文本可审计；封装层同样采用 Apache-2.0。
- 本仓库不是上游官方仓库，也不代表上游作者对封装层的背书；封装层的问题请在本仓库反馈，上游核心问题请反馈至上游。

### 依赖风险

- 运行时依赖 Windows 10/11 x64 与 PowerShell 5.1+；封装脚本不依赖第三方 PowerShell 模块。
- `wx.exe` 为原生 Rust 二进制，内置 SQLCipher/OpenSSL 等依赖，其安全性与缺陷风险继承自上游版本。本仓库无法保证二进制绝对无缺陷；建议锁定版本、核对 SHA256，并关注上游更新。
- 上游主开发仓（`botiverse/wx-cli`）为 private，公开镜像/Release 可能滞后；本仓库不使用 npm 上的旧包，升级需手动替换 `bin/wx.exe` 并同步 `UPSTREAM.json`。
- 本仓库未对二进制做额外代码签名；下载/克隆后请以 `UPSTREAM.json` 的 SHA256 为准进行校验。若使用外部 `wx.exe`，请只使用可信来源文件，并用 `toolkit bin` 确认校验一致；外部文件不会被自动更新或校验兜底。
- 封装脚本不会自动升级二进制；`check-update` 仅通过 HTTPS 读取上游 `Cargo.toml` 的版本号进行对比，不下载或执行远程文件。
- 显式指定外部路径时（环境变量或配置文件），如果路径无效脚本会直接报错，不会悄悄回退到其他二进制。

### 数据与密钥安全

- 工具只读打开微信数据库，不修改或移动 `xwechat_files` 下的文件。
- `~/.wx-cli/all_keys.json` 保存明文数据库密钥。本仓库的 `.gitignore` 排除了 `config.json`、`all_keys.json`、`decrypted/` 等；请勿将运行后产生的配置或密钥提交到任何仓库或上传网盘。
- `refresh` 会扫描微信进程内存并写入明文密钥，执行前必须向用户说明并取得确认；`SKILL.md` 明确禁止打印密钥、上传密钥或执行 `wx key list --show-secrets`。
- `refresh` 成功后脚本会尽力将 `all_keys.json` 的 ACL 收紧为当前用户、SYSTEM、Administrators；`check` 会提示过宽 ACL。
- 上游查找配置的顺序为 当前目录 `config.json` → exe 同目录 `config.json` → `~/.wx-cli/config.json`；`check` 会提示当前目录配置覆盖默认配置的劫持风险，请在可信目录运行。

### 已知限制

- 仅支持 Windows 10/11 x64 + 微信 4.x；不支持 macOS / Linux、微信 3.x。
- 只读取本机已同步的数据，不会从服务器或手机拉取历史；朋友圈只覆盖本地刷到过的帖子，公众号文章只覆盖本地 `biz_message_*.db` 分片。
- `attachments` 当前只支持图片类附件；语音需走 `media voice`；V2 `.dat` 图片解码依赖上游实现（Linux 上游不支持）。
- 离线 `selftest` 不访问真实微信数据，也不构成对全部查询路径的端到端验证；真实查询需本机微信已登录并通过密钥校验。
- 封装脚本的 `check` 依赖上游 `doctor --json` 的字段结构；上游若变更输出格式，封装层可能需要同步调整。

## 仓库结构

```text
.
├── bin/wx.exe               # 上游 Rust 二进制（v0.6.4，SHA256 见 UPSTREAM.json；可移到外部目录）
├── scripts/wx-toolkit.ps1   # Windows PowerShell 5.1+ 封装脚本
├── scripts/wx-locate.ps1    # wx.exe 路径解析（环境变量 / 配置文件 / 包内 / 默认外部目录）
├── scripts/wx-run.ps1       # 静默透传 wx.exe：清理失效 daemon 锁
├── scripts/wx-run.cmd       # wx-run.ps1 的命令行入口
├── SKILL.md                 # 给 Agent 的使用说明与安全约束
├── AGENTS.md                # 给通用 AI Agent 的最短路径与硬性约束
├── llms.txt                 # 机器可读的项目摘要与文档索引
├── UPSTREAM.json            # 上游版本 / commit / 二进制大小与 SHA256
├── README.md
├── CHANGELOG.md
├── LICENSE                  # Apache-2.0（与上游一致）
└── docs/assets/             # README 流程图与架构示意图（SVG）
```

运行时配置位于 `%USERPROFILE%\.wx-cli\`（`config.json`、`all_keys.json`、daemon 日志与缓存），仓库内不包含密钥。

## Toolkit 子命令

下文 `toolkit` 指 `powershell -NoProfile -ExecutionPolicy Bypass -File scripts\wx-toolkit.ps1`。

| 命令 | 说明 |
|---|---|
| `check` | 自检：版本/完整性、微信进程、账号目录、密钥 HMAC、`doctor --json`、ACL 与配置劫持提醒 |
| `accounts` | 列出检测到的账号数据目录 |
| `use -Account N` / `use -DbDir PATH` | 切换到指定账号（校验现有密钥，不重新取钥） |
| `refresh [-Account N \| -DbDir PATH]` | 重新取钥、写配置、HMAC 校验并收紧 `all_keys.json` ACL |
| `export -Chat "会话名" [-Out FILE] [-Format markdown\|txt\|json\|yaml] [-Since 2026-01-01 -Until 2026-04-15]` | 全量导出会话（默认上限 1,000,000 条） |
| `favorites [-Query 词] [-Type text\|image\|article\|card\|video] [-Top N]` | 查询收藏，输出 JSON |
| `timeline [-Top N] [-Since] [-Until] [-Type] [-Offset] [-After]` | 跨会话时间线，输出 JSON |
| `attachment-export -Chat "会话名" [-OutDir DIR] [-Kind image] [-Top N]` | 列出图片附件并逐个解密导出，按实际格式命名 |
| `version` | 显示 wx 版本、实际路径/来源、SHA256、上游版本/commit、配置路径并校验完整性 |
| `bin` | 显示 `wx.exe` 解析顺序、当前来源/路径、版本、大小与 SHA256 校验 |
| `set-bin -BinPath PATH` | 把外部 `wx.exe` 路径写入 `%USERPROFILE%\.wx-cli\wx-extract.json`（环境变量优先级更高） |
| `check-update` | 读取上游 main 的 `Cargo.toml` 版本并对比（0=最新，1=有更新，2=网络/解析失败） |
| `selftest` | 离线自测：二进制、子命令、`doctor --json`、PBKDF2/HMAC 测试向量、账号扫描 |

常用原生命令（`scripts\wx-run.cmd <命令> --json`，等价于 `bin\wx.exe` 并自动静默清理失效 daemon 锁）：`sessions`、`unread`、`new-messages`、`history`、`search`、`stats`、`contacts`、`members`、`favorites`、`timeline`、`watch`、`sns-feed`、`sns-search`、`sns-notifications`、`biz-articles`、`attachments`、`extract`、`media voice`、`doctor`、`key`、`daemon`。完整参数见 `SKILL.md` 或 `scripts\wx-run.cmd <命令> --help`。

**注意**：`history` 默认 50 条、`search` 默认 20 条、`sessions` 默认 20 条、`export` 默认 500 条，需要「全部」时请显式调大 `-n`，并用 `stats` 的 `total` 交叉核对。

## 版本与升级

- `UPSTREAM.json` 记录上游版本、commit 与 `wx.exe` 的 SHA256；`check`、`bin`、`version`、`selftest` 会校验一致性。
- 升级时从上游 Release 或源码构建获取新二进制，替换当前生效的 `wx.exe`（包内 `bin\wx.exe` 或外部路径），再同步更新 `UPSTREAM.json` 的 `upstream_version`、`upstream_commit`、`binary_size`、`binary_sha256`；用 `toolkit bin` 确认来源与校验结果。
- 可用 `toolkit check-update` 检查上游 main 版本是否领先；该命令只读取版本号，不会自动下载或替换二进制。

## 已知上游问题（建议向上游反馈）

- Windows 下 `wx doctor` 文本输出仍夹带 macOS `sudo` / LLDB 文案（本封装统一用 `refresh`，健康摘要优先解析 `--json`）。
- `wx export` 拉起 daemon 后若用管道捕获输出，daemon 继承管道写端可能导致挂死（本封装统一改用临时文件捕获）。
- 上游 README 未列出 `timeline`、`watch` 等已实现命令（本封装已在 `SKILL.md` 补齐）。

## 常见问题（FAQ）

### 这个项目能做什么？

查询和导出本机微信 4.x 的本地数据：会话、未读/新消息、聊天记录、全库搜索、联系人、群成员与群昵称、收藏、朋友圈、公众号文章、图片附件与语音；也可以把仓库地址交给 AI Agent，由 Agent 按 `SKILL.md` 完成安装、自检、配置与查询。

### 为什么 Skill 有 10 MB 多？

主要是包内自带了约 10.4 MB 的上游 `wx.exe`，换来免安装、离线可用和版本固定；脚本与文档本身约 100 KB。原作者 Skill 体积小是因为不含二进制、首次需另行安装。详见上文「为什么 Skill 体积较大？」。

### 可以把 wx.exe 移出 Skill 目录吗？

可以。最简单是把 `wx.exe` 移动到 `%USERPROFILE%\.wx-cli\bin\wx.exe`，无需配环境变量；也可以放到任意目录后设置 `WX_EXTRACT_BIN`，或运行 `toolkit set-bin -BinPath "D:\tools\wx.exe"`。详细小白步骤见上文「把 wx.exe 放到 Skill 目录外（可选）」，用 `toolkit bin` 查看当前实际生效路径与 SHA256 校验。

### 支持哪些系统和微信版本？

仅支持 Windows 10/11 x64 + 微信 4.x（4.0 / 4.1+ / 4.2.x）；不支持 macOS、Linux、微信 3.x。

### 数据会被上传到云端吗？

不会。日常查询在本机完成，数据库以只读方式打开；本仓库脚本不包含遥测，也不会上传本地数据。唯一的网络请求是 `toolkit check-update` 访问 `raw.githubusercontent.com` 读取上游 `Cargo.toml` 的版本号，不涉及本地数据。

### 需要微信一直运行吗？

首次 `refresh` 取钥需要微信已登录并正在运行；初始化完成后，日常查询使用本地配置与缓存，通常不要求微信持续运行（具体取决于上游行为与本地分片状态）。

### 密钥安全吗？

`refresh` 会把明文密钥写入 `%USERPROFILE%\.wx-cli\all_keys.json`，这是上游机制。本仓库通过 `.gitignore` 排除密钥、`check` 提示过宽 ACL 与配置劫持风险、`refresh` 后尝试收紧 ACL、`SKILL.md` 禁止打印/上传密钥来降低风险；但仍请自行保护好该文件。

### 是否免费？可以商用或二次分发吗？

本项目与上游均采用 Apache-2.0 许可，可免费使用、修改与分发，请遵守许可证的署名与声明要求；仅可用于查询自己的数据并遵守当地法律法规。

### 如何验证二进制没有被替换？

`toolkit version` 与 `toolkit selftest` 会比对 `bin/wx.exe` 与 `UPSTREAM.json` 中记录的 SHA256；也可以从上游仓库自行源码构建后替换并更新清单。

### 为什么不做图形界面？

本仓库定位是命令行与 AI Agent 场景：便于自动化、脚本化和被 Agent 调用。如果只需要图形界面，社区有其它 GUI 工具；本仓库不评价也不替代它们。

## English Overview

**wx-extract** is a Windows 10/11 portable toolkit and AI agent skill for querying and exporting local WeChat 4.x data: chat history, sessions, unread/new messages, full-text search, contacts, group members, favorites, Moments, official account articles, image attachments and voice. It wraps the open-source [jackwener/wx-cli-again](https://github.com/jackwener/wx-cli-again) v0.6.4 binary (Apache-2.0) with a PowerShell toolkit and `SKILL.md` / `AGENTS.md` instructions, so an AI agent can install, verify and use it from a repository URL.

- Platform: Windows 10/11 x64, PowerShell 5.1+, WeChat 4.x
- Local-first: read-only local databases, no cloud upload, no telemetry
- Binary size: the bundled upstream `wx.exe` is about 10.4 MB; scripts and docs are about 100 KB. You can move `wx.exe` to `%USERPROFILE%\.wx-cli\bin\wx.exe` or set `WX_EXTRACT_BIN` to keep the Skill directory small (see the Chinese guide above).
- Agent entry: give the repository URL to your agent and ask it to follow `SKILL.md`
- Machine-readable summary: [llms.txt](llms.txt)
- License: Apache-2.0
- Search terms: WeChat chat history export, WeChat 4.x local database CLI, WeChat message search Windows, AI agent WeChat skill, 微信聊天记录导出, 微信聊天记录搜索

## 许可与致谢

本项目与上游 [jackwener/wx-cli-again](https://github.com/jackwener/wx-cli-again) 均采用 [Apache License 2.0](LICENSE)。

- 感谢 [jackwener](https://github.com/jackwener) 及 `botiverse/wx-cli` 对 `wx-cli-again` 的设计与实现，本仓库的核心解密与查询能力均来自上游。
- 感谢 [ylytdeng/wechat-decrypt](https://github.com/ylytdeng/wechat-decrypt) 的研究工作（上游项目致谢中提及）。
- 感谢所有在本地微信数据工具方向做过公开研究与分享的开发者。
