# wx-extract Windows 辅助脚本（Windows PowerShell 5.1+）
# 用法：
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\wx-toolkit.ps1 check
#   ... accounts
#   ... use [-Account N | -DbDir PATH]
#   ... refresh [-Account N | -DbDir PATH]
#   ... export -Chat "会话名" [-Out FILE] [-Format markdown|txt|json|yaml] [-Since YYYY-MM-DD] [-Until YYYY-MM-DD]
#   ... favorites [-Query 词] [-Type text|image|article|card|video] [-Top N]
#   ... timeline [-Top N] [-Since YYYY-MM-DD] [-Until YYYY-MM-DD] [-Type 类型] [-Offset N] [-After 游标]
#   ... attachment-export -Chat "会话名" [-OutDir DIR] [-Kind image] [-Top N] [-Since YYYY-MM-DD] [-Until YYYY-MM-DD]
#   ... version | check-update | selftest
#   ... bin
#   ... set-bin -BinPath "D:\tools\wx.exe"
param(
    [Parameter(Position = 0)]
    [ValidateSet('check', 'accounts', 'use', 'refresh', 'export', 'favorites', 'timeline', 'attachment-export', 'version', 'check-update', 'selftest', 'bin', 'set-bin')]
    [string]$Action = 'check',
    [int]$Account = 0,
    [string]$DbDir = '',
    [string]$Chat = '',
    [string]$Out = '',
    [string]$OutDir = '',
    [string]$Format = 'markdown',
    [int]$Limit = 1000000,
    [int]$Top = 50,
    [int]$Offset = 0,
    [string]$Since = '',
    [string]$Until = '',
    [string]$After = '',
    [string]$Type = '',
    [string]$Query = '',
    [string]$Kind = 'image',
    [string]$BinPath = ''
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$SkillRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'wx-locate.ps1')
$WxInfo = Resolve-WxBinary -SkillRoot $SkillRoot
$Wx = $WxInfo.Path
$CliHome = Join-Path $env:USERPROFILE '.wx-cli'
$BinConfigPath = Join-Path $CliHome 'wx-extract.json'
$DefaultCfg = Join-Path $CliHome 'config.json'
$UpstreamManifest = Join-Path $SkillRoot 'UPSTREAM.json'
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$Utf8Enc = [System.Text.Encoding]::UTF8

function Write-Info([string]$msg) { Write-Host $msg }
function Write-Bad([string]$msg) { Write-Host "[!] $msg" }

function Get-WxMissingText {
    if ($WxInfo -and $WxInfo.Error) { return $WxInfo.Error }
    return "找不到 $Wx"
}

function Read-JsonFile([string]$path) {
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    try {
        $raw = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)
        return $raw | ConvertFrom-Json
    } catch {
        return $null
    }
}

function Write-JsonFile([string]$path, $obj) {
    $dir = Split-Path -Parent $path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }
    $json = $obj | ConvertTo-Json -Depth 8
    [System.IO.File]::WriteAllText($path, $json, $Utf8NoBom)
}

function Quote-Arg([string]$a) {
    if ($a -match '[\s"]') { return '"' + ($a -replace '"', '\"') + '"' }
    return $a
}

