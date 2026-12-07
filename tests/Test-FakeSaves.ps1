$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot
. (Join-Path $project 'SaveTools.ps1')
. (Join-Path $project 'GameTools.ps1')

function Assert-Test([bool]$Condition,[string]$Message) {
    if (!$Condition) { throw $Message }
}

function Assert-Rejected([scriptblock]$Operation,[string]$Expected) {
    try { & $Operation | Out-Null }
    catch {
        if ($_.Exception.Message -like "*$Expected*") { return }
        throw
    }
    throw "Unexpected success; expected $Expected"
}

function New-FixtureZip([string]$Path,[string[]]$Entries,[string]$Payload = 'fixture payload') {
    $archive = [IO.Compression.ZipFile]::Open($Path,'Create')
    try {
        foreach ($name in $Entries) {
            $entry = $archive.CreateEntry($name,'NoCompression')
            $writer = [IO.StreamWriter]::new($entry.Open(),[Text.UTF8Encoding]::new($false))
            try { $writer.Write($Payload) } finally { $writer.Dispose() }
        }
    } finally { $archive.Dispose() }
}

$fixture = Join-Path ([IO.Path]::GetTempPath()) ('archiplay-fixture-' + [guid]::NewGuid().ToString('N'))
$envBefore = @{ User=$env:USERPROFILE; Local=$env:LOCALAPPDATA; Game=$env:ARCHIPLAY_GAME_PATH; ProgramFiles=$env:ProgramFiles }
[void][IO.Directory]::CreateDirectory($fixture)
try {
    $profile = Import-PowerShellDataFile (Join-Path $project 'Profiles\HollowKnight.psd1')
    $env:USERPROFILE = Join-Path $fixture 'user'
    $env:LOCALAPPDATA = Join-Path $fixture 'local'
    $save = Get-SavePath $profile
    $mod = Join-Path $save 'mod_data\archipelago'
    [void][IO.Directory]::CreateDirectory($mod)
    [void][IO.Directory]::CreateDirectory((Join-Path $save 'empty'))
    Set-Content -LiteralPath (Join-Path $save 'user1.dat') -Value 'current original save'
    Set-Content -LiteralPath (Join-Path $mod 'state.json') -Value '{"original":true}'
    Set-Content -LiteralPath (Join-Path $save 'mod config.json') -Value '{"mod":true}'

    $zip = Join-Path $fixture 'backup.zip'
    $backupFolder = Join-Path $fixture 'before'
    $result = New-SaveZip $profile $save $zip
    Assert-Test ($result.SHA256 -eq (Get-FileHash -LiteralPath $zip).Hash) 'Wrong ZIP SHA-256'
    Assert-Rejected { New-SaveZip $profile $save $zip } 'File da ton tai'
    Assert-Rejected { New-SaveZip $profile $save (Join-Path $save 'bad.zip') } 'nam ngoai'
    $restored = Restore-SaveZip $profile $zip $save $backupFolder
    Assert-Test (Test-Path -LiteralPath (Join-Path $restored.Original 'user1.dat')) 'Original directory was not preserved'
    Assert-Test (Test-Path -LiteralPath $restored.Backup.Path) 'Restore did not back up original'
    Assert-Test (Test-Path -LiteralPath (Join-Path $save 'empty') -PathType Container) 'Empty directory was lost'
    Assert-Test ((Get-FileHash -LiteralPath (Join-Path $save 'mod_data\archipelago\state.json')).Hash -eq
        (Get-FileHash -LiteralPath (Join-Path $restored.Original 'mod_data\archipelago\state.json')).Hash) 'Mod data hash differs'

    $wrapped = Join-Path $fixture 'wrapped.zip'
    New-FixtureZip $wrapped @('Hollow Knight/user2.dat','Hollow Knight/mod/state.json')
    $restored = Restore-SaveZip $profile $wrapped $save $backupFolder
    Assert-Test (Test-Path -LiteralPath (Join-Path $save 'user2.dat')) 'Wrapped ZIP was not unwrapped'
    Assert-Test (!(Test-Path -LiteralPath (Join-Path $save 'user1.dat'))) 'Old slot leaked into restored state'
    Assert-Test (Test-Path -LiteralPath (Join-Path $restored.Original 'user1.dat')) 'Replaced slot was lost'

    foreach ($case in @(
        @{ Name='traversal'; Paths=@('user1.dat','../escape.txt'); Error='khong an toan' }
        @{ Name='absolute'; Paths=@('user1.dat','C:/escape.txt'); Error='khong an toan' }
        @{ Name='reserved'; Paths=@('user1.dat','NUL.txt'); Error='khong an toan' }
        @{ Name='duplicate'; Paths=@('user1.dat','USER1.DAT'); Error='trung nhau' }
        @{ Name='collision'; Paths=@('user1.dat','mods','mods/state.json'); Error='trung ten' }
        @{ Name='other'; Paths=@('other.txt'); Error='save slot' }
    )) {
        $bad = Join-Path $fixture ($case.Name + '.zip')
        New-FixtureZip $bad $case.Paths
        $before = (Get-FileHash -LiteralPath (Join-Path $save 'user2.dat')).Hash
        Assert-Rejected { Restore-SaveZip $profile $bad $save $backupFolder } $case.Error
        Assert-Test ($before -eq (Get-FileHash -LiteralPath (Join-Path $save 'user2.dat')).Hash) 'Invalid ZIP changed the original'
    }
    $corrupt = Join-Path $fixture 'bad-crc.zip'
    $needle = 'ARCHIPLAY-CRC-FIXTURE-12345'
    New-FixtureZip $corrupt @('user1.dat') $needle
    $bytes = [IO.File]::ReadAllBytes($corrupt)
    $at = [Text.Encoding]::ASCII.GetString($bytes).IndexOf($needle,[StringComparison]::Ordinal)
    Assert-Test ($at -ge 0) 'Could not locate stored ZIP bytes'
    $bytes[$at] = $bytes[$at] -bxor 1
    [IO.File]::WriteAllBytes($corrupt,$bytes)
    Assert-Rejected { Restore-SaveZip $profile $corrupt $save $backupFolder } 'CRC'
    Assert-Test (Test-Path -LiteralPath (Join-Path $save 'user2.dat')) 'Bad CRC changed the original'

    $emptySave = Join-Path $fixture 'empty-save'
    [void][IO.Directory]::CreateDirectory($emptySave)
    $r = Restore-SaveZip $profile $wrapped $emptySave $backupFolder
    Assert-Test (Test-Path -LiteralPath $r.Backup.Path) 'Empty original directory was not archived'
    Assert-Test (Test-Path -LiteralPath $r.Original -PathType Container) 'Empty original directory was lost'

    $game = Join-Path $fixture 'RevoltG\Games\Hollow Knight'
    $managed = Join-Path $game $profile.ManagedFolder
    [void][IO.Directory]::CreateDirectory((Join-Path $managed 'Mods\Disabled'))
    Copy-Item -LiteralPath (Join-Path $env:SystemRoot 'System32\whoami.exe') -Destination (Join-Path $game $profile.Executable)
    foreach ($name in 'MMHOOK_Assembly-CSharp.dll','Mods\Archipelago.HollowKnight.dll','Mods\Disabled\ArchipelagoMapMod.dll') {
        [IO.File]::WriteAllText((Join-Path $managed $name),'fake')
    }
    $missing = @(Get-MissingMods $profile $game)
    Assert-Test ($missing.Count -eq 1 -and $missing[0] -eq 'Archipelago Map Mod') 'Disabled map mod was treated as installed'
    Move-Item -LiteralPath (Join-Path $managed 'Mods\Disabled\ArchipelagoMapMod.dll') -Destination (Join-Path $managed 'Mods\ArchipelagoMapMod.dll')
    Assert-Test (@(Get-MissingMods $profile $game).Count -eq 0) 'Installed mods were not recognized'
    $env:ARCHIPLAY_GAME_PATH = $game
    Assert-Test ($game -in @(Find-GameInstall $profile)) 'Custom install discovery failed'

    $env:ProgramFiles = Join-Path $fixture 'programs'
    $steam = Join-Path $env:ProgramFiles 'Steam\steamapps'
    $library = Join-Path $fixture 'custom-steam'
    $steamGame = Join-Path $library 'steamapps\common\HK Custom'
    [void][IO.Directory]::CreateDirectory($steam)
    [void][IO.Directory]::CreateDirectory($steamGame)
    $libraryEscaped = $library.Replace('\','\\')
    Set-Content -LiteralPath (Join-Path $steam 'libraryfolders.vdf') -Value ('"path" "'+$libraryEscaped+'"')
    Set-Content -LiteralPath (Join-Path $library 'steamapps\appmanifest_367520.acf') -Value '"installdir" "HK Custom"'
    Copy-Item -LiteralPath (Join-Path $game $profile.Executable) -Destination (Join-Path $steamGame $profile.Executable)
    Assert-Test ($steamGame -in @(Find-GameInstall $profile)) 'External Steam library detection failed'
    $env:ProgramFiles = $envBefore.ProgramFiles

    $lock = Enter-SaveLock $profile
    try { Assert-Rejected { Enter-SaveLock $profile } 'Khong the khoa save' }
    finally { $lock.Dispose() }
    $process = Start-Process (Join-Path $env:SystemRoot 'System32\ping.exe') -ArgumentList '-t 127.0.0.1' -WindowStyle Hidden -PassThru
    try {
        $guardProfile = $profile.Clone()
        $guardProfile.ProcessName = $process.ProcessName
        Assert-Rejected { Assert-GameClosed $guardProfile } 'Hay thoat'
    } finally { Stop-Process -Id $process.Id -ErrorAction SilentlyContinue }

    # Drive both real entry points while keeping all I/O inside this fake Windows profile.
    $answers = [Collections.Generic.Queue[string]]::new()
    function Read-Host { param([string]$Prompt); $answers.Dequeue() }
    $endZip = Join-Path $fixture 'end-game.zip'
    $answers.Enqueue('1')
    & (Join-Path $project 'End-Game.ps1') -OutputPath $endZip -NoOpenFolder
    Assert-Test (Test-Path -LiteralPath $endZip) 'End-Game.ps1 did not publish the ZIP'
    $answers.Enqueue('1')
    $answers.Enqueue('RESTORE')
    & (Join-Path $project 'Start-Game.ps1') -GamePath $game -ArchivePath $endZip
    Assert-Test (Test-Path -LiteralPath (Join-Path $save 'mod\state.json')) 'Start-Game.ps1 did not restore mod data'
    Start-Sleep -Milliseconds 700
    $currentHash = (Get-FileHash -LiteralPath (Join-Path $save 'user2.dat')).Hash
    $answers.Enqueue('1')
    $answers.Enqueue('2')
    & (Join-Path $project 'Start-Game.ps1') -GamePath $game
    Assert-Test ($currentHash -eq (Get-FileHash -LiteralPath (Join-Path $save 'user2.dat')).Hash) 'New game changed an existing save'
    $mock = Get-Process -Name $profile.ProcessName -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -eq (Join-Path $game $profile.Executable) }
    if ($mock) { $mock | Wait-Process -Timeout 5 }
    Start-Sleep -Milliseconds 300
    Write-Host 'PASS: backup/restore, CRC, SHA-256, unsafe ZIP, game guard, game discovery, mod detection and both scripts.'
} finally {
    $env:USERPROFILE = $envBefore.User
    $env:LOCALAPPDATA = $envBefore.Local
    $env:ARCHIPLAY_GAME_PATH = $envBefore.Game
    $env:ProgramFiles = $envBefore.ProgramFiles
    $full = [IO.Path]::GetFullPath($fixture)
    if ([IO.Path]::GetDirectoryName($full).TrimEnd('\') -eq [IO.Path]::GetTempPath().TrimEnd('\') -and
        [IO.Path]::GetFileName($full) -like 'archiplay-fixture-*') {
        Remove-Item -LiteralPath $full -Recurse -Force
    }
}
