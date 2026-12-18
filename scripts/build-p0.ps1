# P0: build the original managed app and produce a separately identified test MSIX.
param([string]$ArtifactDirectory = (Join-Path $PSScriptRoot '..\artifacts\p0'))
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Set-Location (Join-Path $PSScriptRoot '..')
$repo = (Get-Location).Path
$baseline = 'f2551ec480a7ef19ab2e519fa529ad5cd75c54b0'
$head = (git rev-parse HEAD).Trim()
if ($LASTEXITCODE -ne 0) { throw 'Could not resolve HEAD' }
git merge-base --is-ancestor $baseline $head
if ($LASTEXITCODE -ne 0) { throw 'Expected beta.5 baseline is not an ancestor' }

$art = (New-Item -ItemType Directory -Force -Path $ArtifactDirectory).FullName
$work = Join-Path $env:RUNNER_TEMP ('modernflyouts-p0-' + [guid]::NewGuid().ToString('N'))
$stage = Join-Path $work 'package'
New-Item -ItemType Directory -Force -Path $stage | Out-Null
$log = Join-Path $art 'build.log'

# Pin the installed .NET 9 SDK instead of picking the newest SDK on the runner.
$sdk = dotnet --list-sdks | ForEach-Object {
    if ($_ -match '^(9\.0\.\d+)\s') { [version]$Matches[1] }
} | Sort-Object -Descending | Select-Object -First 1
if (-not $sdk) { throw 'Install the .NET 9 SDK before running this build' }
@{ sdk = @{ version = $sdk.ToString(); rollForward = 'disable' } } |
    ConvertTo-Json -Depth 3 | Set-Content -Encoding utf8 (Join-Path $repo 'global.json')
dotnet --info | Tee-Object -FilePath $log
if ($LASTEXITCODE -ne 0) { throw 'dotnet --info failed' }

# Upstream declares the same dependency twice. Retain the newer declared version.
$core = Join-Path $repo 'ModernFlyouts.Core\ModernFlyouts.Core.csproj'
[xml]$coreXml = Get-Content -Raw $core
$old = $coreXml.SelectSingleNode("//PackageReference[@Include='CommunityToolkit.Mvvm' and @Version='8.2.1']")
$new = $coreXml.SelectSingleNode("//PackageReference[@Include='CommunityToolkit.Mvvm' and @Version='8.3.2']")
if ($old -and $new) {
    [void]$old.ParentNode.RemoveChild($old)
    $coreXml.Save($core)
}
# No managed source changes, no .NET major-version migration.
dotnet publish ModernFlyouts/ModernFlyouts.csproj -c Release -r win-x64 --self-contained true -p:Platform=x64 -p:RuntimeIdentifiers=win-x64 -p:PublishProfile=win-x64 -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -p:PublishReadyToRun=true -p:PublishTrimmed=false -o $stage 2>&1 |
    Tee-Object -FilePath $log -Append
if ($LASTEXITCODE -ne 0) { throw "dotnet publish failed ($LASTEXITCODE)" }
if (-not (Test-Path (Join-Path $stage 'ModernFlyouts.exe'))) { throw 'Missing application executable' }

