# Packs the built app for the Microsoft Store, then installs and opens a copy
# to be sure it works. The store signs the package itself.
param([Parameter(Mandatory)][string]$Version)
$ErrorActionPreference = 'Stop'

function Invoke-Tool([string]$tool, [string[]]$arguments) {
  & $tool @arguments | Out-Host
  if ($LASTEXITCODE -ne 0) { throw "$(Split-Path $tool -Leaf) failed" }
}

$sdk = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\makeappx.exe" |
  Sort-Object { [version]$_.Directory.Parent.Name } | Select-Object -Last 1 -ExpandProperty DirectoryName
if (-not $sdk) { throw 'The Windows SDK was not found' }

$root = Resolve-Path "$PSScriptRoot\..\.."
$layout = "$root\build\store"
Remove-Item $layout -Recurse -Force -ErrorAction Ignore
Copy-Item "$root\build\windows\x64\runner\Release" $layout -Recurse
Copy-Item "$PSScriptRoot\Assets" $layout -Recurse

# Not every computer has the Visual C++ libraries that Flutter needs
$vs = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -property installationPath
$crt = Get-ChildItem "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -Directory |
  Sort-Object FullName | Select-Object -Last 1
if (-not $crt) { throw 'The Visual C++ libraries were not found' }
'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll' |
  ForEach-Object { Copy-Item "$($crt.FullName)\$_" $layout }

# 2.0.5-1 becomes 2.0.5.0: the store wants a zero at the end
[xml]$manifest = Get-Content "$PSScriptRoot\AppxManifest.xml" -Raw
$manifest.Package.Identity.Version = ($Version -split '-')[0] + '.0'
$manifest.Save("$layout\AppxManifest.xml")

# The index lets Windows choose the right icon size, all in one file
$config = "$root\build\priconfig.xml"
Invoke-Tool "$sdk\makepri.exe" @('createconfig', '/cf', $config, '/dq', 'en-US', '/o')
[xml]$settings = Get-Content $config -Raw
$packaging = $settings.SelectSingleNode('/resources/packaging')
if ($packaging) { [void]$packaging.ParentNode.RemoveChild($packaging) }
$settings.Save($config)
Invoke-Tool "$sdk\makepri.exe" @('new', '/pr', $layout, '/cf', $config, '/mn', "$layout\AppxManifest.xml", '/of', "$layout\resources.pri", '/o')

$package = "$root\RateMe_${Version}_store.msix"
Invoke-Tool "$sdk\makeappx.exe" @('pack', '/o', '/d', $layout, '/p', $package)

# Try a copy signed with a certificate that only lives here
$identity = $manifest.Package.Identity
$certificate = New-SelfSignedCertificate -Type CodeSigningCert -Subject $identity.Publisher -CertStoreLocation Cert:\CurrentUser\My
$trusted = [Security.Cryptography.X509Certificates.X509Store]::new('Root', 'LocalMachine')
$trusted.Open('ReadWrite'); $trusted.Add($certificate); $trusted.Close()
$copy = "$root\build\test.msix"
Copy-Item $package $copy -Force
Invoke-Tool "$sdk\signtool.exe" @('sign', '/fd', 'SHA256', '/sha1', $certificate.Thumbprint, $copy)

Add-AppxPackage $copy
$installed = Get-AppxPackage $identity.Name
$database = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'rateme.db'
try {
  Start-Process "shell:AppsFolder\$($installed.PackageFamilyName)!RateMe"
  Start-Sleep 15
  $process = Get-Process rateme -ErrorAction Ignore
  if (-not $process) { throw 'The installed app did not stay open' }
  Write-Host "Running from $($process.Path)"
  if ($process.Path -notlike '*\WindowsApps\*') { throw 'The app did not start from the package' }
  if (-not (Test-Path $database)) { throw "The collection was not created in $database" }
  $process | Stop-Process -Force
} finally {
  $installed | Remove-AppxPackage
}
if (-not (Test-Path $database)) { throw 'Removing the app removed the collection' }
Write-Host 'The package installs, opens and keeps the collection in Documents'
