# Changelog

本文件记录本地 Skill 封装层的变更；`bin/wx.exe` 的上游版本与校验值见 `UPSTREAM.json`。

## 0.6.4-local.4 — 2026-12-18

### 文档

- 精简 README 快速上手：移除示例提示词、分步说明与示例输出，改为直接操作指引。

## 0.6.4-local.3 — 2026-12-18

### 可发现性（SEO / GEO）

- README 增加徽章、常见需求入口表、AI / Agent 入口、FAQ 与 English Overview，补充中英文检索关键词与直接问答内容。
- 新增 `AGENTS.md`：给通用 AI Agent 的最短路径与硬性约束。
- 新增 `llms.txt`：机器可读的项目摘要、核心事实、文档索引与常用入口。
- `SKILL.md` 增加触发场景（Triggers），覆盖中英文常见检索词。
- 配置 GitHub 仓库描述与 topics，并发布版本标签，便于用户与 AI 检索。

## 0.6.4-local.2 — 2026-12-18

### 文档

- 重写 `README.md`：补充项目简介、来源与授权、对上游作者的感谢、安全性说明（代码来源 / 依赖风险 / 已知限制）、与上游差异及改进说明、Agent 使用教程。
- 新增 `docs/assets/workflow.svg` 与 `docs/assets/architecture.svg` 两张流程/架构示意图并在 README 中引用。
- 修正上游文档覆盖描述：上游 README 已包含 `favorites`，未列出的是 `timeline`、`watch` 等。

## 0.6.4-local.1 — 2026-12-18

### 新增

- `scripts/wx-toolkit.ps1` 新增子命令：`use`（切换账号）、`favorites`、`timeline`、`attachment-export`、`version`、`check-update`、`selftest`。
- 新增 `UPSTREAM.json`，记录上游仓库、版本、commit 与 `wx.exe` SHA256；`version` / `check` / `selftest` 会校验完整性。
- 新增 `README.md`、`CHANGELOG.md`、`.gitignore`、`LICENSE`（Apache-2.0）。
- `SKILL.md` 补齐 `favorites`、`timeline`、`watch`、`media`、`--type`、`--after`、`--offset`、`--with-meta` 等能力说明。

### 改进

- 统一通过临时文件捕获 `wx.exe` 输出，避免 daemon 继承管道写端导致挂死；`export` 复用同一机制。
- `check` 改用 `wx doctor --json` 解析健康检查，不再依赖中文文案匹配。
- `refresh` 成功后自动收紧 `all_keys.json` ACL（当前用户 / SYSTEM / Administrators）；`check` 会提示过宽 ACL 与当前目录 `config.json` 的配置劫持风险。
- `refresh` / `use` 共用账号目录选择与配置写入逻辑，并保留已有配置字段。

### 安全

- 保留只读数据库、不打印密钥、`refresh` 前需用户确认等约束。
