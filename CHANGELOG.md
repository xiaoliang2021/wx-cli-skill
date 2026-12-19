# Changelog

## 0.6.4 — 2026-12-18

首个公开版本，基于 [jackwener/wx-cli-again](https://github.com/jackwener/wx-cli-again) v0.6.4 的 Windows 封装。

### 包含

- `bin/wx.exe`：上游 v0.6.4 Rust 二进制，SHA256 见 `UPSTREAM.json`。
- `scripts/wx-toolkit.ps1`：`check` / `accounts` / `use` / `refresh` / `export` / `favorites` / `timeline` / `attachment-export` / `version` / `bin` / `set-bin` / `check-update` / `selftest`。
- `scripts/wx-locate.ps1`：按 `WX_EXTRACT_BIN` 环境变量 > `%USERPROFILE%\.wx-cli\wx-extract.json` > 包内 `bin\wx.exe` > `%USERPROFILE%\.wx-cli\bin\wx.exe` 定位 `wx.exe`。
- `scripts/wx-run.ps1` / `wx-run.cmd`：静默透传 `wx.exe`，调用前清理失效的 `daemon.lock`，避免 Windows 弹出黑色控制台窗口。
- `SKILL.md`、`AGENTS.md`、`llms.txt`：Agent 使用说明、最短路径与机器可读摘要。
- `README.md`、`LICENSE`：项目介绍、安全性说明、FAQ 与 Apache-2.0 许可。

### 说明

- 项目名由 `wx-cli-skill` 改为 `wx-extract`，避免与上游 `wx-cli` 重名；运行时配置目录 `~/.wx-cli/` 与上游二进制 `bin/wx.exe` 保持不变。
- 未修改上游解密/查询实现；封装层聚焦 Windows 使用流程、可靠性、版本校验与安全提示。
- 文档补充 Skill 体积说明（内置 `wx.exe` 约 10.4 MB）以及把 `wx.exe` 移到 Skill 目录外的操作教程（默认外部目录、环境变量、Agent 代设、`set-bin` 配置文件）。
