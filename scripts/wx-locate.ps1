# 定位 wx.exe：环境变量 > 用户配置文件 > 包内 bin\wx.exe > 默认外部目录
function Resolve-WxBinary {
    param([string]$SkillRoot)

    $bundled = Join-Path $SkillRoot 'bin\wx.exe'
    $cliHome = Join-Path $env:USERPROFILE '.wx-cli'
    $configPath = Join-Path $cliHome 'wx-extract.json'
    $defaultExternal = Join-Path $cliHome 'bin\wx.exe'
    $envName = 'WX_EXTRACT_BIN'

    $result = [ordered]@{
        Path = $bundled
        Source = 'missing'
        SourceLabel = '未找到'
        Exists = $false
        Error = ''
        EnvVar = ''
        ConfigPath = $configPath
        DefaultExternal = $defaultExternal
        Bundled = $bundled
    }

    $normalize = {
        param([string]$p)
        if ($null -eq $p) { return '' }
        $s = ([string]$p).Trim()
        if ($s.Length -ge 2 -and (($s.StartsWith('"') -and $s.EndsWith('"')) -or ($s.StartsWith("'") -and $s.EndsWith("'")))) {
            $s = $s.Substring(1, $s.Length - 2).Trim()
        }
        if (-not $s) { return '' }
        $s = [Environment]::ExpandEnvironmentVariables($s)
        try { return [IO.Path]::GetFullPath($s) } catch { return $s }
    }

    $setResult = {
        param([string]$path, [string]$source, [string]$label)
        $result.Path = $path
        $result.Source = $source
        $result.SourceLabel = $label
        if (Test-Path -LiteralPath $path -PathType Container) {
            $result.Exists = $false
            $result.Error = "$label 指向的是目录，请填写 wx.exe 文件的完整路径（例如 ...\bin\wx.exe）"
            return $true
        }
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            $result.Exists = $true
            return $true
        }
        $result.Exists = $false
        $result.Error = "$label 指向的文件不存在：$path"
        return $true
    }

    # 1. 环境变量（Process > User > Machine，兼容 setx 后未重启的进程）
    $envVal = ''
    foreach ($scope in @('Process', 'User', 'Machine')) {
        try { $v = [Environment]::GetEnvironmentVariable($envName, $scope) } catch { $v = $null }
        if ($v) { $envVal = $v; break }
    }
    if ($envVal) {
        $result.EnvVar = $envVal
        $p = & $normalize $envVal
        [void](& $setResult $p "env:$envName" "环境变量 $envName")
        return [pscustomobject]$result
    }

    # 2. 用户配置文件 ~/.wx-cli/wx-extract.json 中的 wx_exe
    $cfgError = ''
    if (Test-Path -LiteralPath $configPath) {
        try {
            $cfg = ([IO.File]::ReadAllText($configPath, [Text.Encoding]::UTF8) | ConvertFrom-Json)
            if ($cfg -and $cfg.PSObject.Properties['wx_exe'] -and $cfg.wx_exe) {
                $p = & $normalize ([string]$cfg.wx_exe)
                [void](& $setResult $p "config:$configPath" "配置文件 $configPath")
                return [pscustomobject]$result
            }
        } catch {
            $cfgError = "配置文件无法解析：$configPath"
        }
    }

    # 3. 包内 bin\wx.exe（默认优先兼容）
    if (Test-Path -LiteralPath $bundled -PathType Leaf) {
        $result.Path = $bundled
        $result.Source = 'bundled'
        $result.SourceLabel = '包内 bin\wx.exe'
        $result.Exists = $true
        return [pscustomobject]$result
    }

    # 4. 默认外部目录 %USERPROFILE%\.wx-cli\bin\wx.exe
    if (Test-Path -LiteralPath $defaultExternal -PathType Leaf) {
        $result.Path = $defaultExternal
        $result.Source = 'external-default'
        $result.SourceLabel = '默认外部目录'
        $result.Exists = $true
        return [pscustomobject]$result
    }

    $result.Path = $bundled
    $result.Source = 'missing'
    $result.SourceLabel = '未找到'
    $result.Exists = $false
    $msg = "找不到 wx.exe。已检查：环境变量 $envName、配置文件 $configPath、包内 $bundled、默认外部 $defaultExternal"
    if ($cfgError) { $msg = $cfgError + '；' + $msg }
    $result.Error = $msg
    return [pscustomobject]$result
}
