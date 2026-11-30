param([int]$ParentProcessId, [string]$TargetExe, [string]$Package, [string]$Stage, [string]$Mode, [string]$FailureFile, [string]$ExpectedVersion)
$ErrorActionPreference = 'Stop'
$target = Split-Path -Parent $TargetExe
# Stage portable files before Kelivo exits; a broken ZIP must leave it running.
if ($Mode -eq 'extract') {
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  try {
    [IO.Compression.ZipFile]::ExtractToDirectory($Package, (Join-Path $Stage 'new'))
  } catch [IO.InvalidDataException] {
    exit 2 # Invalid package; the app can discard it before attempting a restart.
  }
  if (!(Test-Path -LiteralPath (Join-Path $Stage 'new\kelivo.exe') -PathType Leaf)) { exit 2 }
  exit 0
}
$committed = $false
$written = [System.Collections.Generic.List[string]]::new()
try {
  $parentProcess = Get-Process -Id $ParentProcessId -ErrorAction Stop
  # Pin the handle before allowing Kelivo to exit (even if it exits immediately).
  $null = $parentProcess.Handle
  if ($Mode -eq 'setup') {
    $scope = $null
    $uninstaller = Join-Path $target 'unins000.exe'
    foreach ($hive in @('HKLM', 'HKCU')) {
      $keys = "${hive}:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*"
      $match = Get-ItemProperty -Path $keys -Name UninstallString -ErrorAction SilentlyContinue |
        Where-Object { $_.UninstallString -and $_.UninstallString.Trim('"') -ieq $uninstaller } |
        Select-Object -First 1
      if ($match) {
        $scope = if ($hive -eq 'HKLM') { '/ALLUSERS' } else { '/CURRENTUSER' }
        break
      }
    }
    if (!$scope) { throw 'Cannot identify the registered Kelivo installation' }
  }
  [Console]::Out.WriteLine('KELIVO_READY')
  [Console]::Out.Flush()
  $parentProcess.WaitForExit()
  if (!(Test-Path -LiteralPath (Join-Path $Stage 'install.request') -PathType Leaf)) { exit 0 }
  $committed = $true
  [IO.File]::WriteAllText($FailureFile, 'Kelivo exited; starting the update.')
  if ($Mode -eq 'setup') {
    $argsLine = '/SILENT /SUPPRESSMSGBOXES /NORESTART ' + $scope + ' /DIR="' + $target + '"'
    $setup = Start-Process -FilePath $Package -ArgumentList $argsLine -PassThru
    $setup.WaitForExit()
    if ($setup.ExitCode -ne 0) { throw "Setup exited with $($setup.ExitCode)" }
    # A successful Setup exit only counts if it updated the running copy.
    $installed = (Get-Item -LiteralPath $TargetExe).VersionInfo
    $actual = [version]::new($installed.ProductMajorPart, $installed.ProductMinorPart, $installed.ProductBuildPart)
    $parts = ($ExpectedVersion.Split('.') + @('0', '0'))[0..2]
    if ($actual -ne [version]($parts -join '.')) {
      throw "Expected $ExpectedVersion at $TargetExe; found $actual"
    }
  } else {
    $new = Join-Path $Stage 'new'
    $backup = Join-Path $Stage 'previous'
    foreach ($file in Get-ChildItem -LiteralPath $new -File -Recurse -Force) {
      $relative = $file.FullName.Substring($new.Length + 1)
      $dest = Join-Path $target $relative
      if ([IO.Directory]::Exists($dest)) { throw "Package file conflicts with existing directory: $relative" }
      if (Test-Path -LiteralPath $dest -PathType Leaf) {
        $saved = Join-Path $backup $relative
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($saved)) | Out-Null
        [IO.File]::Copy($dest, $saved)
      }
      [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest)) | Out-Null
      $written.Add($relative)
      [IO.File]::Copy($file.FullName, $dest, $true)
    }
  }
  Start-Process -FilePath $TargetExe -WorkingDirectory $target
  Remove-Item -LiteralPath $FailureFile -Force -ErrorAction SilentlyContinue
  if ($Mode -eq 'setup') { Remove-Item -LiteralPath $Package -Force -ErrorAction SilentlyContinue }
} catch {
  [IO.File]::WriteAllText($FailureFile, $_.Exception.Message)
  if (!$committed) { exit 1 } # Kelivo is still running.
  # Restore only package-owned files, preserving portable data and unrelated files.
  $restored = $true
  foreach ($relative in $written) {
    try {
      $dest = Join-Path $target $relative
      $saved = Join-Path $backup $relative
      if ([IO.File]::Exists($saved)) { [IO.File]::Copy($saved, $dest, $true) } else { [IO.File]::Delete($dest) }
    } catch {
      $restored = $false
      [IO.File]::AppendAllText($FailureFile, [Environment]::NewLine + $_.Exception.Message)
    }
  }
  Start-Process -FilePath $TargetExe -WorkingDirectory $target
  if (!$restored) { exit 1 } # Keep the backup if a locked file prevented recovery.
}
Remove-Item -LiteralPath $Stage -Recurse -Force
