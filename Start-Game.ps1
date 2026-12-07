[CmdletBinding()]
param([string]$GamePath,[string]$ArchivePath,[string]$SavePath,[string]$ModPath,[string]$SessionPath,[string]$LauncherPath)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'SaveTools.ps1')
. (Join-Path $PSScriptRoot 'GameTools.ps1')
. (Join-Path $PSScriptRoot 'SessionTools.ps1')
$lock = $null
try {
    $profile = Select-GameProfile
    $lock = Enter-SaveLock $profile
    Assert-GameClosed $profile
    if ($profile.Id -ne 'hollow-knight') {
        Assert-SessionClosed $profile
        if ($profile.Id -ne 'minecraft') {
            $install = Select-GameInstall $profile $GamePath
            Write-Host "Game: $install"
            Write-Warning "Steam Cloud co the thay the save cua $($profile.Name). Hay tat Cloud cho game truoc khi restore."
        }
        $mod = Confirm-SessionMod $profile $ModPath
        $launcher = Get-SessionLauncher $profile $mod $LauncherPath
        if (!$ArchivePath) {
            $choice = Read-Host '1 = Restore ZIP, 2 = Mo cong cu chinh thuc (Enter de huy)'
            if ($choice -eq '1') {
                $ArchivePath = Read-Host 'Duong dan ZIP cua phien choi'
                if (!$ArchivePath) { throw 'Chua chon ZIP.' }
            } elseif ($choice -ne '2') { throw 'Da huy.' }
        }
        if ($ArchivePath) {
            $roots = Get-SessionRoots $profile $SavePath $mod $SessionPath -Restore
            if ((Read-Host 'Xac nhan da dong game/server va chon dung seed/slot (nhap RESTORE)') -cne 'RESTORE') { throw 'Da huy restore.' }
            $backups = Join-Path $env:LOCALAPPDATA 'ArchiPlay-Lite\Backups'
            $result = Restore-SessionBundle $profile $roots (Resolve-SessionPath $ArchivePath) $backups
            Write-Host "Da restore phien. SHA-256 ZIP du phong: $($result.Backup.SHA256)"
            if ($result.WorldOriginal) { Write-Host "World goc: $($result.WorldOriginal)" }
        }
        Start-SessionGame $profile $launcher
        return
    }
    $install = Select-GameInstall $profile $GamePath
    Write-Host "Game: $install"
    Write-Warning 'Steam Cloud co the ghi de save khi mo game. Hay tat Steam Cloud rieng cho Hollow Knight truoc khi backup/restore va truoc khi mo game lai.'
    Confirm-GameMods $profile $install
    $save = Get-SavePath $profile
    if (!$ArchivePath) {
        Write-Host '1. Restore tu ZIP'
        Write-Host '2. Bat dau game moi trong slot trong'
        $choice = Read-Host 'Chon 1 hoac 2 (Enter de huy)'
        switch ($choice) {
            '1' { $ArchivePath = Read-Host 'Nhap duong dan file ZIP' }
            '2' { Write-Host 'Trong menu game, chon slot trong va che do Archipelago. Cac slot hien co duoc giu lai.' }
            default { throw 'Da huy.' }
        }
        if ($choice -eq '1' -and !$ArchivePath) { throw 'Chua chon ZIP.' }
    }
    if ($ArchivePath) {
        if ((Read-Host 'Xac nhan Steam Cloud cua game da tat hoac ban khong dung Steam (nhap RESTORE)') -cne 'RESTORE') {
            throw 'Da huy restore.'
        }
        $backups = Join-Path $env:LOCALAPPDATA 'ArchiPlay-Lite\Backups'
        $result = Restore-SaveZip $profile ($ArchivePath.Trim().Trim('"')) $save $backups
        Write-Host "Da restore: $($result.Save)"
        if ($result.Backup) {
            Write-Host "ZIP backup: $($result.Backup.Path)"
            Write-Host "SHA-256: $($result.Backup.SHA256)"
            Write-Host "Thu muc save goc: $($result.Original)"
        }
    }
    Assert-GameClosed $profile
    Start-Process -FilePath (Join-Path $install $profile.Executable) -WorkingDirectory $install
    Write-Host 'Da gui lenh mo Hollow Knight.'
} catch {
    Write-Error -Message $_.Exception.Message -ErrorAction Continue
    exit 1
} finally {
    if ($null -ne $lock) { $lock.Dispose() }
}
