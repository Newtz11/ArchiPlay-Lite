[CmdletBinding()]
param([string]$OutputPath,[switch]$NoOpenFolder,[string]$SavePath,[string]$ModPath,[string]$SessionPath)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'SaveTools.ps1')
. (Join-Path $PSScriptRoot 'SessionTools.ps1')
$lock = $null
try {
    $profile = Select-GameProfile
    $lock = Enter-SaveLock $profile
    Assert-GameClosed $profile
    if ($profile.Id -eq 'hollow-knight') {
        $save = Get-SavePath $profile
        if (!(Test-Path -LiteralPath $save -PathType Container)) { throw "Khong tim thay thu muc save: $save" }
        Write-Host "Save: $save"
    } else {
        Assert-SessionClosed $profile
        $roots = Get-SessionRoots $profile $SavePath $ModPath $SessionPath
        Write-Host "Save/world: $($roots.SaveName) | Seed data: $($roots.Mod)"
        if ($roots.Instance) { Write-Host "APMC: $($roots.Instance)" }
    }
    if ($profile.Id -ne 'minecraft') {
        Write-Warning "Neu dung Steam, hay doi Cloud dong bo xong hoac tat Cloud cho $($profile.Name) de tranh save thay doi khi backup."
    }
    $name = "$($profile.Id)-$(Get-Date -Format 'yyyyMMdd-HHmmss').zip"
    if (!$OutputPath) {
        $docs = [Environment]::GetFolderPath('MyDocuments')
        if (!$docs) { $docs = Join-Path $env:USERPROFILE 'Documents' }
        $OutputPath = Read-Host "Nhap thu muc hoac duong dan ZIP (Enter = $docs\$name)"
        if (!$OutputPath) { $OutputPath = Join-Path $docs $name }
    }
    $OutputPath = $OutputPath.Trim().Trim('"')
    if (Test-Path -LiteralPath $OutputPath -PathType Container) { $OutputPath = Join-Path $OutputPath $name }
    $result = if ($profile.Id -eq 'hollow-knight') { New-SaveZip $profile $save $OutputPath }
    else { New-SessionBundle $profile $roots $OutputPath }
    Write-Host "ZIP: $($result.Path)"
    Write-Host "SHA-256: $($result.SHA256)"
    if (!$NoOpenFolder) {
        $directory = [IO.Path]::GetDirectoryName($result.Path)
        Start-Process -FilePath explorer.exe -ArgumentList ('"{0}"' -f $directory)
    }
} catch {
    Write-Error -Message $_.Exception.Message -ErrorAction Continue
    exit 1
} finally {
    if ($null -ne $lock) { $lock.Dispose() }
}
