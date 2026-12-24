$ErrorActionPreference='Stop'
$env:OAI_SELF=(Get-Item -LiteralPath (Join-Path $PSScriptRoot '..\ChatGPT_一键安装工具.bat')).FullName
$env:OAI_CHECK=''
$raw=[IO.File]::ReadAllText($env:OAI_SELF)
$body=($raw -split '#PS_BODY')[1]
$parts=$body -split '# MAIN'
$null=[scriptblock]::Create($body)
. ([scriptblock]::Create($parts[0]))
$main=[scriptblock]::Create(($parts[1] -replace 'exit ([01])','return $1'))
$script:count=0
function Assert-Case($test,$title) {
 if (!$test) {throw "FAIL $title"}
 $script:count++
 Write-Host "PASS $title"
}
Add-Type -AssemblyName System.IO.Compression.FileSystem
$work=Join-Path ([IO.Path]::GetTempPath()) ('ChatGPT V2 中文 & (50%) ['+[guid]::NewGuid()+']')
$null=[IO.Directory]::CreateDirectory($work)
$dir=$work
function Make-Package($name,$version,$arch,$filename,$pub=$publisher) {
 $path=Join-Path $work $filename
 $zip=[IO.Compression.ZipFile]::Open($path,'Create')
 $w=[IO.StreamWriter]::new($zip.CreateEntry('AppxManifest.xml').Open())
 $w.Write("<Package><Identity Name='$name' Publisher='$pub' Version='$version' ProcessorArchitecture='$arch'/><Properties><DisplayName>ChatGPT</DisplayName></Properties><Dependencies><TargetDeviceFamily Name='Windows.Desktop' MinVersion='10.0.19041.0'/></Dependencies><Applications><Application Id='App' Executable='app/ChatGPT.exe'/></Applications></Package>")
 $w.Dispose(); $zip.Dispose()
}
Make-Package OpenAI.Codex 1.9.0.0 x64 old.msix
Make-Package OpenAI.Codex 1.10.0.0 x64 new.msix
Make-Package OpenAI.Codex 3.0.0.0 arm64 arm.msix
Make-Package OpenAI.CodexPrimaryRuntime 5.0.0.0 x64 runtime.msix
Make-Package OpenAI.Codex 7.0.0.0 x64 spoof.msix 'CN=Other'
[IO.File]::WriteAllText((Join-Path $work 'bad.msix'),'invalid')
$files=@(Get-ChildItem -LiteralPath $work -Filter *.msix)
$pkg=Select-MainPackage $files x64 ([version]'10.0.20000.0')
Assert-Case ($pkg.File.Name -eq 'new.msix') 'highest compatible version, ignore wrong publisher, unrelated and corrupt packages'
Assert-Case ((Select-MainPackage $files arm64 ([version]'10.0.20000.0')).File.Name -eq 'arm.msix') 'ARM64 selection'
$reason=''
try {Select-MainPackage $files x64 ([version]'10.0.18000.0')} catch {$reason=$_.Exception.Data['public']}
Assert-Case ($reason -like '*19041*') 'minimum Windows version'
$xml=Join-Path $work 'license.xml'
[IO.File]::WriteAllText($xml,"<License><Binding><PFM>openai.codex_2p2nqsd0c76g0</PFM></Binding><Signature>test</Signature></License>")
$lic=Get-Item -LiteralPath $xml
Assert-Case ((Find-License @($lic) $pkg.Family) -eq $xml) 'license family match'
Assert-Case (!(Find-License @($lic) 'wrong')) 'license mismatch'
$good=[pscustomobject]@{PackageFamilyName=$pkg.Family;Version='1.10.0.0';Status='Ok'}
$old=[pscustomobject]@{PackageFamilyName=$pkg.Family;Version='1.9.0.0';Status='Ok'}
$new=[pscustomobject]@{PackageFamilyName=$pkg.Family;Version='1.11.0.0';Status='Ok'}
$bad=[pscustomobject]@{PackageFamilyName=$pkg.Family;Version='1.10.0.0';Status='Modified'}
Assert-Case (!(Test-Ready $bad $pkg)) 'abnormal state'
function Start-Process($FilePath,$ArgumentList,$WorkingDirectory,$Verb,$WindowStyle,[switch]$Wait,[switch]$PassThru) {
 $command=[Text.Encoding]::Unicode.GetString([Convert]::FromBase64String(($ArgumentList -split ' ')[-1]))
 $null=[scriptblock]::Create($command)
 $script:decoded=$command
 $process=[pscustomobject]@{ExitCode=$script:mockExit;Handle=1}
 $process | Add-Member ScriptMethod WaitForExit {return $true}
 return $process
}
$script:mockExit=0
Invoke-Elevated $pkg.File.FullName $xml
function Add-AppxProvisionedPackage($PackagePath,$LicensePath,[switch]$Online,$Regions,$ErrorAction) {
 if ($PackagePath -ne $pkg.File.FullName -or $LicensePath -ne $xml) {throw 'path corrupted'}
 $script:validated=$true
}
function Add-AppxPackage {throw 'unexpected direct call'}
& ([scriptblock]::Create(($script:decoded -replace 'exit ','return ')))
Assert-Case ($script:validated) 'UAC argument roundtrip with special path'
Invoke-Elevated $pkg.File.FullName $xml $pkg
function Get-AppxProvisionedPackage([switch]$Online,$ErrorAction) {
 if ($script:noRecords -or $script:removed -or $script:onlyStage) {return}
 if ($script:versionCase) {
  return [pscustomobject]@{DisplayName=$pkg.Name;PackageName="OpenAI.Codex_${script:versionCase}_x64__2p2nqsd0c76g0";Version=$script:versionCase}
 }
 [pscustomobject]@{DisplayName=$pkg.Name;PackageName='OpenAI.Codex_2.0.0.0_x64__2p2nqsd0c76g0';Version='2.0.0.0'}
}
function Get-AppxPackage([switch]$AllUsers,$Name,$ErrorAction) {
 if ($script:noRecords -or $script:packageRemoved) {return}
 $v=if ($script:versionCase) {$script:versionCase} else {'2.0.0.0'}
 [pscustomobject]@{Version=$v;PackageFullName="OpenAI.Codex_${v}_x64__2p2nqsd0c76g0";PackageFamilyName=$pkg.Family;PackageUserInformation=@([pscustomobject]@{InstallState=$state})}
}
function Remove-AppxPackage($Package,[switch]$AllUsers,$ErrorAction) {$script:packageRemoved=$Package}
function Remove-AppxProvisionedPackage([switch]$Online,$PackageName,$ErrorAction) {$script:removed=$PackageName}
function New-Object($ComObject) {
 if ($ComObject -ne 'WScript.Shell') {throw 'unexpected COM object'}
 $shell=[pscustomobject]@{}
 $shell | Add-Member ScriptMethod Popup {param($message) $script:confirmText=$message;return $script:response}
 return $shell
}
$script:response=6
$guard=[scriptblock]::Create(($script:decoded -replace 'exit ','return '))
Invoke-Elevated $pkg.File.FullName $xml $pkg 'probe'
$probe=[scriptblock]::Create(($script:decoded -replace 'exit ','return '))
$script:validated=$false
$result=& $probe
Assert-Case ($result -eq 1205 -and !$script:validated -and !$script:removed) 'detect higher record before install, no deletion'
$script:versionCase='1.10.0.0'
$state='Staged'
$result=& $probe
Assert-Case ($result -eq 1206 -and !$script:removed) 'same version reinstall first offers registration'
$result=& $guard
Assert-Case ($result -eq 1202 -and !$script:removed) 'same version must never enter destructive cleanup'
$script:versionCase=$null
$script:onlyStage=$true
$result=& $probe
Assert-Case ($result -eq 1207 -and !$script:removed) 'staged-only higher version uses registration without deleting it'
$script:onlyStage=$false
$script:versionCase='1.9.0.0'
$script:packageRemoved='no staged files'
$script:validated=$false
$result=& $probe
Assert-Case ($result -eq 0 -and $script:validated -and !$script:removed) 'older record upgrades normally'
$script:versionCase=$null
$script:packageRemoved=''
$script:noRecords=$true
$result=& $probe
Assert-Case ($result -eq 0 -and $script:validated) 'fresh install when no record'
$script:noRecords=$false
$state='Installed'
$script:removed=''
$result=& $guard
Assert-Case ($result -eq 1202 -and !$script:removed) 'other account blocks deprovision'
$state='Unknown'
$result=& $guard
Assert-Case ($result -eq 1202 -and !$script:removed) 'unknown account status never removed'
$state='Staged'
$script:response=7
$result=& $guard
Assert-Case ($result -eq 1208 -and !$script:removed -and $script:confirmText.Contains('2.0.0.0')) 'cancel exact version confirmation'
$script:response=6
$result=& $guard
Assert-Case ($result -eq 0 -and $script:removed -eq 'OpenAI.Codex_2.0.0.0_x64__2p2nqsd0c76g0') 'only exact unused record removed'
Assert-Case ($script:packageRemoved -eq $script:removed) 'V1 staged cleanup exact name'
$script:mockExit=1201
$reason=''
try {Invoke-Elevated $pkg.File.FullName $null} catch {$reason=$_.Exception.Data['public']}
Assert-Case ($reason -like '*账户不同*') 'different user blocked'
$script:mockExit=[Convert]::ToInt32('80073D26',16)
try {Invoke-Elevated $pkg.File.FullName $xml} catch {$codes=@(Get-Codes $_)}
Assert-Case ($codes -contains '0x80073D26') 'child HRESULT preserved'
$sample=Invoke-UserStep '进度测试' {param($s) Start-Sleep -Milliseconds 510; $s} 'done'
Assert-Case ($sample -eq 'done') 'progress worker success'
try {Invoke-UserStep '进度错误测试' {throw '0x80073D28'} $null} catch {$realCodes=@(Get-Codes $_)}
Assert-Case ($realCodes -contains '0x80073D28') 'progress worker failure preserves original error'
function Invoke-UserStep($label,$action,$value) {& $action $value}
function Get-AuthenticodeSignature { [pscustomobject]@{Status=$sig} }
function Get-CurrentPackage { $script:queries++; if ($script:queries -eq 1) {$initial} elseif ($script:queries -eq 2 -and ($adminError -or $directError -or $reuseCase)) {$null} else {$after} }
function Read-Host {return $answer}
function Start-Sleep {}
function New-AppLink { $script:steps+='L' }
function Invoke-Elevated($path,$license,$repair,$mode) {if ($mode -eq 'offline') {$script:steps+='O';return};if ($repair -and $mode -ne 'probe') {$script:steps+='P';return};$script:steps+='E'; if ($mode -eq 'probe' -and $reuseCase) {return 'reuse'}; if ($adminError) {throw $adminError}}
function Add-AppxPackage($Path,$MainPackage,[switch]$RegisterByFamilyName,$ErrorAction) {
 if ($RegisterByFamilyName) {$script:steps+='R';if ($regError) {throw $regError}} else {$script:steps+='D';if ($directError) {throw $directError}}
}
function Get-WinEvent { $eventSamples }
function Get-ItemProperty($LiteralPath,$Name,$ErrorAction) {
 if ($LiteralPath -like '*CodexSandboxService.OpenAI.Codex') {
   return [pscustomobject]@{ImagePath='"C:\private\OpenAI.Codex_2.0.0.0_x64__2p2nqsd0c76g0\app\resources\codex-windows-sandbox-service.exe"'}
 }
 Microsoft.PowerShell.Management\Get-ItemProperty -LiteralPath $LiteralPath -ErrorAction SilentlyContinue
}
function Test-Flow($title,$initial,$after,$expected,$result,$adminError='',$directError='',$answer='',$sig='Valid') {
 $script:steps='';$script:queries=0
 $report=[Collections.Generic.List[string]]::new()
 $rc=& $main 6>$null
 Assert-Case ($script:steps -ceq $expected -and $rc -eq $result) "$title ($script:steps, $rc)"
}
$reuseCase=$true
$regError='0x80073CF1'
Test-Flow 'same version missing files retries licensed install once' $null $good EREL 0
$regError=''
$reuseCase=$false
$eventSamples=@(
 [pscustomobject]@{Message='OpenAI.CodexPrimaryRuntime_9 error 0x80070005'}
 [pscustomobject]@{Message='OpenAI.Codex_1.10.0.0_x64__2p2nqsd0c76g0 error 0x80073D26 C:\\private\\secret'}
)
Test-Flow 'registration failure' $null $null E 1 '0x80073CF6'
$diagnosis=Get-ChildItem -LiteralPath $dir -Filter '*.txt' | Sort-Object LastWriteTime -Descending | Select-Object -First 1
$bodyText=[IO.File]::ReadAllText($diagnosis.FullName)
Assert-Case ($bodyText.Contains('优先处理 0x80073D26') -and !$bodyText.Contains('secret') -and !$bodyText.Contains('0x80070005')) 'inner service error wins without unrelated events or paths'
Assert-Case ($bodyText.Contains('沙盒服务版本 2.0.0.0') -and !$bodyText.Contains('private')) 'service version included without service path'
Assert-Case ($bodyText.Contains('后台组件版本冲突') -and $bodyText.Contains('2.0.0.0') -and $bodyText.Contains('1.10.0.0')) 'confirmed service conflict gives version-specific advice'
$eventSamples=@()
Test-Flow 'first install' $null $good EL 0
Test-Flow 'same version default exit' $good $good '' 0
Test-Flow 'same version link' $good $good L 0 '' '' '1'
Test-Flow 'no downgrade' $new $new '' 0
Test-Flow 'upgrade' $old $good EL 0
Test-Flow 'old still registered' $old $old ER 1
Test-Flow 'no registration' $null $null ER 1
Test-Flow 'fallback once' $null $good EDL 0 '0x80070490'
Test-Flow 'fallback cannot start a third install' $null $null ED 1 '0x80070490' '0x80073D28'
Test-Flow 'fallback also fails' $null $null ED 1 '0x80073CFB' '0x80073D02'
Test-Flow 'same version reinstall' $good $good EL 0 '' '' '2'
Test-Flow 'uninstalled, newer staged package' $null $new ERL 0 '0xC1570118'
Test-Flow 'stale registration not counted as success' $null $null ER 1 '0xC1570118'
$regError='0x80073CF1'
Test-Flow 'cancel before cleanup' $null $null E 1 '0xC1570118' '' '0'
Test-Flow 'stale provisioning cancelled' $null $null ER 1 '0xC1570118'
Test-Flow 'stale provisioning confirmed' $null $good EPL 0 '0xC1570118' '' '1'
$regError='0x80070005'
Test-Flow 'access denied never cleans up' $null $null ER 1 '0xC1570118'
$regError=''
Test-Flow 'blocked policy' $null $null E 1 '0x80073D01'
Test-Flow 'invalid signature' $null $null '' 1 '' '' '' 'HashMismatch'
[IO.File]::WriteAllText($xml,'<License/>')
Test-Flow 'newer staged, no XML' $null $new DRL 0 '' '0x80073D06'
Test-Flow 'V1 offline fallback' $null $good DORL 0 '' '0x80073CFF'
Test-Flow 'missing license' $null $good DL 0
Test-Flow 'requires elevation' $null $good DEL 0 '' '0x80073D28'
Test-Flow 'occupied' $null $null D 1 '' '0x80073D02'
$reports=@(Get-ChildItem -LiteralPath $work -Filter '*.txt')
Assert-Case ($reports.Count -ge 5) 'diagnostics generated'
foreach ($f in $reports) {if ([IO.File]::ReadAllText($f.FullName).Contains($work)) {throw 'path disclosure'}}
$allReports=($reports | ForEach-Object {[IO.File]::ReadAllText($_.FullName)}) -join ' '
Assert-Case ($allReports.Contains('0x80073D02') -and $allReports.Contains('0x80073CFB') -and !$allReports.Contains($work)) 'both failure codes, no local path'
$check=$true
$script:queries=0
$script:steps=''
$sig='Valid'
$initial=$null
$rc=& $main 6>$null
Assert-Case ($rc -eq 0 -and !$script:steps) 'check-only never deploys'
$check=$false
Make-Package OpenAI.ChatGPT-Desktop 2.0.0.0 x64 other.msix
$reason=''
try {Select-MainPackage @(Get-ChildItem -LiteralPath $work -Filter *.msix) x64 ([version]'10.0.20000.0')} catch {$reason=$_.Exception.Data['public']}
Assert-Case ($reason -like '*不同产品*') 'ambiguous product stopped'
Write-Host "$script:count checks passed"

