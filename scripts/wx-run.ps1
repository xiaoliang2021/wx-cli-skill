# 静默透传 wx.exe：清理失效的 daemon.lock，避免 daemon 启动时调用 tasklist 弹出控制台窗口。
# 用法：powershell -NoProfile -ExecutionPolicy Bypass -File scripts\wx-run.ps1 <wx 参数...>
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$SkillRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'wx-locate.ps1')
$WxInfo = Resolve-WxBinary -SkillRoot $SkillRoot
$Wx = $WxInfo.Path
$CliHome = Join-Path $env:USERPROFILE '.wx-cli'
$Utf8Enc = [System.Text.Encoding]::UTF8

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

function Quote-Arg([string]$a) {
    if ($a -match '[\s"]') { return '"' + ($a -replace '"', '\"') + '"' }
    return $a
}

if (-not $WxInfo.Exists -or -not (Test-Path -LiteralPath $Wx)) {
    if ($WxInfo.Error) { [Console]::Error.WriteLine($WxInfo.Error) } else { [Console]::Error.WriteLine("找不到 $Wx") }
    exit 1
}
if ($args.Count -eq 0) {
    & $Wx --help
    exit $LASTEXITCODE
}

Clear-StaleDaemonLock

# watch 需要流式输出，直接透传。
if ([string]$args[0] -eq 'watch') {
    $forwardArgs = @($args)
    & $Wx @forwardArgs
    exit $LASTEXITCODE
}

$argStr = ($args | ForEach-Object { Quote-Arg ([string]$_) }) -join ' '
Get-ChildItem -LiteralPath $env:TEMP -Filter 'wxrun_*.tmp' -File -ErrorAction SilentlyContinue |
    Where-Object { $_.LastWriteTime -lt (Get-Date).AddMinutes(-10) } |
    Remove-Item -Force -ErrorAction SilentlyContinue
$id = [guid]::NewGuid().ToString('N')
$logOut = Join-Path $env:TEMP ("wxrun_${id}_out.tmp")
$logErr = Join-Path $env:TEMP ("wxrun_${id}_err.tmp")
try {
    # 用 CreateProcessW(bInheritHandles=false, CREATE_NO_WINDOW) 启动隐藏 cmd 并重定向到文件：
    # 子进程树不继承调用方的 stdout 管道，避免常驻 daemon 持有管道导致外层 shell 等待不退出。
    $cmdLine = '"' + $env:ComSpec + '" /d /s /c ""' + $Wx + '" ' + $argStr + ' > "' + $logOut + '" 2> "' + $logErr + '""'
    $rc = [WxSilent.Runner]::RunHidden($cmdLine)
    try { [Console]::Out.Write((Read-SharedText $logOut)) } catch { }
    try { [Console]::Error.Write((Read-SharedText $logErr)) } catch { }
    exit [int]$rc
} finally {
    Remove-Item -LiteralPath $logOut -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $logErr -Force -ErrorAction SilentlyContinue
}
