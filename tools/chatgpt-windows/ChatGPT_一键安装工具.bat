@echo off
setlocal DisableDelayedExpansion
set "PSModulePath=%SystemRoot%\System32\WindowsPowerShell\v1.0\Modules"
chcp 65001 >nul
set "OAI_SELF=%~f0"
set "OAI_CHECK="
set "OAI_SOURCE="
if /i "%~1"=="/check" (
    set "OAI_CHECK=1"
    set "OAI_SOURCE=%~f2"
)
set "OAI_PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "OAI_PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%OAI_PS%" (echo Windows PowerShell not found & pause & exit /b 1)
"%OAI_PS%" -NoProfile -Command "$ErrorActionPreference='Stop';$s=[IO.File]::ReadAllText($env:OAI_SELF);$mark='#'+'PS_BODY'; & ([scriptblock]::Create($s.Substring($s.IndexOf($mark)+$mark.Length)))"
set "rc=%errorlevel%"
if not defined OAI_CHECK pause
exit /b %rc%
#PS_BODY
# ChatGPT_一键安装工具 | Blade-H1kar1 | https://github.com/Blade-H1kar1/Toolbox
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.Encoding]::UTF8
$dir=[IO.Path]::GetDirectoryName($env:OAI_SELF)
$check=$env:OAI_CHECK -eq '1'
if ($check -and $env:OAI_SOURCE) {$dir=$env:OAI_SOURCE}
$report=[Collections.Generic.List[string]]::new()
$report.Add('ChatGPT_一键安装工具  V2.3  安装诊断')
$stage='环境检查'
$publisher='CN=50BDFD77-8903-4850-9FFE-6E8522F64D5B'
$messages=@{
 '0x80073CF0'='无法打开安装包，请重新下载完整的官方 MSIX。'
 '0x80073CF3'='依赖、架构或包冲突，请核对配套组件与已安装版本。'
 '0x80073CF4'='安装空间不足，请清理系统盘后重试。'
 '0x80073CF6'='应用注册失败，请查看本次部署诊断。'
 '0x80073CF9'='Windows 部署失败，请查看本次部署诊断。'
 '0x80073CFB'='系统阻止重复安装，请检查已安装版本。'
 '0x80073CFE'='Windows 应用存储库损坏，请先修复系统。'
 '0x80073CFF'='系统安装许可或旁加载条件不满足，请核对授权文件和系统策略。'
 '0x80073D01'='系统策略阻止部署，请联系系统管理员。'
 '0x80073D02'='文件被占用，请保存工作，退出相关程序后重试。'
 '0xC1570118'='电脑里还留着更新的版本。请尝试恢复新版，或下载更新的安装包。'
 '0x80073D06'='系统已有更高版本，请使用更新的安装包。'
 '0x80073D26'='已安装其他版本的服务，请重启后使用最新安装包。'
 '0x80073D28'='此包需要管理员权限，请在原账户下允许提权。'
 '0x80070430'='服务正在等待删除，请重启电脑后再运行。'
 '0x80070490'='未找到所需项目，请检查安装文件和系统部署记录。'
 '0x80070005'='访问被拒绝，请检查权限和设备管理策略。'
 '0x800704C7'='已取消授权。'
}
# Windows 未提供进度时，显示往返动画和真实用时。
function Wait-InstallStep($label,$worker,$pending) {
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $last=-1
    $inline=![Console]::IsOutputRedirected
    try {
        do {
            $sec=[int][math]::Floor($sw.Elapsed.TotalSeconds)
            $tick=[int][math]::Floor($sw.Elapsed.TotalMilliseconds/220)
            $pos=9-[math]::Abs(9-($tick%18))
            $bar=(' '*$pos)+'===='+(' '*(9-$pos))
            $pct=-1
            if ($pending -and $worker.Streams.Progress.Count) {
                $event=$worker.Streams.Progress[-1]
                if ($event.RecordType -eq 'Processing') {$pct=$event.PercentComplete}
            }
            if ($pct -ge 0 -and $pct -le 100) {
                $n=[int][math]::Floor(13*$pct/100)
                $bar=('='*$n)+(' '*(13-$n)) + "] $pct%"
            } else {$bar+=']'}
            $line="  [$bar  $label  已用 $sec 秒    "
            if ($inline) {Write-Host ("`r"+$line) -NoNewline -ForegroundColor Cyan}
            elseif ($sec -ne $last -and $sec%5 -eq 0) {Write-Host $line}
            $last=$sec
            if ($pending) {$done=$pending.AsyncWaitHandle.WaitOne(220)}
            else {$done=$worker.WaitForExit(220)}
        } until ($done)
    } finally {
        if ($inline) {Write-Host ''}
    }
}
function Invoke-UserStep($label,$action,$value) {
    $ps=[PowerShell]::Create()
    try {
        $null=$ps.AddScript('$ErrorActionPreference="Stop"; & {'+$action.ToString()+'} $args[0]').AddArgument($value)
        $async=$ps.BeginInvoke()
        Wait-InstallStep $label $ps $async
        try {$ps.EndInvoke($async)}
        catch {
            if ($ps.Streams.Error.Count) {throw $ps.Streams.Error[0]}
            throw $_.Exception.GetBaseException()
        }
        if ($ps.HadErrors -and $ps.Streams.Error.Count) {throw $ps.Streams.Error[0]}
    } finally {$ps.Dispose()}
}
function Register-ForUser($family) {
    Invoke-UserStep '正在添加到开始菜单' {param($id) Add-AppxPackage -RegisterByFamilyName -MainPackage $id -ErrorAction Stop} $family
}
function Stop-Install([string]$reason) {
    $ex=[InvalidOperationException]::new($reason)
    $ex.Data['public']=$reason
    throw $ex
}
function Read-SafeXml($stream) {
    $settings=[Xml.XmlReaderSettings]::new()
    $settings.DtdProcessing='Prohibit'
    $settings.XmlResolver=$null
    $settings.MaxCharactersInDocument=4194304
    $reader=[Xml.XmlReader]::Create($stream,$settings)
    try {
        $doc=[Xml.XmlDocument]::new()
        $doc.XmlResolver=$null
        $doc.Load($reader)
        return $doc
    } finally { $reader.Dispose() }
}
function Read-MainPackage($file) {
    $zip=[IO.Compression.ZipFile]::OpenRead($file.FullName)
    try {
        $entry=$zip.GetEntry('AppxManifest.xml')
        if (!$entry -or $entry.Length -gt 4MB) { return }
        $stream=$entry.Open()
        try { $manifest=Read-SafeXml $stream } finally { $stream.Dispose() }
        $root=$manifest.Package
        $id=$root.Identity
        if ($id.Name -notin 'OpenAI.Codex','OpenAI.ChatGPT','OpenAI.ChatGPT-Desktop' -or $id.Publisher -ne $publisher) { return }
        $app=$root.Applications.Application | Where-Object Id -eq 'App' | Select-Object -First 1
        if (!$app) { return }
        $label=[string]$root.Properties.DisplayName
        if ($label -notin 'ChatGPT','Codex') {
            $label=if ($app.Executable -match '(^|[\\/])Codex\.exe$') {'Codex'} else {'ChatGPT'}
        }
        $min=$root.Dependencies.TargetDeviceFamily | Where-Object Name -eq 'Windows.Desktop' | Select-Object -First 1
        if (!$min) { $min=$root.Dependencies.TargetDeviceFamily | Where-Object Name -eq 'Windows.Universal' | Select-Object -First 1 }
        if (!$min.MinVersion -or !$id.Version) { return }
        [pscustomobject]@{Name=$id.Name; Family=$id.Name+'_2p2nqsd0c76g0'; Label=$label; File=$file
            Version=[version]$id.Version; Arch=$id.ProcessorArchitecture; Min=[version]$min.MinVersion; AppId=$app.Id}
    } finally { $zip.Dispose() }
}
function Select-MainPackage($files,$arch,$os) {
    $found=@(foreach ($file in $files) {
        try { Read-MainPackage $file } catch { Write-Host "跳过无法读取的包 $($file.Name)" -ForegroundColor Yellow }
    })
    if (!$found.Count) {Stop-Install '未找到可识别的 OpenAI 主程序。请完整解压，将官方 MSIX 和工具放在同一文件夹，检查下载是否完整。'}
    $matching=@($found | Where-Object Arch -in $arch,'neutral')
    if (!$matching.Count) {Stop-Install "安装包架构不匹配，请下载 $arch 版。"}
    $ok=@($matching | Where-Object {$_.Min -le $os} | Sort-Object Version -Descending)
    if (!$ok.Count) {Stop-Install "Windows 版本过低，安装包至少需要 $(($matching | Sort-Object Min | Select-Object -First 1).Min)。"}
    if (@($ok.Name | Sort-Object -Unique).Count -gt 1) {Stop-Install '文件夹包含不同产品，请仅保留要安装的产品及配套授权文件。'}
    return $ok[0]
}
function Find-License($files,$family) {
    foreach ($file in $files) {
        if ($file.Length -gt 4MB) {continue}
        try {
            $stream=$file.OpenRead()
            try {$xml=Read-SafeXml $stream} finally {$stream.Dispose()}
            if ([string]$xml.License.Binding.PFM -eq $family -and $xml.License.Signature) {return $file.FullName}
        } catch {continue}
    }
}
function Get-CurrentPackage($pkg) {
    Get-AppxPackage -Name $pkg.Name -ErrorAction Stop | Where-Object PackageFamilyName -eq $pkg.Family |
        Sort-Object {[version]$_.Version} -Descending | Select-Object -First 1
}
function Test-Ready($current,$pkg) {
    return ($null -ne $current -and $current.PackageFamilyName -eq $pkg.Family -and [version]$current.Version -ge $pkg.Version -and [string]$current.Status -eq 'Ok')
}
function Get-Codes($err) {
    $msg="$($err.Exception.Message) $($err.ErrorDetails.Message)"
    $codes=@([regex]::Matches($msg,'(?i)0x[0-9a-f]{8}') | ForEach-Object {$_.Value})
    if (!$codes.Count -and !$err.Exception.Data['public']) {$codes+=('0x{0:X8}' -f $err.Exception.HResult)}
    $codes | Select-Object -Unique
}
function Write-FailureInfo($err,$since,$name) {
    $codes=@(Get-Codes $err)
    $report.Add("$stage  " + ($codes -join ' '))
    $details="$($err.Exception.Message) $($err.ErrorDetails.Message)"
    $events=@()
    if ($details -match '(?i)ActivityId\]?\s*[:=]?\s*\{?([0-9a-f-]{36})') {
        try {$events=@(Get-AppxLog -ActivityId ([guid]$Matches[1]) -ErrorAction Stop |
            Where-Object {$null -eq $_.Level -or $_.Level -in 1,2})} catch {}
    }
    if (!$events.Count -and $since -and $name) {
        try {
            $identity=[regex]::Escape($name)+'(?:_'+[regex]::Escape([string]$pkg.Version)+'_|_2p2nqsd0c76g0\b|(?=[\s,]))'
            $events=@(Get-WinEvent -FilterHashtable @{LogName='Microsoft-Windows-AppXDeploymentServer/Operational';StartTime=$since;EndTime=(Get-Date);Level=2} -MaxEvents 80 -ErrorAction Stop |
                Where-Object {$_.Message -match $identity})
        } catch {}
    }
    $extra=@($events | ForEach-Object {[regex]::Matches($_.Message,'(?i)0x[89a-f][0-9a-f]{7}\b')} |
        ForEach-Object {$_.Value} | Select-Object -Unique -First 8)
    if ($extra.Count) {$report.Add('关联事件代码  '+($extra -join ' '))}
    $codes=@(($codes+$extra) | Select-Object -Unique)
    $specific=$codes | Where-Object {$_ -notin '0x80073CF6','0x80073CF9' -and $messages[$_]} | Select-Object -First 1
    $summary=if ($err.Exception.Data['public']) {$err.Exception.Data['public']}
        elseif ($specific) {$report.Add("优先处理 $specific"); $messages[$specific]}
        elseif ($codes -contains '0x80073CF6') {'Windows 没能添加这个应用，未找到更具体的原因。请保存工作，重启后再试一次。'}
        else {"这一步没有完成（$stage）。请按下面的提示处理。"}
    if ($specific -eq '0x80073D26' -and $name -eq 'OpenAI.Codex' -and $serviceVersion -and $serviceVersion -ne $pkg.Version) {
        $summary="Windows 报告后台组件版本冲突。电脑上的沙盒组件是 $serviceVersion，安装包是 $($pkg.Version)。请先重启电脑，再用最新版安装包重试。"
    }
    $report.Add($summary)
    Write-Host "  [没有装好] $summary" -ForegroundColor Yellow
    foreach ($code in ($codes | Select-Object -Unique)) {
        if ($code -eq $specific) {Write-Host "  错误代码 $code";continue}
        if ($specific -and $code -in '0x80073CF6','0x80073CF9') {continue}
        if ($messages[$code]) {Write-Host "$code  $($messages[$code])" -ForegroundColor Yellow; $report.Add("$code  $($messages[$code])")}
    }
    if (!$err.Exception.Data['public'] -and !($codes | Where-Object {$messages[$_]})) {
        Write-Host '  请先保存工作，重启电脑后再试一次。仍然失败时，请保留下面的错误代码。'
        Write-Host "  错误代码 $($codes -join ' ')"
    }
    if ($check) {return}
    foreach ($folder in @($dir,[IO.Path]::GetTempPath())) {
        try {
            $path=Join-Path $folder ('安装诊断-'+(Get-Date -Format 'yyyyMMdd-HHmmss-fff')+'.txt')
            $out=[IO.File]::Open($path,'CreateNew','Write')
            try {
                $bytes=[Text.Encoding]::UTF8.GetBytes([char]0xFEFF+($report -join [Environment]::NewLine))
                $out.Write($bytes,0,$bytes.Length)
            } finally {$out.Dispose()}
            Write-Host "  需要别人帮忙时，可以把下面这个文件发给对方。`n  $path"
            return
        } catch {}
    }
    Write-Host '无法写入诊断文件，请记录屏幕上的错误码。'
}
# 只将需要管理员权限的部署步骤放到子进程。
function Invoke-AdminStep($path,$license,$sid,$repairFamily,$targetVersion,$mode,$services) {
    $ErrorActionPreference='Stop'
    try {
        if ($mode -eq 'services') {
            foreach ($component in ($services -split ',')) {
                if ($component -notin 'AppXSvc','ClipSVC','StateRepository') {exit 1204}
                if ((Get-Service -Name $component -ErrorAction Stop).StartType -eq 'Disabled') {
                    Set-Service -Name $component -StartupType Manual -ErrorAction Stop
                }
            }
            exit 0
        }
        if ($mode -eq 'offline') {
            Add-AppxProvisionedPackage -Online -PackagePath $path -SkipLicense -ErrorAction Stop | Out-Null
            exit 0
        }
        if ($repairFamily) {
            # 只处理用户确认过的单条高版本预配记录。任何账户仍在使用、查询不完整或版本不明时停止。
            if (!$license -or ($mode -ne 'probe' -and $sid -ne [Security.Principal.WindowsIdentity]::GetCurrent().User.Value) -or
                $repairFamily -notmatch '^OpenAI\.(Codex|ChatGPT|ChatGPT-Desktop)_2p2nqsd0c76g0$') {exit 1202}
            $name=$repairFamily.Split('_')[0]
            try {$records=@(Get-AppxProvisionedPackage -Online -ErrorAction Stop | Where-Object {
                $_.DisplayName -eq $name -and $_.PackageName -like ($name+'_*_2p2nqsd0c76g0') -and
                [version]$_.Version -ge [version]$targetVersion
            })} catch {if ($mode -ne 'probe') {throw}; $records=@()}
            if ($mode -eq 'probe') {
                # 只读比较全机记录和暂存文件。较低版本交给 Windows 正常升级。
                $available=@()
                try {
                    $available=@(Get-AppxPackage -AllUsers -Name $name -ErrorAction Stop |
                        Where-Object {$_.PackageFamilyName -eq $repairFamily -and [version]$_.Version -ge [version]$targetVersion} |
                        Sort-Object {[version]$_.Version} -Descending)
                } catch { $available=@() }
                if ($records.Count -gt 1) {exit 1207}
                if ($records.Count -eq 1 -and [version]$records[0].Version -gt [version]$targetVersion) {exit 1205}
                if ($available.Count -and [version]$available[0].Version -gt [version]$targetVersion) {exit 1207}
                if ($available.Count -or $records.Count -eq 1) {exit 1206}
            }
            if ($mode -ne 'probe') {
                if ($records.Count -ne 1 -or [version]$records[0].Version -le [version]$targetVersion) {exit 1202}
                $oldName=$records[0].PackageName
                function Test-InUse {
                    $packages=@(Get-AppxPackage -AllUsers -Name $name -ErrorAction Stop | Where-Object PackageFamilyName -eq $repairFamily)
                    foreach ($p in $packages) {
                        if (!$p.PackageUserInformation) {return $true}
                        foreach ($u in $p.PackageUserInformation) {
                            if ([string]$u.InstallState -notin 'Staged','NotInstalled') {return $true}
                        }
                    }
                    return $false
                }
                if (Test-InUse) {exit 1202}
                $prompt="要清理电脑保留的 $($records[0].Version) 版并安装 $targetVersion 版吗？重装失败时，旧记录可能无法恢复。选择「否」将保留原文件。"
                $shell=New-Object -ComObject WScript.Shell
                if ($shell.Popup($prompt,0,'确认重装 ChatGPT / Codex',292) -ne 6) {exit 1208}
                if (Test-InUse) {exit 1202}
                $confirmed=@(Get-AppxProvisionedPackage -Online -ErrorAction Stop | Where-Object PackageName -eq $oldName)
                if ($confirmed.Count -ne 1) {exit 1202}
                Remove-AppxProvisionedPackage -Online -PackageName $oldName -ErrorAction Stop | Out-Null
                # 与原版相同，清除仍被 Windows 暂存的同一包。删除前重新读取账户状态。
                $remaining=@(Get-AppxPackage -AllUsers -Name $name -ErrorAction Stop | Where-Object {
                    $_.PackageFamilyName -eq $repairFamily -and $_.PackageFullName -eq $oldName
                })
                foreach ($p in $remaining) {
                    if (!$p.PackageUserInformation) {exit 1202}
                    foreach ($u in $p.PackageUserInformation) {
                        if ([string]$u.InstallState -notin 'Staged','NotInstalled') {exit 1202}
                    }
                    Remove-AppxPackage -Package $p.PackageFullName -AllUsers -ErrorAction Stop
                }
                # Windows 会异步更新预配记录，等待记录消失后再安装。
                for ($n=0;$n -lt 8;$n++) {
                    Start-Sleep -Milliseconds 500
                    $left=Get-AppxProvisionedPackage -Online -ErrorAction Stop | Where-Object PackageName -eq $oldName
                    $staged=Get-AppxPackage -AllUsers -Name $name -ErrorAction Stop | Where-Object PackageFullName -eq $oldName
                    if (!$left -and !$staged) {break}
                }
                if ($left -or $staged) {exit 1203}
                Start-Sleep -Seconds 1
            }
        }
        if ($license) {
            Add-AppxProvisionedPackage -Online -PackagePath $path -LicensePath $license -Regions all -ErrorAction Stop | Out-Null
        } else {
            if ([Security.Principal.WindowsIdentity]::GetCurrent().User.Value -ne $sid) {exit 1201}
            Add-AppxPackage -Path $path -ErrorAction Stop
        }
        exit 0
    } catch {
        if ($_.Exception.Message -match '(?i)0x([89a-f][0-9a-f]{7})') {exit ([Convert]::ToInt32($Matches[1],16))}
        exit $_.Exception.HResult
    }
}
function Invoke-Elevated($path,$license,$repair,$mode,$services) {
    $identity=[Security.Principal.WindowsIdentity]::GetCurrent()
    $args64=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes((ConvertTo-Json -Compress -InputObject @($path,$license,$identity.User.Value,$repair.Family,[string]$repair.Version,$mode,$services))))
    $command='$ErrorActionPreference="Stop";$env:PSModulePath="$PSHOME\Modules";$a=ConvertFrom-Json ([Text.Encoding]::Unicode.GetString([Convert]::FromBase64String("'+$args64+'"))); & {' + (Get-Item Function:Invoke-AdminStep).Definition + '} $a[0] $a[1] $a[2] $a[3] $a[4] $a[5] $a[6]'
    $encoded=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
    Write-Host '  如果弹出“是否允许此应用对你的设备进行更改”，请核对后点【是】。'
    try {
        $p=Start-Process -FilePath "$PSHOME\powershell.exe" -ArgumentList "-NoProfile -NonInteractive -EncodedCommand $encoded" -WorkingDirectory "$env:SystemRoot\System32" -Verb RunAs -WindowStyle Hidden -PassThru
        $null=$p.Handle
        $label=if ($services) {'正在开启安装组件'} elseif ($mode -eq 'probe') {'正在检查旧版本并安装'} elseif ($repair) {'请确认重装版本并等待安装'} else {'正在安装，请不要关闭窗口'}
        Wait-InstallStep $label $p $null
        $exitCode=$p.ExitCode
        if ($null -eq $exitCode) {Stop-Install '没有收到 Windows 的安装结果。请先到开始菜单检查软件是否已装好。'}
    } catch {
        if ($_.Exception.NativeErrorCode -eq 1223 -or $_.Exception.InnerException.NativeErrorCode -eq 1223) {Stop-Install '刚才没有获得允许。请重新双击安装工具，弹出提示时点【是】。'}
        throw
    }
    if ($exitCode -eq 1208) {Stop-Install '已取消重装，旧安装记录没有改动。'}
    if ($exitCode -eq 1207) {throw '0x80073D06'}
    if ($exitCode -eq 1206) {
        Write-Host '  [发现同一版本] 电脑里还有安装文件，先帮你恢复开始菜单里的应用。' -ForegroundColor Cyan
        $report.Add('系统保留同一版本，优先恢复')
        return 'reuse'
    }
    if ($exitCode -eq 1205) {throw '0xC1570118'}
    if ($exitCode -eq 1203) {Stop-Install 'Windows 还在处理上次卸载的文件。请重启电脑，再双击本工具。'}
    if ($exitCode -eq 1202) {Stop-Install '其他账户可能还在使用这个软件，工具已停止清理。请下载最新版再安装。'}
    if ($exitCode -eq 1201) {Stop-Install '提权账户与原账户不同，已停止直装。请补齐配套许可证后从原账户双击运行。'}
    if ($exitCode -ne 0) {throw ('Windows 部署返回 0x{0:X8}' -f $exitCode)}
}
function Start-Recovery($attempt,$failure) {
    if ($attempt.Used) {throw $failure}
    $attempt.Used=$true
}
function Install-Target($pkg,$license) {
    $attempt=@{Used=$false}
    try {
        . Invoke-Deployment $pkg $license $attempt
    } catch {
        $conflict=@(Get-Codes $_) -match '^0x(C1570118|80073D06)$'
        if (!$conflict) {throw}
        Start-Recovery $attempt $_
        $report.Add("$stage  "+($conflict -join ' '))
        $stage='恢复上次安装的软件'
        $now=Get-CurrentPackage $pkg
        if (Test-Ready $now $pkg) {return}
        $reinstall=$false
        if (!$current -and !$now -and $license -and ($conflict -contains '0xC1570118')) {
            Write-Host '  [发现旧记录] 这台电脑里还留着比安装包更新的版本。' -ForegroundColor Yellow
            Write-Host '  直接按回车  尝试恢复电脑里的新版，保留原来的安装文件。'
            Write-Host '  卸载后想重装？输入 1 再按回车，用这次下载的版本重新安装。'
            Write-Host '  选择 1 会清理上次安装留下的文件。以后新建的账户也会使用这次安装的版本。'
            Write-Host '  如果重装失败，旧记录可能无法恢复。其他账户在用时不会清理。'
            $reinstall=(Read-Host '  请选择，输入 0 退出') 
            if ($reinstall -eq '0') {Stop-Install '已取消操作，没有清理旧记录。'}
            $reinstall=$reinstall -eq '1'
        }
        if (!$reinstall) {
            Write-Host '  正在尝试恢复电脑里的新版，请稍等。' -ForegroundColor Cyan
            try {
                Register-ForUser $pkg.Family
                return
            } catch {
                $regCodes=@(Get-Codes $_)
                $report.Add("恢复注册  "+($regCodes -join ' '))
                if ($current -or $now -or !$license -or !($conflict -contains '0xC1570118') -or
                    !($regCodes -match '^0x(80073CF1|80070490|80070002|80070003|80073D06)\z')) {throw}
            }
            if ((Read-Host '  没找到可恢复的新版。输入 1 按上面的说明清理并重装，直接回车退出') -ne '1') {
                Stop-Install '没有清理旧记录。你也可以下载最新版后再安装。'
            }
        }
        $stage='清理旧记录并重装'
        Invoke-Elevated $pkg.File.FullName $license $pkg
        if (!(Test-Ready (Get-CurrentPackage $pkg) $pkg)) {
            Register-ForUser $pkg.Family
        }
    }
}
function Invoke-Deployment($pkg,$license,$attempt) {
    $result=$null
    $path=$pkg.File.FullName
    if ($license) {
        $stage='安装软件'
        try {
            if (!$current) {
                $result=Invoke-Elevated $path $license $pkg 'probe'
                if ($result -eq 'reuse') {
                    Start-Recovery $attempt '同版本恢复已经尝试过。'
                    if (Test-Ready (Get-CurrentPackage $pkg) $pkg) {return}
                    try {
                        Register-ForUser $pkg.Family
                        if (Test-Ready (Get-CurrentPackage $pkg) $pkg) {return}
                    } catch {
                        $restoreCodes=@(Get-Codes $_)
                        if (!($restoreCodes -match '^0x(80073CF1|80070490|80070002|80070003|80073CFB)\z')) {throw}
                        $report.Add('同版本恢复失败  '+($restoreCodes -join ' '))
                    }
                    Write-Host '  上次安装的文件没有恢复成功，改用下载的安装包重装一次。' -ForegroundColor Yellow
                    Invoke-Elevated $path $license
                }
            } else {Invoke-Elevated $path $license}
            $stage='添加到开始菜单'
            if (!(Test-Ready (Get-CurrentPackage $pkg) $pkg)) {
                Register-ForUser $pkg.Family
            }
            return
        } catch {
            $codes=@(Get-Codes $_)
            if (!($codes -match '^0x(80070490|80073CFB)$')) {throw}
            $report.Add("$stage  "+($codes -join ' '))
            if (Test-Ready (Get-CurrentPackage $pkg) $pkg) {return}
            Start-Recovery $attempt $_
            Write-Host '  [再试一次] 刚才没有装好，工具会换一种方法继续安装。' -ForegroundColor Yellow
        }
    }
    $stage='当前用户安装'
    try {Invoke-UserStep '正在为你安装' {param($file) Add-AppxPackage -Path $file -ErrorAction Stop} $path}
    catch {
        $directCodes=@(Get-Codes $_)
        if (!$license -and ($directCodes -match '^0x(80073CFF|80070490|80073CFB)\z')) {
            $report.Add("直接安装  "+($directCodes -join ' '))
            Write-Host '  [再试一次] 直接安装没有完成，正在尝试原版的离线安装方式。' -ForegroundColor Yellow
            Start-Recovery $attempt $_
            $stage='离线安装'
            Invoke-Elevated $path $null $null 'offline'
            if (!(Test-Ready (Get-CurrentPackage $pkg) $pkg)) {Register-ForUser $pkg.Family}
            return
        }
        if (!($directCodes -contains '0x80073D28')) {throw}
        Start-Recovery $attempt $_
        $stage='同账户管理员安装'
        Invoke-Elevated $path $null
    }
}
function New-AppLink($pkg,$current,$desktop=[Environment]::GetFolderPath('DesktopDirectory'),$icons=(Join-Path $env:LOCALAPPDATA 'OpenAI-AppShortcuts')) {
    try {
        $target=Join-Path $desktop ($pkg.Label+'.lnk')
        if (Test-Path -LiteralPath $target) {Write-Host '已保留桌面现有同名快捷方式。';return}
        $id=$pkg.Family+'!'+$pkg.AppId
        $wsh=New-Object -ComObject WScript.Shell
        $link=$wsh.CreateShortcut($target)
        $link.TargetPath=Join-Path $env:SystemRoot 'explorer.exe'
        $link.Arguments="shell:AppsFolder\$id"
        $link.Description=$pkg.Label
        try {
            $ico=Join-Path $icons ($pkg.Label+'.ico')
            if (!(Test-Path -LiteralPath $ico)) {
                $zip=[IO.Compression.ZipFile]::OpenRead($pkg.File.FullName)
                try {
                    $entry=$zip.Entries | Where-Object {$_.FullName -match '(^|/)(icon-chatgpt|icon-codex|chatgpt-app-dark)\.ico$' -and $_.Length -le 2MB} | Sort-Object Name -Descending | Select-Object -First 1
                    if ($entry) {
                        $null=[IO.Directory]::CreateDirectory($icons)
                        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$ico,$false)
                    }
                } finally {$zip.Dispose()}
            }
            if (Test-Path -LiteralPath $ico) {$link.IconLocation="$ico,0"}
            elseif ($current.InstallLocation) {
                $exe=Join-Path $current.InstallLocation ("app\"+$pkg.Label+'.exe')
                if (Test-Path -LiteralPath $exe) {$link.IconLocation="$exe,0"}
            }
        } catch {Write-Host '未能提取应用图标，将使用默认图标。'}
        $link.Save()
        if (!(Test-Path -LiteralPath $target)) {throw 'No shortcut'}
        Write-Host "已创建桌面快捷方式 $($pkg.Label)"
    } catch {Write-Host "未创建桌面快捷方式，可从开始菜单搜索 $($pkg.Label)。" -ForegroundColor Yellow}
}
# MAIN
$lock=$null
$licLock=$null
$since=$null
$pkg=$null
try {
    Write-Host '======================================================' -ForegroundColor Cyan
    Write-Host '  ChatGPT_一键安装工具' -ForegroundColor Cyan
    Write-Host '  作者  Blade-H1kar1      版本  2.3'
    Write-Host '  GitHub  https://github.com/Blade-H1kar1/Toolbox'
    Write-Host '======================================================' -ForegroundColor Cyan
    if ($check) {Write-Host '只读检查模式，不安装、不提权、不写入诊断文件。'}
    if ($dir.StartsWith('\\') -or $dir -match '\\Temp\\.*(Rar\$|7zO|Temp1_|BNZ\.|360zip|HaoZip|ZipTemp)') {
        Stop-Install '请先把全部文件解压到本机的同一个文件夹。'
    }
    $win=Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $os=[version]("10.0.{0}.{1}" -f $win.CurrentBuildNumber,[int]$win.UBR)
    $arch=($env:PROCESSOR_ARCHITECTURE -replace 'AMD64','x64').ToLowerInvariant()
    $report.Add("Windows $os  $arch")
    if ($win.InstallationType -match 'Server' -or $os.Build -lt 19041 -or $arch -notin 'x64','arm64') {
        Stop-Install '本工具支持 Windows 10 19041 及以上或 Windows 11 的 x64、ARM64 桌面系统。'
    }
    Write-Host '【第 1 步，共 4 步】看看安装包有没有下错' -ForegroundColor Cyan
    Write-Host "  [通过] 你的电脑是 Windows $(if ($os.Build -ge 22000) {'11'} else {'10'})，$arch 版。"
    $stage='安装包校验'
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $files=@(Get-ChildItem -LiteralPath $dir -File -Filter '*.msix')
    $pkg=Select-MainPackage $files $arch $os
    $lock=$pkg.File.OpenRead()
    $pkg=Read-MainPackage $pkg.File
    if (!$pkg -or $pkg.Arch -notin $arch,'neutral' -or $pkg.Min -gt $os) {Stop-Install '安装文件已变化，请重新检查。'}
    Write-Host "  [找到安装包] $($pkg.File.Name)    版本 $($pkg.Version)"
    $report.Add("目标 $($pkg.Name) $($pkg.Version) $($pkg.Arch)")
    $signature=Invoke-UserStep '正在检查安装包签名' {param($file) Get-AuthenticodeSignature -LiteralPath $file} $pkg.File.FullName
    $report.Add("签名 $($signature.Status)")
    if ($signature.Status -ne 'Valid') {Stop-Install "无法验证安装包签名（$($signature.Status)）。请检查系统时间、证书和官方安装包。"}
    $xmlFiles=@(Get-ChildItem -LiteralPath $dir -File -Filter '*.xml' | Sort-Object LastWriteTime -Descending)
    $license=Find-License $xmlFiles $pkg.Family
    if ($license) {
        $licLock=[IO.File]::OpenRead($license)
        if (!(Find-License @(Get-Item -LiteralPath $license) $pkg.Family)) {Stop-Install '授权文件已变化，请重新运行。'}
        Write-Host "  [通过] 安装包签名有效，已找到配套的授权文件 $([IO.Path]::GetFileName($license))。"
        $report.Add('授权文件已匹配')
    } else {
        Write-Host '  [提醒] 没找到配套的 .xml 授权文件。工具会先试着安装。如果装不上，请把下载的 .xml 和 .msix 放在一起再试。' -ForegroundColor Yellow
        $report.Add('未匹配授权文件')
    }
    $stage='当前账户检查'
    if (!(Get-Command Get-AppxPackage -ErrorAction SilentlyContinue)) {Stop-Install '这台电脑缺少 Windows 自带的应用安装功能，请先通过 Windows 更新修复系统。'}
    Write-Host '【第 2 步，共 4 步】检查电脑能不能安装' -ForegroundColor Cyan
    if ($pkg.Name -eq 'OpenAI.Codex') {
        $serviceName='CodexSandboxService.OpenAI.Codex'
        $sandbox=Get-Service -Name $serviceName -ErrorAction SilentlyContinue
        $pathInfo=Get-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Services\$serviceName" -Name ImagePath -ErrorAction SilentlyContinue
        if ($sandbox) {$report.Add("沙盒服务状态 $($sandbox.Status) $($sandbox.StartType)")}
        if ($pathInfo.ImagePath -match '\\OpenAI\.Codex_(\d+\.\d+\.\d+\.\d+)_(?:x64|arm64|neutral)__2p2nqsd0c76g0\\') {
            $serviceVersion=[version]$Matches[1]
            $report.Add("沙盒服务版本 $serviceVersion")
            if ($check) {Write-Host "  [后台组件] 版本 $serviceVersion。版本不同不一定影响安装。"}
        }
    }
    $current=Get-CurrentPackage $pkg
    if ($current) {
        Write-Host "  [已安装] 电脑上的版本是 $($current.Version)。"
        $report.Add("原版本 $($current.Version) $($current.Status)")
    } else {Write-Host '  [检查结果] 你现在使用的账户还没有安装这个软件。'; $report.Add('当前账户未安装')}
    $free=[math]::Round([IO.DriveInfo]::new($env:SystemDrive).AvailableFreeSpace/1GB,2)
    $report.Add("系统盘剩余 $free GB")
    Write-Host "  [可用空间] 系统盘还剩 $free GB。"
    $disabled=@(foreach ($service in 'AppXSvc','ClipSVC','StateRepository') {
        $svc=Get-Service -Name $service -ErrorAction SilentlyContinue
        $report.Add("$service $($svc.Status) $($svc.StartType)")
        if ($svc.StartType -eq 'Disabled') {$service}
    })
    $policy=Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Appx' -ErrorAction SilentlyContinue
    if ($null -ne $policy.AllowAllTrustedApps -and $policy.AllowAllTrustedApps -eq 0) {
        Write-Host '  [提醒] 公司或学校的电脑可能不允许安装。若安装被拦截，请联系管理员。' -ForegroundColor Yellow
    }
    $edgeKey='SOFTWARE\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}'
    $webview=Get-ItemProperty -LiteralPath @("HKLM:\$edgeKey","HKCU:\$edgeKey","HKLM:\SOFTWARE\WOW6432Node\$($edgeKey.Substring(9))") -Name pv -ErrorAction SilentlyContinue |
        Where-Object {$_.pv -and $_.pv -ne '0.0.0.0'} | Select-Object -First 1
    if (!$webview) {Write-Host '  [提醒] 没检测到网页显示组件。如果装好后打开是白屏，请到微软官网下载 WebView2 运行时。' -ForegroundColor Yellow}
    if ($disabled.Count) {Write-Host "  [提醒] Windows 的安装组件被关闭了（$($disabled -join ', ')）。" -ForegroundColor Yellow}
    if ($check -and $free -lt 0.5) {Stop-Install '系统盘快满了，请腾出至少 3 GB 再试。'}
    if ($check) {Write-Host '检查结束。本次没有安装软件，也没有修改系统设置。';exit 0}
    if ($current -and [version]$current.Version -gt $pkg.Version) {
        if (!(Test-Ready $current $pkg)) {Stop-Install '已安装更高版本，但状态异常。请使用最新版安装包或在系统设置中修复。'}
        Write-Host "  [不用再装了] 你电脑上的版本更新。点开始菜单，搜索 $($pkg.Label) 就能打开。" -ForegroundColor Green
        exit 0
    }
    if (Test-Ready $current $pkg) {
        Write-Host "  [已经装好了] 点左下角的开始菜单，搜索 $($pkg.Label) 就能打开。" -ForegroundColor Green
        Write-Host '  找不到桌面图标？输入 1，帮你创建桌面快捷方式。'
        Write-Host '  想再安装一次？输入 2。打不开软件时，也可以到「设置 → 应用 → 高级选项」点「修复」。'
        $choice=Read-Host '  输入数字后按回车，直接回车退出'
        if ($choice -eq '1') {
            New-AppLink $pkg $current
            exit 0
        } elseif ($choice -ne '2') {exit 0}
    }
    if ($free -lt 0.5) {Stop-Install '系统盘快满了，请腾出至少 3 GB 再试。'}
    if ($disabled.Count) {
        Write-Host '  工具可以把上面被禁用的组件改为按需启动。公司或学校的电脑请先联系管理员。'
        if ((Read-Host '  输入 1 并按回车，允许开启这些组件。直接回车跳过') -eq '1') {
            $stage='开启 Windows 安装组件'
            Invoke-Elevated $null $null $null 'services' ($disabled -join ',')
            Write-Host '  [已开启] 现在可以继续安装了。' -ForegroundColor Green
        }
    }
    if ($free -lt 3) {Write-Host '系统盘空间较少，建议预留至少 3 GB。' -ForegroundColor Yellow}
    if ($current.InstallLocation) {
        $prefix=$current.InstallLocation.TrimEnd('\')+'\'
        $busy=@(Get-Process -Name ChatGPT,Codex -ErrorAction SilentlyContinue | Where-Object {$_.Path -and $_.Path.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)})
        if ($busy.Count) {Stop-Install '应用正在运行，请先保存工作并完全退出应用，再重新双击本工具。'}
    }
    Write-Host '【第 3 步，共 4 步】正在安装，请耐心等待，不要关闭窗口。' -ForegroundColor Cyan
    $since=Get-Date
    . Install-Target $pkg $license
    $stage='检查安装结果'
    Write-Host '【第 4 步，共 4 步】最后检查一下，看看软件有没有装好。' -ForegroundColor Cyan
    for ($i=0;$i -lt 6;$i++) {
        $final=Get-CurrentPackage $pkg
        if (Test-Ready $final $pkg) {break}
        if ($i -lt 5) {Start-Sleep -Seconds 1}
    }
    $report.Add("结果 $($final.Version) $($final.Status)")
    if (!$final) {Stop-Install 'Windows 还没有把软件添加到你的账户。请保存工作，注销并重新登录，再到开始菜单里搜索。'}
    if ([version]$final.Version -lt $pkg.Version) {Stop-Install '当前账户仍为旧版本，更新尚未生效。请退出应用并重启后检查。'}
    if (!(Test-Ready $final $pkg)) {Stop-Install '应用已注册，但状态异常。请在 Windows 设置中检查应用。'}
    if (Test-Ready $current $pkg) {
        Write-Host "  [检查完成] 电脑上已装好 $($pkg.Label) $($final.Version)。请打开软件看看问题是否解决。" -ForegroundColor Green
    } else {
        Write-Host "  [安装成功] $($pkg.Label) $($final.Version) 已经装好了！" -ForegroundColor Green
    }
    New-AppLink $pkg $final
    Write-Host "  接下来，点开始菜单搜索 $($pkg.Label)，打开后联网登录就能使用。"
    Write-Host '  现在可以关掉这个窗口了。' -ForegroundColor Green
    exit 0
} catch {
    Write-FailureInfo $_ $since $pkg.Name
    exit 1
} finally {
    if ($licLock) {$licLock.Dispose()}
    if ($lock) {$lock.Dispose()}
}