# Preserve upstream package identity requirements, but distinguish the local test.
# Use the original 100% scale shell images directly (no .pri generation required).
[xml]$manifest = Get-Content -Raw 'ModernFlyouts.Package\Package.appxmanifest'
$ns = New-Object System.Xml.XmlNamespaceManager($manifest.NameTable)
$ns.AddNamespace('f', 'http://schemas.microsoft.com/appx/manifest/foundation/windows10')
$ns.AddNamespace('uap', 'http://schemas.microsoft.com/appx/manifest/uap/windows10')
$ns.AddNamespace('uap5', 'http://schemas.microsoft.com/appx/manifest/uap/windows10/5')
$pkg = $manifest.DocumentElement
$pkg.SetAttribute('IgnorableNamespaces', 'uap rescap uap5 uap7')
$identity = $manifest.SelectSingleNode('/f:Package/f:Identity', $ns)
$publisher = 'CN=GAGOIL ModernFlyouts Test'
$identity.SetAttribute('Name', 'GAGOIL.ModernFlyouts.Test')
$identity.SetAttribute('Publisher', $publisher)
$identity.SetAttribute('Version', '0.10.0.5')
$identity.SetAttribute('ProcessorArchitecture', 'x64')
$manifest.SelectSingleNode('/f:Package/f:Properties/f:DisplayName', $ns).InnerText = 'ModernFlyouts (P0 Test)'
$manifest.SelectSingleNode('/f:Package/f:Properties/f:PublisherDisplayName', $ns).InnerText = 'GAGOIL test rebuild'
$app = $manifest.SelectSingleNode('/f:Package/f:Applications/f:Application', $ns)
$app.SetAttribute('Executable', 'ModernFlyouts.exe')
$visual = $app.SelectSingleNode('uap:VisualElements', $ns)
$visual.SetAttribute('DisplayName', 'ModernFlyouts (P0 Test)')
$visual.SetAttribute('Description', 'Local beta.5 test rebuild of ModernFlyouts.')
$visual.SelectSingleNode('uap:DefaultTile', $ns).SetAttribute('ShortName','ModernFlyouts Test')
$startup = $app.SelectSingleNode('f:Extensions/uap5:Extension/uap5:StartupTask', $ns)
$startup.SetAttribute('Enabled', 'false')
$startup.SetAttribute('DisplayName', 'ModernFlyouts (P0 Test)')
$res = $manifest.SelectSingleNode('/f:Package/f:Resources', $ns)
foreach ($node in @($res.ChildNodes)) {
    if ($node.NodeType -eq [System.Xml.XmlNodeType]::Element -and $node.GetAttribute('Language') -ne 'en-us') {
        [void]$res.RemoveChild($node)
    }
}
$images = New-Item -ItemType Directory -Force -Path (Join-Path $stage 'Images')
Get-ChildItem 'ModernFlyouts.Package\Images' -Filter '*.scale-100.png' | ForEach-Object {
    Copy-Item $_.FullName (Join-Path $images.FullName ($_.Name -replace '\.scale-100',''))
}
$manifest.Save((Join-Path $stage 'AppxManifest.xml'))
Copy-Item LICENSE,NOTICE.md -Destination $stage
# Release packaging uses the .NET app executable, not the historical native host.
$sdkBin = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin'
$kit = Get-ChildItem $sdkBin -Directory |
    Where-Object { Test-Path (Join-Path $_.FullName 'x64\makeappx.exe') } |
    Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
if (-not $kit) { throw 'Windows SDK packaging tools not found' }
$makeappx = Join-Path $kit.FullName 'x64\makeappx.exe'
$signtool = Join-Path $kit.FullName 'x64\signtool.exe'
$msix = Join-Path $art 'ModernFlyouts-beta5-P0-x64.msix'
& $makeappx pack /d $stage /p $msix /o 2>&1 | Tee-Object -FilePath $log -Append
if ($LASTEXITCODE -ne 0) { throw "MakeAppx failed ($LASTEXITCODE)" }

# Ephemeral test signing key, kept only in the runner's user certificate store.
$cert = New-SelfSignedCertificate -Type CodeSigningCert -Subject $publisher -CertStoreLocation 'Cert:\CurrentUser\My' -KeyAlgorithm RSA -KeyLength 2048 -HashAlgorithm SHA256 -KeyExportPolicy NonExportable -NotAfter (Get-Date).AddDays(365)
$cer = Join-Path $art 'ModernFlyouts-Test.cer'
Export-Certificate -Cert $cert -FilePath $cer | Out-Null
try {
    & $signtool sign /fd SHA256 /sha1 $cert.Thumbprint /s My $msix 2>&1 | Tee-Object -FilePath $log -Append
    if ($LASTEXITCODE -ne 0) { throw "SignTool sign failed ($LASTEXITCODE)" }
    # Trust the exact leaf only on the disposable runner for verification.
    Import-Certificate -FilePath $cer -CertStoreLocation 'Cert:\LocalMachine\TrustedPeople' | Out-Null
    & $signtool verify /pa /v $msix 2>&1 | Tee-Object -FilePath $log -Append
    if ($LASTEXITCODE -ne 0) { throw "SignTool verify failed ($LASTEXITCODE)" }
    @(
        "Source baseline: $baseline"
        "Build commit: $head"
        "SDK: $sdk"
        "Windows SDK: $($kit.Name)"
        "Certificate subject: $($cert.Subject)"
        "Certificate thumbprint: $($cert.Thumbprint)"
        "Certificate expires: $($cert.NotAfter.ToUniversalTime().ToString('o'))"
        'Verification: signed package passed SignTool /pa; runtime test pending.'
    ) | Set-Content -Encoding utf8 (Join-Path $art 'BUILD_INFO.txt')
    Get-Content (Join-Path $art 'BUILD_INFO.txt')
    Copy-Item docs/P0_REBUILD.md,LICENSE,NOTICE.md -Destination $art
    Get-ChildItem $art -File | Sort-Object Name | ForEach-Object {
        '{0}  {1}' -f (Get-FileHash $_.FullName -Algorithm SHA256).Hash, $_.Name
    } | Set-Content -Encoding ascii (Join-Path $art 'SHA256SUMS.txt')
} finally {
    Remove-Item "Cert:\CurrentUser\My\$($cert.Thumbprint)" -Force -ErrorAction SilentlyContinue
    Remove-Item "Cert:\LocalMachine\TrustedPeople\$($cert.Thumbprint)" -Force -ErrorAction SilentlyContinue
}
