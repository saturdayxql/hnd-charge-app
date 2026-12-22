#requires -Version 7.0
param(
    [Parameter(Mandatory)][string]$ApkPath,
    [Parameter(Mandatory)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$VersionName,
    [Parameter(Mandatory)][ValidateRange(1,2100000000)][int]$VersionCode,
    [Parameter(Mandatory)][ValidateRange(0,2100000000)][int]$PreviousVersionCode,
    [string]$AndroidSdk = $(if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { $env:ANDROID_SDK_ROOT }),
    [string]$OutputDirectory,
    [string]$NativeTempRoot = [System.IO.Path]::GetTempPath(),
    [switch]$ValidateOnly
)
$ErrorActionPreference = 'Stop'
if ($VersionCode -le $PreviousVersionCode) { throw '内部版本号必须高于上一正式版本。' }
$apk = Get-Item -LiteralPath $ApkPath
if ($apk.PSIsContainer -or $apk.Extension -ne '.apk') { throw '请选择APK文件。' }
$nativeDirectory = Join-Path -Path $NativeTempRoot -ChildPath ('henong-update-' + [guid]::NewGuid().ToString('N'))
if ($nativeDirectory -match '[^\x00-\x7F]') { throw '原生工具临时目录必须为ASCII路径，请使用-NativeTempRoot指定。' }
New-Item -ItemType Directory -Path $nativeDirectory -Force | Out-Null
$nativeApk = Join-Path -Path $nativeDirectory -ChildPath 'input.apk'
try {
Copy-Item -LiteralPath $apk.FullName -Destination $nativeApk
if ((Get-FileHash -LiteralPath $nativeApk).Hash -ne (Get-FileHash -LiteralPath $apk.FullName).Hash) { throw '原生工具临时APK复制校验失败。' }
if ([string]::IsNullOrWhiteSpace($AndroidSdk)) { throw '请设置ANDROID_HOME或使用-AndroidSdk提供Android SDK位置。' }
$toolsRoot = Join-Path -Path $AndroidSdk -ChildPath 'build-tools'
$tools = Get-ChildItem -LiteralPath $toolsRoot -Directory |
    Where-Object { $_.Name -match '^\d+\.\d+\.\d+$' } |
    Sort-Object { [version]$_.Name } -Descending |
    Where-Object {
        (Test-Path -LiteralPath (Join-Path -Path $_.FullName -ChildPath 'aapt.exe')) -and
        (Test-Path -LiteralPath (Join-Path -Path $_.FullName -ChildPath 'apksigner.bat'))
    } | Select-Object -First 1
if (-not $tools) { throw '未找到aapt与apksigner，请核对Android SDK构建工具。' }
$aapt = Join-Path -Path $tools.FullName -ChildPath 'aapt.exe'
$apksigner = Join-Path -Path $tools.FullName -ChildPath 'apksigner.bat'
$badging = (@(& $aapt dump badging $nativeApk 2>&1) | ForEach-Object { [string]$_ }) -join "`n"
if ($LASTEXITCODE -ne 0) { throw '读取APK信息失败。' }
$package = [regex]::Match($badging, "(?m)^package: name='([^']+)' versionCode='([^']+)' versionName='([^']+)'")
if (-not $package.Success -or $package.Groups[1].Value -ne 'io.github.saturdayxql.henongcharge' -or
    $package.Groups[2].Value -ne [string]$VersionCode -or $package.Groups[3].Value -ne $VersionName) {
    throw 'APK实际包名或版本与输入不一致。'
}
if ($badging -match '(?m)^application-debuggable') { throw '不能为可调试APK生成正式更新清单。' }
$abis = [regex]::Match($badging, "(?m)^native-code:\s*'([^']+)'\s*$")
if (-not $abis.Success -or $abis.Groups[1].Value -ne 'arm64-v8a') { throw '当前更新协议要求单arm64-v8a APK。' }
$sdk = [regex]::Match($badging, "(?m)^sdkVersion:'(\d+)'")
if (-not $sdk.Success -or [int]$sdk.Groups[1].Value -lt 24) { throw '无法识别有效的最低Android版本。' }
$signature = (@(& $apksigner verify --verbose --print-certs $nativeApk 2>&1) | ForEach-Object { [string]$_ }) -join "`n"
if ($LASTEXITCODE -ne 0) { throw 'APK签名验证失败。' }
$digests = [regex]::Matches($signature, '(?m)^(?:Signer #\d+|V[1-4](?:\.\d+)? Signer(?: #\d+)?:)\s+certificate SHA-256 digest:\s*([0-9a-fA-F:]+)\s*$')
$fingerprints = @($digests | ForEach-Object { ($_.Groups[1].Value -replace ':','').ToUpperInvariant() } | Sort-Object -Unique)
$expectedCertificate = 'C578B59276A6B61ADDD41783441EFA97EA5DA23E6670E545489AA9247C2801A7'
if ($fingerprints.Count -ne 1 -or $fingerprints[0] -ne $expectedCertificate) {
    throw '签名不属于已确认的长期密钥，停止生成。'
}
$sha256 = (Get-FileHash -LiteralPath $apk.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
if ((Get-FileHash -LiteralPath $nativeApk -Algorithm SHA256).Hash.ToLowerInvariant() -cne $sha256) { throw '核对过程中APK已发生变化。' }
$manifest = [ordered]@{
    schemaVersion = 1
    packageName = 'io.github.saturdayxql.henongcharge'
    versionName = $VersionName
    versionCode = $VersionCode
    releaseTag = 'v' + $VersionName
    abi = 'arm64-v8a'
    minSdk = [int]$sdk.Groups[1].Value
    apkName = $apk.Name
    sizeBytes = $apk.Length
    sha256 = $sha256
}
if ($ValidateOnly) {
    $manifest | ConvertTo-Json
    Write-Host 'VALIDATED: true; no files written'
    return
}
if ([string]::IsNullOrWhiteSpace($OutputDirectory)) { $OutputDirectory = $apk.DirectoryName }
New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
$manifestPath = Join-Path -Path $OutputDirectory -ChildPath 'update.json'
$hashPath = Join-Path -Path $OutputDirectory -ChildPath 'SHA256SUMS.txt'
$manifest | ConvertTo-Json | Set-Content -LiteralPath $manifestPath -Encoding utf8
$hashLine = "$sha256  $($apk.Name)"
Set-Content -LiteralPath $hashPath -Value $hashLine -Encoding utf8
$readBack = Get-Content -LiteralPath $manifestPath -Encoding utf8 -Raw | ConvertFrom-Json
if ($readBack.sha256 -cne $sha256 -or $readBack.sizeBytes -ne $apk.Length -or
    (Get-Content -LiteralPath $hashPath -Encoding utf8 -Raw).TrimEnd() -cne $hashLine) {
    throw '校验文件写入读回不一致。'
}
Write-Host "UPDATE_MANIFEST: $manifestPath"
Write-Host "SHA256SUMS: $hashPath"
Write-Host "RELEASE_TAG: v$VersionName"
Write-Host '请将最终命名的APK、update.json和SHA256SUMS.txt一起附加到同一正式Release。此脚本不上传或发布。'
} finally {
    # Only remove the exact file and empty directory created by this invocation.
    if (Test-Path -LiteralPath $nativeApk -PathType Leaf) { Remove-Item -LiteralPath $nativeApk -Force }
    if (Test-Path -LiteralPath $nativeDirectory -PathType Container) { Remove-Item -LiteralPath $nativeDirectory }
}
