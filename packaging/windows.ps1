param(
    [Parameter(Mandatory)][string]$Asset,
    [Parameter(Mandatory)][string]$Version
)

$ErrorActionPreference = 'Stop'
$programFiles = ${env:ProgramFiles(x86)}
$compiler = Join-Path $programFiles 'Inno Setup 6\ISCC.exe'
if (-not (Test-Path -LiteralPath $compiler)) {
    choco install innosetup --yes --no-progress
    if ($LASTEXITCODE -ne 0) { throw "Inno Setup installation failed: $LASTEXITCODE" }
}
$bundle = 'build\windows\x64\runner\Release'
$vswhere = Join-Path $programFiles 'Microsoft Visual Studio\Installer\vswhere.exe'
$visualStudio = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
$runtime = Get-ChildItem "$visualStudio\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -Directory |
    Where-Object { Test-Path (Join-Path $_.FullName 'msvcp140.dll') } |
    Sort-Object { [version]$_.Parent.Parent.Name } -Descending |
    Select-Object -First 1
if (-not $runtime) { throw 'The x64 Visual C++ runtime was not found.' }
Copy-Item "$($runtime.FullName)\*.dll" -Destination $bundle

& $compiler "/DReleaseVersion=$Version" "/O$PWD" "/F$([IO.Path]::GetFileNameWithoutExtension($Asset))" 'packaging\windows.iss'
if ($LASTEXITCODE -ne 0) { throw "Inno Setup compiler failed: $LASTEXITCODE" }

$location = Join-Path $env:LOCALAPPDATA 'Programs\NAT Toolbox'
$shortcut = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\NAT Toolbox.lnk'
$uninstaller = Join-Path $location 'unins000.exe'
$exe = Join-Path $location 'nat_tester.exe'
$silent = '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART'
if ((Test-Path $location) -or (Test-Path $shortcut)) {
    throw 'The installation test requires a runner without NAT Toolbox installed.'
}
$app = $null
try {
    $install = Start-Process -FilePath (Resolve-Path $Asset) -ArgumentList $silent -Wait -PassThru
    if ($install.ExitCode -ne 0) { throw "Installation failed: $($install.ExitCode)" }
    if (-not (Test-Path $exe) -or -not (Test-Path $shortcut)) { throw 'The program or Start menu shortcut is missing.' }
    $app = Start-Process -FilePath $exe -WorkingDirectory $location -PassThru
    $deadline = [DateTime]::UtcNow.AddSeconds(20)
    do {
        Start-Sleep -Seconds 1
        $app.Refresh()
        if ($app.HasExited) { throw "The application exited early: $($app.ExitCode)" }
    } until ($app.MainWindowHandle -ne 0 -or [DateTime]::UtcNow -ge $deadline)
    if ($app.MainWindowHandle -eq 0) { throw 'The application window did not open.' }
} finally {
    if ($app -and -not $app.HasExited) { Stop-Process -Id $app.Id; $app.WaitForExit() }
    if (Test-Path $uninstaller) {
        $remove = Start-Process -FilePath $uninstaller -ArgumentList $silent -Wait -PassThru
        if ($remove.ExitCode -ne 0) { throw "Uninstall failed: $($remove.ExitCode)" }
    }
}
if ((Test-Path $exe) -or (Test-Path $shortcut)) { throw 'The uninstaller left the program or shortcut behind.' }
Write-Host 'Windows installation, window launch and removal passed.'
