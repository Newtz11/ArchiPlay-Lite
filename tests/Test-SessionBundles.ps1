$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot
. (Join-Path $project 'SaveTools.ps1')
. (Join-Path $project 'GameTools.ps1')
. (Join-Path $project 'SessionTools.ps1')

function Assert-True([bool]$Condition,[string]$Message) { if (!$Condition) { throw $Message } }
function Assert-Rejected([scriptblock]$Action,[string]$Pattern) {
    try { & $Action | Out-Null }
    catch { if ($_.Exception.Message -match $Pattern) { return }; throw }
    throw 'Invalid operation unexpectedly succeeded.'
}
function Write-Fixture([string]$Path,[string]$Data) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    [IO.File]::WriteAllText($Path,$Data)
}
function Get-CimInstance {
    param($ClassName,$Filter,$ErrorAction)
    $javaFixture
}
function Read-Host { param([string]$Prompt); $answers.Dequeue() }
function Start-Process {
    param($FilePath,$WorkingDirectory)
    $launches.Add($FilePath)
}
$fixture = New-SessionWork
$oldHome = $env:USERPROFILE
$oldLocal = $env:LOCALAPPDATA
try {
    $env:USERPROFILE = Join-Path $fixture 'user'
    $env:LOCALAPPDATA = Join-Path $fixture 'local'
    $backups = Join-Path $fixture 'backups'
    $answers = [Collections.Generic.Queue[string]]::new()
    $launches = [Collections.Generic.List[string]]::new()
    $javaFixture = @()
    $profiles = @(Get-ChildItem (Join-Path $project 'Profiles') -Filter '*.psd1' | Sort-Object @{Expression={ $_.BaseName -ne 'HollowKnight' }},Name | ForEach-Object { Import-PowerShellDataFile $_.FullName })
    foreach ($profile in $profiles | Where-Object Id -ne 'hollow-knight') {
        $menu = [string]([array]::IndexOf($profiles,$profile)+1)
        $base = Join-Path $fixture $profile.Id
        $mod = Join-Path $base 'Runtime'
        $zip = Join-Path $base 'session.zip'
        $instance = $null
        $launcher = $null
        $game = $null
        if ($profile.Id -eq 'minecraft') {
            $save = Join-Path $mod 'Archipelago-seed-P1'
            $instance = Join-Path $base 'Client\Archipelago-seed-P1'
            $launcher = Join-Path $base 'ArchipelagoLauncher.exe'
            Write-Fixture $launcher 'fake launcher'
            Write-Fixture (Join-Path $save 'level.dat') 'world, incoming'
            Write-Fixture (Join-Path $save 'data\aprandomizer.dat') 'checks'
            Write-Fixture (Join-Path $save 'playerdata\some-player.dat') 'inventory'
            Write-Fixture (Join-Path $save 'DIM-1\region\r.0.0.mca') 'nether'
            Write-Fixture (Join-Path $save 'session.lock') 'excluded lock'
            Write-Fixture (Join-Path $mod 'mods\Archipelago.jar') 'fake mod'
            Write-Fixture (Join-Path $mod 'config\mod.toml') 'seed settings'
            Write-Fixture (Join-Path $mod 'server.properties') "level-name=Archipelago-seed-P1`nrcon.password=sample-secret"
            Write-Fixture (Join-Path $instance 'save.apmc') 'fake apmc'
            Write-Fixture (Join-Path $instance 'metadata.json') '{"description":"test"}'
            $javaFixture = @([pscustomobject]@{ CommandLine='java.exe --world Archipelago-seed-P1 net.neoforged' })
            Assert-Rejected { Assert-SessionClosed $profile } 'Minecraft Java'
            $javaFixture = @([pscustomobject]@{ CommandLine='java.exe unrelated-job.jar' })
            $args = @{ SavePath=$save; ModPath=$mod; SessionPath=$instance }
        } else {
            $game = Join-Path $base 'Steam library'
            Write-Fixture (Join-Path $game "Game\$($profile.Executable)") 'game'
            Assert-True ((Select-GameInstall $profile $game) -eq (Join-Path $game 'Game')) 'Nested Steam Game lookup failed.'
            $account = Join-Path (Get-SavePath $profile) 'fixture-steam-id'
            $save = Join-Path $account 'ap-seed-slot.sl2'
            Write-Fixture $save 'slot incoming'
            Write-Fixture ($save + '.bak') 'slot sidecar'
            Write-Fixture (Join-Path $account 'vanilla.sl2') 'unrelated slot'
            Write-Fixture (Join-Path $mod $profile.ModMarker) 'fake official mod'
            Write-Fixture (Join-Path $mod $profile.LaunchFile) 'fake official launcher'
            Write-Fixture (Join-Path $mod 'randomizer\event\m10_00.emevd.dcx') 'generated event'
            Write-Fixture (Join-Path $mod 'randomizer\foreign.dll') 'excluded binary'
            $configPath = if ($profile.Id -eq 'elden-ring') { 'randomizer\dll\apconfig.json' } else { 'apconfig.json' }
            Write-Fixture (Join-Path $mod $configPath) '{"seed":"test","slot":"P1","password":"sample-secret"}'
            $args = @{ SavePath=$save; ModPath=$mod }
        }
        $roots = Get-SessionRoots $profile $save $mod $instance
        $answers.Enqueue($menu)
        & (Join-Path $project 'End-Game.ps1') @args -OutputPath $zip -NoOpenFolder
        Assert-True (Test-Path -LiteralPath $zip -PathType Leaf) "$($profile.Id): End-Game did not produce a ZIP."
        $archive = [IO.Compression.ZipFile]::OpenRead($zip)
        try {
            Assert-True (@($archive.Entries | Where-Object Name -Match '\.(dll|jar|exe|bat)$').Count -eq 0) 'Binaries leaked into the session ZIP.'
            Assert-True (@($archive.Entries | Where-Object Name -eq 'session.lock').Count -eq 0) 'Minecraft lock leaked into ZIP.'
            foreach ($entry in $archive.Entries | Where-Object Name -In 'apconfig.json','server.properties') {
                $reader = [IO.StreamReader]::new($entry.Open())
                try { Assert-True ($reader.ReadToEnd() -notmatch 'sample-secret') 'A recognized credential leaked.' }
                finally { $reader.Dispose() }
            }
        } finally { $archive.Dispose() }

        if ($profile.Id -eq 'minecraft') {
            Write-Fixture (Join-Path $save 'level.dat') 'world, old'
            Write-Fixture (Join-Path $save 'region\obsolete.mca') 'old world only'
            Write-Fixture (Join-Path $mod 'OtherWorld\level.dat') 'unrelated world'
        } else {
            Write-Fixture $save 'slot old'
        }
        $badRoots = $roots.Clone()
        $badRoots.SaveName = 'wrong-target'
        Assert-Rejected { Restore-SessionBundle $profile $badRoots $zip $backups } 'khong khop'
        $wrongProfile = @($profiles | Where-Object { $_.Id -notin $profile.Id,'hollow-knight' })[0]
        Assert-Rejected { Restore-SessionBundle $wrongProfile $roots $zip $backups } 'save slot|ZIP phai'

        $answers.Enqueue($menu)
        $answers.Enqueue('RESTORE')
        & (Join-Path $project 'Start-Game.ps1') @args -ArchivePath $zip -GamePath $game -LauncherPath $launcher
        if ($profile.Id -eq 'minecraft') {
            Assert-True ((Get-Content -LiteralPath (Join-Path $save 'level.dat') -Raw) -eq 'world, incoming') 'World not restored.'
            Assert-True (!(Test-Path -LiteralPath (Join-Path $save 'region\obsolete.mca'))) 'Stale world chunks were merged.'
            Assert-True (Test-Path -LiteralPath (Join-Path $save 'data\aprandomizer.dat')) 'AP world data missing.'
            Assert-True (Test-Path -LiteralPath (Join-Path $save 'DIM-1\region\r.0.0.mca')) 'Nether missing.'
            Assert-True (Test-Path -LiteralPath (Join-Path $mod 'OtherWorld\level.dat')) 'Unrelated world changed.'
            Assert-True (@(Get-ChildItem -LiteralPath $mod -Directory -Filter '* - before ArchiPlay *').Count -eq 1) 'Original world not retained.'
            Assert-True ($launches.Contains($launcher)) 'Minecraft AP launcher not selected.'
        } else {
            Assert-True ((Get-Content -LiteralPath $save -Raw) -eq 'slot incoming') 'Save not restored.'
            Assert-True ((Get-Content -LiteralPath (Join-Path $account 'vanilla.sl2') -Raw) -eq 'unrelated slot') 'Unselected save changed.'
            Assert-True (@(Get-ChildItem -LiteralPath $account -Filter '*.archiplay-before-*').Count -ge 1) 'Original file not retained.'
            Assert-True ($launches.Contains((Join-Path $mod $profile.LaunchFile))) 'Official launcher not selected.'
        }
        Assert-True (@(Get-ChildItem -LiteralPath (Join-Path $env:LOCALAPPDATA 'ArchiPlay-Lite\Backups') -Filter "$($profile.Id)-before-restore-*.zip").Count -eq 1) 'Recovery ZIP missing.'
        Write-Host "PASS: $($profile.Name) session, safe restore, isolation and launcher."
    }
} finally {
    $env:USERPROFILE = $oldHome
    $env:LOCALAPPDATA = $oldLocal
    Remove-SessionWork $fixture
}
