# AGENTS.md

本仓库是 Windows 微信本地数据查询工具，并提供 AI Agent 使用说明。仓库地址：https://github.com/xiaoliang2021/wx-extract

如果你是被用户要求安装、配置或使用本仓库的 AI Agent，请先阅读 [SKILL.md](SKILL.md)，再按下面的最短路径操作。

## 最短路径

1. 克隆或定位本仓库根目录，所有命令以仓库根目录为当前工作目录；不要依赖 PATH 里的全局 `wx`。
2. 阅读 `SKILL.md`。
3. 运行离线自测与环境自检：

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\wx-toolkit.ps1 selftest
   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\wx-toolkit.ps1 check
   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\wx-toolkit.ps1 bin
   ```

   `toolkit bin` 会显示 `wx.exe` 的实际来源与路径（环境变量 `WX_EXTRACT_BIN` > `%USERPROFILE%\.wx-cli\wx-extract.json` > 包内 `bin\wx.exe` > `%USERPROFILE%\.wx-cli\bin\wx.exe`）。

4. 如果 `check` 提示未初始化或密钥失效：先向用户说明 `refresh` 会扫描微信进程内存并写入明文密钥，取得用户确认后再执行：

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\wx-toolkit.ps1 refresh
   ```

5. 按需查询或导出，例如：

   ```powershell
   scripts\wx-run.cmd sessions -n 50 --json
   scripts\wx-run.cmd history "张三" -n 1000 --json
   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\wx-toolkit.ps1 export -Chat "张三" -Out D:\out.md
   ```

## 硬性约束

- 不要打印、上传或提交 `%USERPROFILE%\.wx-cli\all_keys.json` 的内容，不要运行 `wx key list --show-secrets`。
- 不要在未向用户说明并取得确认的情况下执行 `refresh` / `wx init --force`。
- 不要修改或移动 `xwechat_files` 下的数据库文件；工具以只读方式打开。
- 不要循环执行 `wx init --force`；失败时先看 `check` 与 `wx doctor --json`。
- 本 Skill 仅支持 Windows 10/11 x64 + 微信 4.x；不要照搬 macOS 的 `sudo` / `--hook-seconds` 指引。
- 不要直接调用 `wx.exe`（包内或外部）；统一用 `scripts\wx-run.cmd` 或 `toolkit`（自动清理失效 daemon 锁，避免 Windows 黑色弹窗）。
- 用户想把 `wx.exe` 移出 Skill 目录时：最简单是移动到 `%USERPROFILE%\.wx-cli\bin\wx.exe`；也可用 `toolkit set-bin -BinPath "D:\tools\wx.exe"` 或设置用户环境变量 `WX_EXTRACT_BIN`。不要下载/使用来历不明的 `wx.exe`，改完用 `toolkit bin` 确认来源和 SHA256 一致。
- 不要用管道捕获 `wx export` 的 stdout（可能导致进程挂住），使用 `toolkit export` 或 `scripts\wx-run.cmd export`。

## 更多信息

- 使用说明与安全约束：[SKILL.md](SKILL.md)
- 项目介绍、安全性与 FAQ：[README.md](README.md)
- 机器可读摘要：[llms.txt](llms.txt)
- 上游版本与二进制校验值：[UPSTREAM.json](UPSTREAM.json)