# Windows 上游 daemon 启动时用 tasklist 检查旧锁持有者；若锁已失效且 daemon 无控制台，
# 会弹出黑色控制台窗口。启动前清理失效锁即可避开这条路径。
if (-not ('WxSilent.Runner' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Text;
using System.Runtime.InteropServices;
namespace WxSilent {
  public static class Runner {
    [StructLayout(LayoutKind.Sequential)]
    struct STARTUPINFO {
      public int cb;
      public IntPtr lpReserved, lpDesktop, lpTitle;
      public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
      public short wShowWindow, cbReserved2;
      public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct PROCESS_INFORMATION {
      public IntPtr hProcess, hThread;
      public int dwProcessId, dwThreadId;
    }
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern bool CreateProcessW(string app, StringBuilder cmdLine, IntPtr procAttr, IntPtr threadAttr, bool inheritHandles, uint creationFlags, IntPtr env, string cwd, ref STARTUPINFO si, out PROCESS_INFORMATION pi);
    [DllImport("kernel32.dll", SetLastError=true)] static extern uint WaitForSingleObject(IntPtr h, uint ms);
    [DllImport("kernel32.dll", SetLastError=true)] static extern bool GetExitCodeProcess(IntPtr h, out uint code);
    [DllImport("kernel32.dll", SetLastError=true)] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll", SetLastError=true)] static extern bool TerminateProcess(IntPtr h, uint code);
    public static int RunHidden(string commandLine) { return RunHidden(commandLine, -1); }
    public static int RunHidden(string commandLine, int timeoutMs) {
      STARTUPINFO si = new STARTUPINFO();
      si.cb = Marshal.SizeOf(typeof(STARTUPINFO));
      PROCESS_INFORMATION pi;
      bool ok = CreateProcessW(null, new StringBuilder(commandLine), IntPtr.Zero, IntPtr.Zero, false, 0x08000000, IntPtr.Zero, null, ref si, out pi);
      if (!ok) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
      uint wait = timeoutMs > 0 ? (uint)timeoutMs : 0xFFFFFFFF;
      uint w = WaitForSingleObject(pi.hProcess, wait);
      if (w == 0x102) {
        TerminateProcess(pi.hProcess, 258);
        CloseHandle(pi.hThread);
        CloseHandle(pi.hProcess);
        return -2;
      }
      uint code = 0;
      GetExitCodeProcess(pi.hProcess, out code);
      CloseHandle(pi.hThread);
      CloseHandle(pi.hProcess);
      return (int)code;
    }
  }
}
"@
}

function Read-SharedText([string]$path) {
    if (-not (Test-Path -LiteralPath $path)) { return '' }
    try {
        $fs = [System.IO.File]::Open($path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        try {
            $sr = New-Object System.IO.StreamReader($fs, $Utf8Enc)
            try { return $sr.ReadToEnd() } finally { $sr.Dispose() }
        } finally { $fs.Dispose() }
    } catch { return '' }
}

function Clear-StaleDaemonLock {
    $lockPath = Join-Path $CliHome 'daemon.lock'
    if (-not (Test-Path -LiteralPath $lockPath)) { return }
    try {
        $raw = [System.IO.File]::ReadAllText($lockPath).Trim()
        $lockPid = 0
        if ([int]::TryParse($raw, [ref]$lockPid) -and $lockPid -gt 0) {
            $proc = Get-Process -Id $lockPid -ErrorAction SilentlyContinue
            if ($proc) { return }
        }
        Remove-Item -LiteralPath $lockPath -Force -ErrorAction SilentlyContinue
    } catch { }
}

# 统一通过临时文件捕获 wx.exe 输出，避免管道被常驻 daemon 继承导致挂死。
function Invoke-WxCapture([string[]]$ArgList, [int]$TimeoutSec = 120) {
    if (-not (Test-Path -LiteralPath $Wx)) {
        return [pscustomobject]@{ ExitCode = -1; StdOut = ''; StdErr = (Get-WxMissingText); TimedOut = $false }
    }
    Clear-StaleDaemonLock
    $argStr = ($ArgList | ForEach-Object { Quote-Arg ([string]$_) }) -join ' '
    Get-ChildItem -LiteralPath $env:TEMP -Filter 'wxrun_*.tmp' -File -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -lt (Get-Date).AddMinutes(-10) } |
        Remove-Item -Force -ErrorAction SilentlyContinue
    $tmpId = [guid]::NewGuid().ToString('N')
    $logOut = Join-Path $env:TEMP ("wxrun_${tmpId}_out.tmp")
    $logErr = Join-Path $env:TEMP ("wxrun_${tmpId}_err.tmp")
    try {
        $cmdLine = '"' + $env:ComSpec + '" /d /s /c ""' + $Wx + '" ' + $argStr + ' > "' + $logOut + '" 2> "' + $logErr + '""'
        $rc = [WxSilent.Runner]::RunHidden($cmdLine, $TimeoutSec * 1000)
        if ($rc -eq -2) {
            return [pscustomobject]@{ ExitCode = -2; StdOut = ''; StdErr = "命令超时（${TimeoutSec} 秒）"; TimedOut = $true }
        }
        $out = Read-SharedText $logOut
        $err = Read-SharedText $logErr
        return [pscustomobject]@{ ExitCode = [int]$rc; StdOut = $out; StdErr = $err; TimedOut = $false }
    } finally {
        Remove-Item -LiteralPath $logOut -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $logErr -Force -ErrorAction SilentlyContinue
    }
}

function Get-FileSha256([string]$path) {
    try { return (Get-FileHash -Algorithm SHA256 -LiteralPath $path).Hash } catch { return $null }
}

function Get-ExposedKeysAcl([string]$path) {
    $exposed = New-Object System.Collections.Generic.List[string]
    try {
        $acl = Get-Acl -LiteralPath $path
        $badSids = @('S-1-1-0', 'S-1-5-32-545', 'S-1-5-11')  # Everyone / Users / Authenticated Users
        foreach ($rule in $acl.Access) {
            if ($rule.AccessControlType -ne 'Allow') { continue }
            $sid = $null
            try { $sid = $rule.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value } catch { }
            if ($sid -and ($badSids -contains $sid)) { $exposed.Add($rule.IdentityReference.Value) }
        }
    } catch { }
    return @($exposed | Select-Object -Unique)
}

# 尽量收紧 all_keys.json 的 ACL：去掉继承，仅保留当前用户、SYSTEM、Administrators。
function Protect-KeysFile([string]$path) {
    if (-not (Test-Path -LiteralPath $path)) { return $false }
    try {
        $userSid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        & icacls.exe $path /inheritance:r /grant:r "*${userSid}:(F)" /grant:r '*S-1-5-18:(F)' /grant:r '*S-1-5-32-544:(F)' 2>$null | Out-Null
        return ($LASTEXITCODE -eq 0)
    } catch {
        return $false
    }
}

function ConvertTo-Hex([byte[]]$bytes) {
    return (($bytes | ForEach-Object { $_.ToString('x2') }) -join '')
}

function Get-ConfigPathInfo {
    # 与 wx 的查找顺序一致：cwd/config.json -> exe 同目录/config.json -> ~/.wx-cli/config.json
    $cwdCfg = Join-Path (Get-Location).Path 'config.json'
    if (Test-Path -LiteralPath $cwdCfg) { return [pscustomobject]@{ Path = $cwdCfg; Source = 'cwd' } }
    $exeCfg = Join-Path (Split-Path -Parent $Wx) 'config.json'
    if (Test-Path -LiteralPath $exeCfg) { return [pscustomobject]@{ Path = $exeCfg; Source = 'exe' } }
    return [pscustomobject]@{ Path = $DefaultCfg; Source = 'user' }
}

function Get-KeysPath([string]$cfgPath, $cfg) {
    $name = 'all_keys.json'
    if ($cfg -and $cfg.PSObject.Properties['keys_file'] -and $cfg.keys_file) {
        $name = [string]$cfg.keys_file
    }
    if ([System.IO.Path]::IsPathRooted($name)) { return $name }
    return (Join-Path (Split-Path -Parent $cfgPath) $name)
}

function Get-WxVersion {
    if (-not (Test-Path -LiteralPath $Wx)) { return $null }
    Clear-StaleDaemonLock
    try { return ((& $Wx --version 2>$null) | Out-String).Trim() } catch { return $null }
}

function Get-WeixinInfo {
    $procs = @(Get-Process -Name 'Weixin' -ErrorAction SilentlyContinue)
    if ($procs.Count -eq 0) {
        $procs = @(Get-Process -Name 'WeChat' -ErrorAction SilentlyContinue)
    }
    if ($procs.Count -eq 0) { return $null }
    $ver = $null
    try {
        $p = $procs[0].Path
        if ($p -and (Test-Path -LiteralPath $p)) {
            $ver = (Get-Item -LiteralPath $p).VersionInfo.FileVersion
        }
    } catch { }
    return [pscustomobject]@{ Count = $procs.Count; Version = $ver }
}

function Get-AccountDirs {
    $roots = New-Object System.Collections.Generic.List[string]
    $cfgDir = Join-Path $env:APPDATA 'Tencent\xwechat\config'
    if (Test-Path -LiteralPath $cfgDir) {
        Get-ChildItem -LiteralPath $cfgDir -Filter '*.ini' -File -ErrorAction SilentlyContinue | ForEach-Object {
            try {
                $text = [System.IO.File]::ReadAllText($_.FullName, [System.Text.Encoding]::UTF8).Trim()
                if (-not $text) { return }
                if ($text -match '^MyDocument:?[\\/]?$') {
                    $docs0 = [Environment]::GetFolderPath('MyDocuments')
                    if ($docs0) { $roots.Add($docs0) }
                    return
                }
                # ini 里通常写的是数据根目录（如 D:\data），其下再挂 xwechat_files
                foreach ($line in ($text -split "`r?`n")) {
                    $p = $line.Trim().Trim('"').TrimEnd('\', '/')
                    if ($p -match '^[A-Za-z]:[\\/]' -and (Test-Path -LiteralPath $p)) { $roots.Add($p) }
                    elseif ($p -match '^[A-Za-z]:[\\/]' -and $p -match 'xwechat_files') { $roots.Add($p) }
                }
            } catch { }
        }
    }
    $roots.Add((Join-Path $env:USERPROFILE 'xwechat_files'))
    $docs = [Environment]::GetFolderPath('MyDocuments')
    if ($docs) { $roots.Add((Join-Path $docs 'xwechat_files')) }
    $desktop = [Environment]::GetFolderPath('Desktop')
    if ($desktop) { $roots.Add((Join-Path $desktop 'xwechat_files')) }
    foreach ($drv in @('C:\', 'D:\', 'E:\')) {
        if (Test-Path -LiteralPath $drv) { $roots.Add((Join-Path $drv 'xwechat_files')) }
    }

    $found = New-Object System.Collections.Generic.List[string]
    $seen = @{}
    foreach ($root in $roots) {
        $bases = @()
        if ((Split-Path -Leaf $root) -eq 'xwechat_files') {
            $bases = @($root)
        } else {
            $bases = @((Join-Path $root 'xwechat_files'))
        }
        foreach ($base in $bases) {
            if (-not (Test-Path -LiteralPath $base)) { continue }
            Get-ChildItem -LiteralPath $base -Directory -ErrorAction SilentlyContinue | ForEach-Object {
                if ($_.Name.StartsWith('_')) { return }  # 跳过备份目录
                $storage = Join-Path $_.FullName 'db_storage'
                if (-not (Test-Path -LiteralPath $storage)) { return }
                $key = $storage.ToLowerInvariant()
                if ($seen.ContainsKey($key)) { return }
                $dbCount = @(Get-ChildItem -LiteralPath $storage -Recurse -Filter '*.db' -File -ErrorAction SilentlyContinue |
                    Where-Object { $_.Length -ge 4096 }).Count
                if ($dbCount -gt 0) {
                    $seen[$key] = $true
                    $found.Add($storage)
                }
            }
        }
    }
    return @($found | Sort-Object)
}

# ---- SQLCipher 4 第一页 HMAC 校验（纯 .NET，无外部依赖） ----
function Get-Pbkdf2Sha512_32([byte[]]$password, [byte[]]$salt, [int]$iterations) {
    $hmac = [System.Security.Cryptography.HMACSHA512]::new($password)
    try {
        $block = New-Object byte[] ($salt.Length + 4)
        [Array]::Copy($salt, 0, $block, 0, $salt.Length)
        $block[$salt.Length + 3] = 1  # block index = 1, big-endian
        $u = $hmac.ComputeHash($block)
        $t = New-Object byte[] $u.Length
        [Array]::Copy($u, $t, $u.Length)
        for ($i = 1; $i -lt $iterations; $i++) {
            $u = $hmac.ComputeHash($u)
            for ($j = 0; $j -lt $t.Length; $j++) { $t[$j] = $t[$j] -bxor $u[$j] }
        }
        $out = New-Object byte[] 32
        [Array]::Copy($t, 0, $out, 0, 32)
        return ,$out
    } finally {
        $hmac.Dispose()
    }
}

function Test-PageHmac([byte[]]$page, [byte[]]$encKey) {
    if ($page.Length -lt 4096 -or $encKey.Length -ne 32) { return $false }
    $salt = New-Object byte[] 16
    [Array]::Copy($page, 0, $salt, 0, 16)
    $macSalt = New-Object byte[] 16
    for ($i = 0; $i -lt 16; $i++) { $macSalt[$i] = $salt[$i] -bxor 0x3A }
    $macKey = Get-Pbkdf2Sha512_32 $encKey $macSalt 2

    $contentLen = 4096 - 80 - 16  # 4000
    $buf = New-Object byte[] ($contentLen + 16 + 4)
    [Array]::Copy($page, 16, $buf, 0, $contentLen)
    [Array]::Copy($page, 4016, $buf, $contentLen, 16)
    $buf[$buf.Length - 4] = 1  # page number = 1, little-endian

    $hmac = [System.Security.Cryptography.HMACSHA512]::new([byte[]]$macKey)
    try { $calc = $hmac.ComputeHash($buf) } finally { $hmac.Dispose() }
    for ($i = 0; $i -lt 64; $i++) {
        if ($calc[$i] -ne $page[4032 + $i]) { return $false }
    }
    return $true
}

function ConvertFrom-Hex([string]$hex) {
    if ($hex.Length -ne 64) { return $null }
    $bytes = New-Object byte[] 32
    for ($i = 0; $i -lt 32; $i++) {
        try { $bytes[$i] = [Convert]::ToByte($hex.Substring($i * 2, 2), 16) } catch { return $null }
    }
    return ,$bytes
}

function Invoke-VerifyKeys([string]$keysPath, [string]$dataDir) {
    $result = [pscustomobject]@{ Ok = 0; Total = 0; Bad = @(); Error = $null }
    if (-not (Test-Path -LiteralPath $keysPath)) { $result.Error = '缺少密钥文件'; return $result }
    $keys = Read-JsonFile $keysPath
    if (-not $keys) { $result.Error = '密钥文件解析失败'; return $result }
    $bad = New-Object System.Collections.Generic.List[string]
    foreach ($prop in $keys.PSObject.Properties) {
        if ($prop.Name.StartsWith('_')) { continue }
        $encHex = $null
        if ($prop.Value -is [string]) { $encHex = $prop.Value }
        elseif ($prop.Value -and $prop.Value.PSObject.Properties['enc_key']) { $encHex = [string]$prop.Value.enc_key }
        if (-not $encHex -or $encHex.Length -ne 64) { continue }
        $rel = $prop.Name.Replace('\', '/')
        $file = Join-Path $dataDir ($rel.Replace('/', '\'))
        $result.Total++
        if (-not (Test-Path -LiteralPath $file)) { $bad.Add("$rel (文件不存在)"); continue }
        $encKey = ConvertFrom-Hex $encHex
        if (-not $encKey) { $bad.Add("$rel (密钥格式非法)"); continue }
        $page = New-Object byte[] 4096
        $n = 0
        $share = [System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete
        $fs = [System.IO.FileStream]::new($file, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, $share)
        try { $n = $fs.Read($page, 0, 4096) } finally { $fs.Dispose() }
        if ($n -lt 4096) { $bad.Add("$rel (文件过小)"); continue }
        if (Test-PageHmac $page $encKey) { $result.Ok++ } else { $bad.Add("$rel (HMAC 不通过)") }
    }
    $result.Bad = @($bad)
    return $result
}

function Get-ConfigContext {
    $info = Get-ConfigPathInfo
    $cfgPath = $info.Path
    $cfg = Read-JsonFile $cfgPath
    $dataDir = $null
    if ($cfg -and $cfg.PSObject.Properties['db_dir']) { $dataDir = [string]$cfg.db_dir }
    $keysPath = Get-KeysPath $cfgPath $cfg
    return [pscustomobject]@{ CfgPath = $cfgPath; Source = $info.Source; Cfg = $cfg; DataDir = $dataDir; KeysPath = $keysPath }
}

# ---------------------------------------------------------------- 子命令
function Show-Accounts {
    $dirs = Get-AccountDirs
    if ($dirs.Count -eq 0) {
        Write-Info '未检测到微信 4.x 账号数据目录。请确认微信已登录过，或用 -DbDir 手动指定 db_storage 路径。'
        return 1
    }
    Write-Info "检测到 $($dirs.Count) 个账号数据目录："
    $ctx = Get-ConfigContext
    for ($i = 0; $i -lt $dirs.Count; $i++) {
        $d = $dirs[$i]
        $n = @(Get-ChildItem -LiteralPath $d -Recurse -Filter '*.db' -File -ErrorAction SilentlyContinue | Where-Object { $_.Length -ge 4096 }).Count
        $mark = ''
        if ($ctx.DataDir -and $ctx.DataDir.ToLowerInvariant() -eq $d.ToLowerInvariant()) { $mark = '  <-- 当前配置' }
        Write-Info ("  {0}. {1}  ({2} 个 .db){3}" -f ($i + 1), $d, $n, $mark)
    }
    return 0
}

function Show-Check {
    Write-Info ('=' * 62)
    Write-Info 'wx-extract · 自检'
    Write-Info ('=' * 62)
    $problems = New-Object System.Collections.Generic.List[string]
    $warnings = New-Object System.Collections.Generic.List[string]
    $manifest = Read-JsonFile $UpstreamManifest

    # 1 运行时与完整性
    $wxOk = Test-Path -LiteralPath $Wx
    $wxVer = Get-WxVersion
    if ($wxOk) {
        $actualSha = Get-FileSha256 $Wx
        $expectedSha = $null
        if ($manifest -and $manifest.PSObject.Properties['binary_sha256']) { $expectedSha = [string]$manifest.binary_sha256 }
        Write-Info ("[1] 运行时        wx.exe: {0}（来源: {1}；{2}）" -f $wxVer, $WxInfo.SourceLabel, $Wx)
        if ($expectedSha) {
            if ($actualSha -and $actualSha -eq $expectedSha) {
                Write-Info ("                 SHA256 与 UPSTREAM.json 一致")
            } else {
                Write-Info ("                 SHA256 不一致（实际 {0}）" -f $actualSha)
                $problems.Add('wx.exe 与 UPSTREAM.json 记录的 SHA256 不一致（可能被替换或未同步清单）')
            }
        } else {
            Write-Info ("                 UPSTREAM.json 缺少 binary_sha256")
            $warnings.Add('UPSTREAM.json 缺少 binary_sha256，无法校验二进制完整性')
        }
    } else {
        Write-Info ("[1] 运行时        wx.exe: 缺失 -> {0}（来源: {1}）" -f $Wx, $WxInfo.SourceLabel)
        if ($WxInfo.Error) { Write-Info ("                 {0}" -f $WxInfo.Error) }
        $problems.Add('wx.exe 缺失')
    }

    # 2 微信进程
    $wxInfo = Get-WeixinInfo
    if ($wxInfo) {
        Write-Info ("[2] 微信进程      OK ({0} 个进程, 版本 {1})" -f $wxInfo.Count, $(if ($wxInfo.Version) { $wxInfo.Version } else { '未知' }))
    } else {
        Write-Info '[2] 微信进程      未运行 <-- 需要启动并登录微信'
        $problems.Add('微信未运行')
    }

    # 3 账号目录
    $dirs = @(Get-AccountDirs)
    $ctx = Get-ConfigContext
    $cur = $ctx.DataDir
    $curValid = $cur -and (Test-Path -LiteralPath $cur)
    Write-Info ("[3] 账号目录      检测到 {0} 个；当前配置: {1}" -f $dirs.Count, $(if ($cur) { $cur } else { '未配置' }))
    if ($dirs.Count -eq 0) { $problems.Add('找不到微信数据目录') }
    elseif ($cur -and -not $curValid) { $problems.Add('config.json 里的 db_dir 已失效（换电脑/换账号常见）') }

    # 4 配置文件
    $cfgOk = Test-Path -LiteralPath $ctx.CfgPath
    $keysOk = Test-Path -LiteralPath $ctx.KeysPath
    $srcText = switch ($ctx.Source) {
        'cwd' { '当前目录 config.json（高优先级，注意配置劫持风险）' }
        'exe' { 'exe 同目录 config.json' }
        default { '~/.wx-cli/config.json' }
    }
    Write-Info ("[4] config.json   {0} -> {1}  [{2}]" -f $(if ($cfgOk) { 'OK' } else { '未创建' }), $ctx.CfgPath, $srcText)
    Write-Info ("    all_keys.json {0} -> {1}" -f $(if ($keysOk) { 'OK' } else { '未创建' }), $ctx.KeysPath)
    if (-not $cfgOk -or -not $keysOk) { $problems.Add('未初始化（缺少 config.json 或 all_keys.json）') }
    if ($ctx.Source -eq 'cwd') {
        $warnings.Add('检测到当前目录存在 config.json，它会覆盖 ~/.wx-cli/config.json；请确认目录可信，否则换目录运行或删除该文件')
    }
    if ($keysOk) {
        $exposed = @(Get-ExposedKeysAcl $ctx.KeysPath)
        if ($exposed.Count -gt 0) {
            $warnings.Add("all_keys.json 对以下主体可读: $($exposed -join ', ')；建议运行 refresh 或手动收紧 ACL")
        }
    }

    # 5 密钥 HMAC 校验
    if ($keysOk -and $curValid) {
        $vr = Invoke-VerifyKeys $ctx.KeysPath $cur
        if ($vr.Error) {
            Write-Info ("[5] 密钥校验      {0}" -f $vr.Error)
            $problems.Add($vr.Error)
        } else {
            Write-Info ("[5] 密钥校验      {0}/{1} 个数据库 HMAC 通过" -f $vr.Ok, $vr.Total)
            if ($vr.Bad.Count -gt 0) {
                foreach ($b in ($vr.Bad | Select-Object -First 8)) { Write-Info "    ! $b" }
                if ($vr.Bad.Count -gt 8) { Write-Info ("    ! ...还有 {0} 个" -f ($vr.Bad.Count - 8)) }
            }
            if ($vr.Ok -eq 0 -or $vr.Ok -ne $vr.Total) { $problems.Add('密钥已失效或与账号目录不匹配') }
        }
    } else {
        Write-Info '[5] 密钥校验      跳过（缺少密钥文件或 db_dir 无效）'
    }

    # 6 wx doctor JSON 摘要
    if ($wxOk) {
        $docRes = Invoke-WxCapture @('doctor', '--json') 60
        if ($docRes.ExitCode -eq 0 -and $docRes.StdOut.Trim()) {
            try {
                $doc = $docRes.StdOut | ConvertFrom-Json
                $checks = @($doc.checks)
                $okCount = @($checks | Where-Object { $_.ok }).Count
                $bad = @($checks | Where-Object { -not $_.ok })
                Write-Info ("[6] wx doctor     通过 {0}/{1} 项" -f $okCount, $checks.Count)
                foreach ($b in $bad) { Write-Info ("    - {0}: {1}" -f $b.name, $b.detail) }
            } catch {
                Write-Info '[6] wx doctor     返回非 JSON，跳过摘要'
            }
        } else {
            Write-Info ("[6] wx doctor     调用失败（退出码 {0}）" -f $docRes.ExitCode)
        }
    }

    Write-Info ('-' * 62)
    if ($warnings.Count -gt 0) {
        Write-Info '提醒：'
        foreach ($w in $warnings) { Write-Info "  ! $w" }
    }
    if ($problems.Count -eq 0) {
        Write-Info '结论：当前可用。可直接查询 / 导出。'
        return 0
    }
    Write-Info '结论：需要处理以下问题'
    foreach ($p in $problems) { Write-Info "  - $p" }
    Write-Info ''
    Write-Info '恢复（需先征得用户同意，会只读扫描微信进程内存并写入明文密钥文件）：'
    Write-Info '  powershell -NoProfile -ExecutionPolicy Bypass -File scripts\wx-toolkit.ps1 refresh'
    return 1
}

function Select-AccountDir([int]$Account, [string]$DbDir) {
    $dirs = @(Get-AccountDirs)
    if ($DbDir) {
        if (-not (Test-Path -LiteralPath $DbDir)) { Write-Bad "指定的数据目录不存在: $DbDir"; return $null }
        return (Resolve-Path -LiteralPath $DbDir).Path
    }
    if ($Account -gt 0) {
        if ($Account -gt $dirs.Count) { Write-Bad "-Account 只能是 1..$($dirs.Count)"; return $null }
        return $dirs[$Account - 1]
    }
    $ctx = Get-ConfigContext
    if ($ctx.DataDir -and (Test-Path -LiteralPath $ctx.DataDir)) { return $ctx.DataDir }
    if ($dirs.Count -eq 1) { return $dirs[0] }
    if ($dirs.Count -eq 0) {
        Write-Bad '没有检测到微信数据目录。请用 -DbDir 手动指定 db_storage 路径。'
        return $null
    }
    Write-Bad '检测到多个账号目录，请先用 accounts 查看，再用 -Account N 或 -DbDir 指定。'
    foreach ($d in $dirs) { Write-Info "  $d" }
    return $null
}

function Write-ConfigDbDir([string]$target) {
    $ctx = Get-ConfigContext
    $cfgPath = $ctx.CfgPath
    $cfgObj = @{}
    if ($ctx.Cfg) {
        foreach ($p in $ctx.Cfg.PSObject.Properties) { $cfgObj[$p.Name] = $p.Value }
    }
    $cfgObj['db_dir'] = $target
    if (-not $cfgObj.ContainsKey('keys_file')) { $cfgObj['keys_file'] = 'all_keys.json' }
    if (-not $cfgObj.ContainsKey('decrypted_dir')) { $cfgObj['decrypted_dir'] = 'decrypted' }
    Write-JsonFile $cfgPath $cfgObj
    return $cfgPath
}

function Invoke-Refresh {
    if (-not (Test-Path -LiteralPath $Wx)) { Write-Bad (Get-WxMissingText); return 2 }
    $wxInfo = Get-WeixinInfo
    if (-not $wxInfo) { Write-Bad '微信未运行。请先启动并登录微信 4.x，再重跑 refresh。'; return 2 }

    $ctx = Get-ConfigContext
    $target = Select-AccountDir $Account $DbDir
    if (-not $target) { return 2 }

    Write-Info "[*] 数据目录: $target"
    if ($ctx.Source -ne 'user') {
        Write-Bad "注意：当前生效的配置文件是 $($ctx.CfgPath)（不是默认的 ~/.wx-cli/config.json）"
    }
    # 先把 db_dir 写入配置文件，让 wx init 使用选定账号
    $cfgPath = Write-ConfigDbDir $target
    Write-Info "[*] 配置已写入: $cfgPath"

    Write-Info '[*] 扫描微信进程内存提取密钥（wx init --force）…'
    $res = Invoke-WxCapture @('init', '--force') 300
    if ($res.StdOut.Trim()) { Write-Info $res.StdOut.Trim() }
    if ($res.ExitCode -ne 0) {
        if ($res.StdErr.Trim()) { Write-Info $res.StdErr.Trim() }
        Write-Bad ("wx init --force 失败（退出码 {0}）。" -f $res.ExitCode)
        Write-Info '  · 若提示无法读取进程内存：尝试以管理员身份运行 PowerShell 后重试。'
        Write-Info '  · 若提示匹配 0 个：确认选对了账号目录（accounts / -Account N），并让微信产生一条新消息后重试。'
        return 1
    }

    $ctx2 = Get-ConfigContext
    $vr = Invoke-VerifyKeys $ctx2.KeysPath $target
    if ($vr.Error) { Write-Bad "密钥校验失败: $($vr.Error)"; return 1 }
    Write-Info ("[+] 写入并校验: {0}/{1} 个数据库 HMAC 通过" -f $vr.Ok, $vr.Total)
    if ($vr.Bad.Count -gt 0) {
        foreach ($b in ($vr.Bad | Select-Object -First 8)) { Write-Info "    ! $b" }
        if ($vr.Ok -eq 0) { Write-Bad '没有任何密钥通过校验。'; return 1 }
    }
    if (Protect-KeysFile $ctx2.KeysPath) {
        Write-Info '[+] 已收紧 all_keys.json 权限（仅当前用户 / SYSTEM / Administrators）'
    } else {
        Write-Info '[!] 未能自动收紧 all_keys.json 权限，请手动检查 ACL'
    }
    Write-Info '完成。现在可以用 wx sessions / wx history / wx export 等命令。'
    return 0
}

function Invoke-Use {
    $ctx = Get-ConfigContext
    $target = Select-AccountDir $Account $DbDir
    if (-not $target) { return 2 }
    if (-not (Test-Path -LiteralPath $ctx.KeysPath)) {
        Write-Bad "缺少密钥文件 $($ctx.KeysPath)，请先运行 refresh"
        return 1
    }
    $vr = Invoke-VerifyKeys $ctx.KeysPath $target
    if ($vr.Error) { Write-Bad "密钥校验失败: $($vr.Error)"; return 1 }
    if ($vr.Ok -eq 0 -or $vr.Ok -ne $vr.Total) {
        Write-Bad ("该账号目录密钥不完整/不匹配（{0}/{1} 通过）。请运行 refresh -Account N 重新取钥。" -f $vr.Ok, $vr.Total)
        return 1
    }
    if ($ctx.Source -ne 'user') {
        Write-Bad "注意：当前生效的配置文件是 $($ctx.CfgPath)（不是默认的 ~/.wx-cli/config.json）"
    }
    $cfgPath = Write-ConfigDbDir $target
    Write-Info "[+] 已切换账号目录: $target"
    Write-Info ("[+] 配置: {0}（密钥校验 {1}/{2} 通过）" -f $cfgPath, $vr.Ok, $vr.Total)
    return 0
}

function Invoke-Export {
    if (-not $Chat) { Write-Bad 'export 需要 -Chat "会话名"'; return 2 }
    if (-not (Test-Path -LiteralPath $Wx)) { Write-Bad (Get-WxMissingText); return 2 }
    $ext = switch ($Format) { 'markdown' { 'md' } 'txt' { 'txt' } 'json' { 'json' } 'yaml' { 'yaml' } default { 'md' } }
    if (-not $Out) {
        $safe = ($Chat -replace '[\\/:*?"<>|]', '_').Trim()
        if ($safe.Length -gt 60) { $safe = $safe.Substring(0, 60) }
        if (-not $safe) { $safe = 'export' }
        $Out = Join-Path (Get-Location).Path ("wx-export-$safe.$ext")
    }
    $dest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)
    $destDir = Split-Path -Parent $dest
    if ($destDir -and -not (Test-Path -LiteralPath $destDir)) { New-Item -ItemType Directory -Force -Path $destDir | Out-Null }

    $argList = @('export', $Chat, '-n', [string]$Limit, '-f', $Format, '-o', $dest)
    if ($Since) { $argList += @('--since', $Since) }
    if ($Until) { $argList += @('--until', $Until) }

    # 坑：wx export 会拉起常驻 daemon；若用管道捕获输出，daemon 继承管道写端会让读取端挂死。
    # Invoke-WxCapture 重定向到临时文件（不是管道），以目标文件是否生成作为成功判据。
    $res = Invoke-WxCapture $argList 600
    if ($res.TimedOut) {
        Write-Bad '导出超时（600 秒）。'
        return 1
    }
    if ($res.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $dest)) {
        Write-Bad ("导出失败（退出码 {0}）。" -f $res.ExitCode)
        if ($res.StdErr.Trim()) { Write-Info $res.StdErr.Trim() }
        Write-Info '可先运行 check 确认密钥状态。'
        return 1
    }
    $len = (Get-Item -LiteralPath $dest).Length
    Write-Info "[+] 文件: $dest  ($len 字节)"
    return 0
}

function Invoke-Favorites {
    $argList = @('favorites', '--json', '-n', [string]$Top)
    if ($Query) { $argList += @('--query', $Query) }
    if ($Type) { $argList += @('--type', $Type) }
    $res = Invoke-WxCapture $argList 120
    if ($res.TimedOut) { Write-Bad 'favorites 超时。'; return 1 }
    if ($res.ExitCode -ne 0) {
        Write-Bad ("favorites 失败（退出码 {0}）。" -f $res.ExitCode)
        if ($res.StdErr.Trim()) { Write-Info $res.StdErr.Trim() }
        return 1
    }
    try { $null = $res.StdOut | ConvertFrom-Json } catch {
        Write-Bad 'favorites 返回不是合法 JSON。'
        if ($res.StdErr.Trim()) { Write-Info $res.StdErr.Trim() }
        return 1
    }
    [Console]::Out.WriteLine($res.StdOut.TrimEnd())
    if ($res.StdErr.Trim()) { [Console]::Error.WriteLine($res.StdErr.Trim()) }
    return 0
}

function Invoke-Timeline {
    $argList = @('timeline', '--json', '-n', [string]$Top)
    if ($Since) { $argList += @('--since', $Since) }
    if ($Until) { $argList += @('--until', $Until) }
    if ($Type) { $argList += @('--type', $Type) }
    if ($Offset -gt 0) { $argList += @('--offset', [string]$Offset) }
    if ($After) { $argList += @('--after', $After) }
    $res = Invoke-WxCapture $argList 120
    if ($res.TimedOut) { Write-Bad 'timeline 超时。'; return 1 }
    if ($res.ExitCode -ne 0) {
        Write-Bad ("timeline 失败（退出码 {0}）。" -f $res.ExitCode)
        if ($res.StdErr.Trim()) { Write-Info $res.StdErr.Trim() }
        return 1
    }
    try { $null = $res.StdOut | ConvertFrom-Json } catch {
        Write-Bad 'timeline 返回不是合法 JSON。'
        if ($res.StdErr.Trim()) { Write-Info $res.StdErr.Trim() }
        return 1
    }
    [Console]::Out.WriteLine($res.StdOut.TrimEnd())
    if ($res.StdErr.Trim()) { [Console]::Error.WriteLine($res.StdErr.Trim()) }
    return 0
}

function Invoke-AttachmentExport {
    if (-not $Chat) { Write-Bad 'attachment-export 需要 -Chat "会话名"'; return 2 }
    if (-not (Test-Path -LiteralPath $Wx)) { Write-Bad (Get-WxMissingText); return 2 }
    $safeChat = ($Chat -replace '[\\/:*?"<>|]', '_').Trim()
    if (-not $safeChat) { $safeChat = 'chat' }
    if ($safeChat.Length -gt 60) { $safeChat = $safeChat.Substring(0, 60) }
    if (-not $OutDir) { $OutDir = Join-Path (Get-Location).Path ("wx-attachments-$safeChat") }
    $destDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir)
    if (-not (Test-Path -LiteralPath $destDir)) { New-Item -ItemType Directory -Force -Path $destDir | Out-Null }

    $listArgs = @('attachments', $Chat, '--kind', $Kind, '--json', '-n', [string]$Top)
    if ($Since) { $listArgs += @('--since', $Since) }
    if ($Until) { $listArgs += @('--until', $Until) }
    $res = Invoke-WxCapture $listArgs 120
    if ($res.TimedOut) { Write-Bad 'attachments 列表超时。'; return 1 }
    if ($res.ExitCode -ne 0) {
        Write-Bad ("attachments 失败（退出码 {0}）。" -f $res.ExitCode)
        if ($res.StdErr.Trim()) { Write-Info $res.StdErr.Trim() }
        return 1
    }
    try { $doc = $res.StdOut | ConvertFrom-Json } catch {
        Write-Bad 'attachments 返回不是合法 JSON。'
        return 1
    }
    $items = @()
    if ($doc -is [System.Array]) { $items = @($doc) }
    elseif ($doc -and $doc.PSObject.Properties['attachments']) { $items = @($doc.attachments) }
    if ($items.Count -eq 0) {
        Write-Info '没有找到符合条件的附件。'
        return 0
    }

    $ok = 0
    $failed = 0
    for ($i = 0; $i -lt $items.Count; $i++) {
        $item = $items[$i]
        $id = $null
        if ($item -and $item.PSObject.Properties['attachment_id']) { $id = [string]$item.attachment_id }
        if (-not $id) { $failed++; continue }
        $stamp = ''
        foreach ($k in @('time', 'timestamp', 'local_id')) {
            if ($item.PSObject.Properties[$k] -and $item.$k) { $stamp = [string]$item.$k; break }
        }
        $stamp = ($stamp -replace '[\\/:*?"<>|\s]', '_')
        if (-not $stamp) { $stamp = 'item' }
        $base = "img_{0:D3}_{1}" -f ($i + 1), $stamp
        $tmpOut = Join-Path $destDir ($base + '.part')
        $ex = Invoke-WxCapture @('extract', $id, '-o', $tmpOut, '--overwrite', '--json') 120
        if ($ex.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $tmpOut)) {
            $failed++
            Write-Info ("  ! [{0}] 导出失败: {1}" -f ($i + 1), $id)
            if ($ex.StdErr.Trim()) { Write-Info ("    " + $ex.StdErr.Trim()) }
            Remove-Item -LiteralPath $tmpOut -Force -ErrorAction SilentlyContinue
            continue
        }
        $fmt = ''
        try {
            $exDoc = $ex.StdOut | ConvertFrom-Json
            if ($exDoc -and $exDoc.PSObject.Properties['format']) { $fmt = [string]$exDoc.format }
        } catch { }
        $fmt = ($fmt -replace '[^A-Za-z0-9]', '').ToLowerInvariant()
        if (-not $fmt) { $fmt = 'bin' }
        $final = Join-Path $destDir ($base + '.' + $fmt)
        try {
            Move-Item -LiteralPath $tmpOut -Destination $final -Force
            $ok++
            Write-Info ("  + [{0}] {1}" -f ($i + 1), $final)
        } catch {
            $failed++
            Write-Info ("  ! [{0}] 重命名失败: {1}" -f ($i + 1), $_.Exception.Message)
            Remove-Item -LiteralPath $tmpOut -Force -ErrorAction SilentlyContinue
        }
    }
    Write-Info ("[+] 附件导出完成: 成功 {0}，失败 {1}；目录: {2}" -f $ok, $failed, $destDir)
    if ($failed -gt 0) { return 1 }
    return 0
}

function Invoke-Version {
    $manifest = Read-JsonFile $UpstreamManifest
    $wxOk = Test-Path -LiteralPath $Wx
    $wxVer = Get-WxVersion
    $sha = $null
    if ($wxOk) { $sha = Get-FileSha256 $Wx }

    Write-Info ('=' * 62)
    Write-Info 'wx-extract · 版本与完整性'
    Write-Info ('=' * 62)
    Write-Info ("包根目录      : {0}" -f $SkillRoot)
    Write-Info ("wx.exe 来源   : {0}" -f $WxInfo.SourceLabel)
    Write-Info ("wx.exe        : {0}" -f $(if ($wxOk) { $Wx } else { "缺失 -> $Wx" }))
    if (-not $wxOk -and $WxInfo.Error) { Write-Info ("                {0}" -f $WxInfo.Error) }
    Write-Info ("wx 版本       : {0}" -f $(if ($wxVer) { $wxVer } else { '未知' }))
    if ($wxOk) {
        Write-Info ("wx.exe 大小   : {0} 字节" -f (Get-Item -LiteralPath $Wx).Length)
        Write-Info ("wx.exe SHA256 : {0}" -f $sha)
    }

    $expectedSha = $null
    if ($manifest) {
        $uRepo = ''
        $uVer = ''
        $uCommit = ''
        if ($manifest.PSObject.Properties['upstream_repo']) { $uRepo = [string]$manifest.upstream_repo }
        if ($manifest.PSObject.Properties['upstream_version']) { $uVer = [string]$manifest.upstream_version }
        if ($manifest.PSObject.Properties['upstream_commit']) { $uCommit = [string]$manifest.upstream_commit }
        if ($manifest.PSObject.Properties['binary_sha256']) { $expectedSha = [string]$manifest.binary_sha256 }
        Write-Info ("上游          : {0} @ {1} ({2})" -f $uRepo, $uVer, $uCommit)
    } else {
        Write-Info '上游          : UPSTREAM.json 缺失或无法解析'
    }

    if ($expectedSha) {
        if ($sha -and $sha -eq $expectedSha) {
            Write-Info '完整性        : OK（与 UPSTREAM.json 一致）'
        } else {
            Write-Info ("完整性        : 不一致（清单记录 {0}）" -f $expectedSha)
        }
    } else {
        Write-Info '完整性        : 无法校验（缺少 binary_sha256）'
    }
    $ctx = Get-ConfigContext
    Write-Info ("配置路径      : {0} [{1}]" -f $ctx.CfgPath, $ctx.Source)
    Write-Info ("密钥路径      : {0}" -f $ctx.KeysPath)
    Write-Info ("PowerShell    : {0}" -f $PSVersionTable.PSVersion.ToString())

    if (-not $wxOk) { return 1 }
    if ($expectedSha -and $sha -and $sha -ne $expectedSha) { return 1 }
    return 0
}

function Invoke-Bin {
    $loc = Resolve-WxBinary -SkillRoot $SkillRoot
    Write-Info ('=' * 62)
    Write-Info 'wx-extract · wx.exe 路径解析'
    Write-Info ('=' * 62)
    Write-Info ("解析顺序      : 环境变量 WX_EXTRACT_BIN > 配置文件 {0} > 包内 {1} > 默认外部 {2}" -f $loc.ConfigPath, $loc.Bundled, $loc.DefaultExternal)
    Write-Info ("当前来源      : {0}" -f $loc.SourceLabel)
    Write-Info ("wx.exe 路径   : {0}" -f $loc.Path)
    if ($loc.EnvVar) { Write-Info ("环境变量值    : {0}" -f $loc.EnvVar) }
    if (-not $loc.Exists) {
        if ($loc.Error) { Write-Bad $loc.Error }
        return 1
    }
    $ver = Get-WxVersion
    $sha = Get-FileSha256 $loc.Path
    $size = (Get-Item -LiteralPath $loc.Path).Length
    Write-Info ("wx 版本       : {0}" -f $(if ($ver) { $ver } else { '未知' }))
    Write-Info ("文件大小      : {0} 字节（{1:N1} MB）" -f $size, ($size / 1MB))
    Write-Info ("SHA256        : {0}" -f $sha)
    $manifest = Read-JsonFile $UpstreamManifest
    $expectedSha = $null
    if ($manifest -and $manifest.PSObject.Properties['binary_sha256']) { $expectedSha = [string]$manifest.binary_sha256 }
    if ($expectedSha) {
        if ($sha -and $sha -eq $expectedSha) {
            Write-Info '完整性        : OK（与 UPSTREAM.json 一致）'
        } else {
            Write-Info ("完整性        : 不一致（清单记录 {0}）" -f $expectedSha)
            return 1
        }
    } else {
        Write-Info '完整性        : 无法校验（缺少 binary_sha256）'
    }
    return 0
}

function Invoke-SetBin {
    if (-not $BinPath) {
        Write-Bad '用法: toolkit set-bin -BinPath "D:\tools\wx.exe"'
        return 2
    }
    $p = $BinPath.Trim()
    if ($p.Length -ge 2 -and (($p.StartsWith('"') -and $p.EndsWith('"')) -or ($p.StartsWith("'") -and $p.EndsWith("'")))) {
        $p = $p.Substring(1, $p.Length - 2).Trim()
    }
    $p = [Environment]::ExpandEnvironmentVariables($p)
    try { $p = [IO.Path]::GetFullPath($p) } catch { }
    if (Test-Path -LiteralPath $p -PathType Container) {
        Write-Bad "请填写 wx.exe 文件路径，不要填目录：$p"
        return 2
    }
    if (-not (Test-Path -LiteralPath $p -PathType Leaf)) {
        Write-Bad "文件不存在：$p"
        Write-Info '请先把 wx.exe 放到目标位置，再运行本命令。'
        return 2
    }
    Write-JsonFile $BinConfigPath ([pscustomobject]@{ wx_exe = $p })
    Write-Info ("已保存外部 wx.exe 路径到配置文件：{0}" -f $BinConfigPath)
    Write-Info ("wx.exe: {0}" -f $p)
    $envSet = ''
    try { $envSet = [Environment]::GetEnvironmentVariable('WX_EXTRACT_BIN', 'Process') } catch { }
    if (-not $envSet) { try { $envSet = [Environment]::GetEnvironmentVariable('WX_EXTRACT_BIN', 'User') } catch { } }
    if (-not $envSet) { try { $envSet = [Environment]::GetEnvironmentVariable('WX_EXTRACT_BIN', 'Machine') } catch { } }
    if ($envSet) { Write-Info '提示：当前已设置环境变量 WX_EXTRACT_BIN，它的优先级高于配置文件。' }
    Write-Info '可运行 toolkit bin 或 toolkit version 查看实际生效路径与完整性。'
    return 0
}

function Invoke-CheckUpdate {
    $manifest = Read-JsonFile $UpstreamManifest
    $current = $null
    if ($manifest -and $manifest.PSObject.Properties['upstream_version']) { $current = [string]$manifest.upstream_version }
    if (-not $current) {
        $v = Get-WxVersion
        if ($v -match '(\d+\.\d+\.\d+)') { $current = $Matches[1] }
    }
    Write-Info ("当前版本: {0}" -f $(if ($current) { $current } else { '未知' }))

    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    } catch { }
    $url = 'https://raw.githubusercontent.com/jackwener/wx-cli-again/main/Cargo.toml'
    try {
        $resp = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 15
        $text = [string]$resp.Content
    } catch {
        Write-Bad ("无法访问上游版本信息: {0}" -f $_.Exception.Message)
        return 2
    }
    if ($text -notmatch '(?m)^version\s*=\s*"([^"]+)"') {
        Write-Bad '未能从上游 Cargo.toml 解析版本号。'
        return 2
    }
    $latest = $Matches[1]
    Write-Info ("上游最新: {0}" -f $latest)
    if (-not $current) { return 2 }
    if ($latest -eq $current) {
        Write-Info '结论：已是当前上游最新版本。'
        return 0
    }
    try {
        $curV = [version]$current
        $latV = [version]$latest
        if ($latV -le $curV) {
            Write-Info '结论：本地版本不低于上游 main 版本。'
            return 0
        }
    } catch { }
    Write-Info '结论：发现上游新版本。'
    Write-Info '  上游主开发仓（botiverse/wx-cli）为 private；请从 jackwener/wx-cli-again 的 Release 或源码构建获取新二进制，'
    Write-Info '  然后更新 wx.exe（包内 bin\wx.exe 或外部路径）与 UPSTREAM.json 的 upstream_version/upstream_commit/binary_sha256。'
    return 1
}

function Invoke-Selftest {
    $results = New-Object System.Collections.Generic.List[object]

    # 1 运行时
    $wxOk = Test-Path -LiteralPath $Wx
    $ver = Get-WxVersion
    $verOk = $ver -and ($ver -match '^wx\s+\d+\.\d+\.\d+')
    $results.Add([pscustomobject]@{ Name = 'wx.exe 存在'; Ok = $wxOk; Detail = $(if ($wxOk) { $Wx } else { '缺失' }) })
    $locOk = $wxOk -and $WxInfo.Exists -and $WxInfo.Path
    $locDetail = "$($WxInfo.SourceLabel): $($WxInfo.Path)"
    if ($WxInfo.Error) { $locDetail = $WxInfo.Error }
    $results.Add([pscustomobject]@{ Name = 'wx.exe 路径解析'; Ok = [bool]$locOk; Detail = $locDetail })
    $results.Add([pscustomobject]@{ Name = 'wx --version 可运行'; Ok = [bool]$verOk; Detail = $(if ($ver) { $ver } else { '无输出' }) })

    # 2 完整性
    $manifest = Read-JsonFile $UpstreamManifest
    $expectedSha = $null
    if ($manifest -and $manifest.PSObject.Properties['binary_sha256']) { $expectedSha = [string]$manifest.binary_sha256 }
    $shaOk = $false
    $shaDetail = '缺少 UPSTREAM.json 或 binary_sha256'
    if ($wxOk -and $expectedSha) {
        $actualSha = Get-FileSha256 $Wx
        $shaOk = ($actualSha -and $actualSha -eq $expectedSha)
        $shaDetail = if ($shaOk) { '一致' } else { "不一致: $actualSha" }
    }
    $results.Add([pscustomobject]@{ Name = 'wx.exe SHA256 与清单一致'; Ok = [bool]$shaOk; Detail = $shaDetail })

    # 3 关键子命令
    $helpRes = Invoke-WxCapture @('--help') 30
    $missing = @()
    foreach ($cmd in @('sessions', 'history', 'search', 'favorites', 'timeline', 'watch', 'attachments', 'extract', 'media', 'doctor')) {
        if ($helpRes.StdOut -notmatch ("(?m)^\s*" + [regex]::Escape($cmd) + "\s")) { $missing += $cmd }
    }
    $helpOk = ($helpRes.ExitCode -eq 0 -and $missing.Count -eq 0)
    $helpDetail = if ($missing.Count -eq 0) { '核心子命令齐全' } else { '缺少: ' + ($missing -join ', ') }
    $results.Add([pscustomobject]@{ Name = 'wx --help 核心子命令齐全'; Ok = [bool]$helpOk; Detail = $helpDetail })

    # 4 doctor --json
    $docRes = Invoke-WxCapture @('doctor', '--json') 60
    $docOk = $false
    $docDetail = "退出码 $($docRes.ExitCode)"
    if ($docRes.ExitCode -eq 0 -and $docRes.StdOut.Trim()) {
        try {
            $d = $docRes.StdOut | ConvertFrom-Json
            $docOk = ($null -ne $d.checks)
            $docDetail = "checks=$(@($d.checks).Count)"
        } catch {
            $docDetail = '返回非 JSON'
        }
    }
    $results.Add([pscustomobject]@{ Name = 'wx doctor --json 可解析'; Ok = [bool]$docOk; Detail = $docDetail })

    # 5 PBKDF2-HMAC-SHA512 标准向量
    $pbOk = $false
    $pbDetail = ''
    try {
        $key = Get-Pbkdf2Sha512_32 ([Text.Encoding]::UTF8.GetBytes('password')) ([Text.Encoding]::UTF8.GetBytes('salt')) 1
        $hex = ConvertTo-Hex $key
        $expect = '867f70cf1ade02cff3752599a3a53dc4af34c7a669815ae5d513554e1c8cf252'
        $pbOk = ($hex -eq $expect)
        $pbDetail = $hex
    } catch {
        $pbDetail = $_.Exception.Message
    }
    $results.Add([pscustomobject]@{ Name = 'PBKDF2-HMAC-SHA512 标准向量'; Ok = [bool]$pbOk; Detail = $pbDetail })

    # 6 SQLCipher 首页 HMAC 合成向量（独立实现生成）
    $hmOk = $false
    $hmDetail = ''
    try {
        $page = New-Object byte[] 4096
        for ($i = 0; $i -lt 4096; $i++) { $page[$i] = [byte](($i * 31 + 7) -band 0xFF) }
        for ($i = 0; $i -lt 16; $i++) { $page[$i] = [byte]$i }
        $encKey = New-Object byte[] 32
        for ($i = 0; $i -lt 32; $i++) { $encKey[$i] = [byte](0x20 + $i) }
        $macHex = '71fe653b6293a14894c4cdc9c8fa6eef756c4067c26e534a1119c50980bff77b0122c0e822524172d094f786e29a4c83300b688a939d83f617a53ff6ea91389f'
        for ($i = 0; $i -lt 64; $i++) { $page[4032 + $i] = [Convert]::ToByte($macHex.Substring($i * 2, 2), 16) }
        $good = Test-PageHmac $page $encKey
        $page[100] = $page[100] -bxor 0xFF
        $tampered = Test-PageHmac $page $encKey
        $hmOk = ($good -and (-not $tampered))
        $hmDetail = "valid=$good tampered=$tampered"
    } catch {
        $hmDetail = $_.Exception.Message
    }
    $results.Add([pscustomobject]@{ Name = 'SQLCipher 首页 HMAC 校验'; Ok = [bool]$hmOk; Detail = $hmDetail })

    # 7 账号目录扫描与配置解析
    $accOk = $false
    $accDetail = ''
    try {
        $dirs = @(Get-AccountDirs)
        $ctx = Get-ConfigContext
        $accOk = $true
        $accDetail = "检测到 $($dirs.Count) 个账号目录；配置源=$($ctx.Source)"
    } catch {
        $accDetail = $_.Exception.Message
    }
    $results.Add([pscustomobject]@{ Name = '账号目录扫描与配置解析'; Ok = [bool]$accOk; Detail = $accDetail })

    Write-Info ('=' * 62)
    Write-Info 'wx-extract · 离线自测'
    Write-Info ('=' * 62)
    $passed = 0
    $failed = 0
    foreach ($r in $results) {
        $tag = if ($r.Ok) { 'PASS' } else { 'FAIL' }
        if ($r.Ok) { $passed++ } else { $failed++ }
        $detail = ''
        if ($r.Detail) { $detail = " ($($r.Detail))" }
        Write-Info ("[{0}] {1}{2}" -f $tag, $r.Name, $detail)
    }
    Write-Info ('-' * 62)
    Write-Info ("结果: {0} 通过，{1} 失败" -f $passed, $failed)
    if ($failed -eq 0) { return 0 }
    return 1
}

# ---------------------------------------------------------------- 入口
switch ($Action) {
    'check' { exit (Show-Check) }
    'accounts' { exit (Show-Accounts) }
    'use' { exit (Invoke-Use) }
    'refresh' { exit (Invoke-Refresh) }
    'export' { exit (Invoke-Export) }
    'favorites' { exit (Invoke-Favorites) }
    'timeline' { exit (Invoke-Timeline) }
    'attachment-export' { exit (Invoke-AttachmentExport) }
    'version' { exit (Invoke-Version) }
    'bin' { exit (Invoke-Bin) }
    'set-bin' { exit (Invoke-SetBin) }
    'check-update' { exit (Invoke-CheckUpdate) }
    'selftest' { exit (Invoke-Selftest) }
}
