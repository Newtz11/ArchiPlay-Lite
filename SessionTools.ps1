# Session archives map relative files into explicit roots; no absolute paths are embedded.
function Assert-SessionClosed($Profile) {
    Assert-GameClosed $Profile
    if ($Profile.Id -eq 'minecraft') {
        $java = Get-CimInstance Win32_Process -Filter "Name='java.exe' OR Name='javaw.exe'" -ErrorAction Stop
        if ($java | Where-Object { !$_.CommandLine -or $_.CommandLine -match '(?i)minecraft|neoforge|net\.minecraftforge|bootstraplauncher|fabricmc|--world\s+Archipelago-' }) {
            throw 'Hay dung Minecraft Java/server bang lenh stop, dong Minecraft AP Client va thu lai.'
        }
    }
}

function Resolve-SessionPath([string]$Path,[switch]$AllowMissing) {
    if (!$Path) { throw 'Chua chon duong dan cho phien choi.' }
    $full = [IO.Path]::GetFullPath($Path.Trim().Trim('"')).TrimEnd('\')
    if ($full -notmatch '^[A-Za-z]:\\' -or $full.Substring(2).Contains(':')) {
        throw 'Can duong dan tuyet doi tren o dia cuc bo.'
    }
    if (!$AllowMissing -and !(Test-Path -LiteralPath $full)) { throw "Khong tim thay $full" }
    for ($check = $full; $check; $check = [IO.Path]::GetDirectoryName($check)) {
        if (Test-Path -LiteralPath $check) { Assert-RegularItem (Get-Item -LiteralPath $check -Force) }
    }
    $full
}

function Get-SessionRoots($Profile,[string]$SavePath,[string]$ModPath,[string]$SessionPath,[switch]$Restore) {
    $minecraft = $Profile.Id -eq 'minecraft'
    if (!$SavePath) {
        if (!$minecraft) {
            $defaultRoot = Get-SavePath $Profile
            if (Test-Path -LiteralPath $defaultRoot -PathType Container) {
                Assert-RegularItem (Get-Item -LiteralPath $defaultRoot -Force)
                $accounts = Get-ChildItem -LiteralPath $defaultRoot -Directory | Where-Object { !($_.Attributes -band [IO.FileAttributes]::ReparsePoint) }
                foreach ($account in $accounts) {
                    Get-ChildItem -LiteralPath $account.FullName -File |
                        Where-Object { $_.Name -match $Profile.SaveFilePattern } |
                        ForEach-Object { Write-Host $_.FullName }
                }
            }
        }
        $SavePath = Read-Host $(if ($minecraft) { 'Thu muc world cua dung seed (chua level.dat)' } else { 'Tep .sl2 cua dung seed/slot; khi restore nhap ten tep dich chinh xac' })
    }
    if (!$ModPath) { $ModPath = Read-Host $(if ($minecraft) { 'Thu muc chay NeoForge cua dung phien (chua mods)' } else { 'Thu muc goc cua bo Randomizer cho dung seed/slot' }) }
    if ($minecraft -and !$SessionPath) { $SessionPath = Read-Host 'Thu muc seed trong Minecraft AP Client (chua save.apmc), hoac APData rieng cua server thu cong' }
    if (!$minecraft -and $SessionPath) { throw 'SessionPath chi dung cho Minecraft.' }
    $save = Resolve-SessionPath $SavePath -AllowMissing:$Restore
    $saveRoots = @{
        'hollow-knight' = Join-Path $env:USERPROFILE 'AppData\LocalLow\Team Cherry\Hollow Knight'
        'elden-ring' = Join-Path $env:USERPROFILE 'AppData\Roaming\EldenRing'
        'dark-souls-iii' = Join-Path $env:USERPROFILE 'AppData\Roaming\DarkSoulsIII'
    }
    foreach ($id in $saveRoots.Keys) {
        if ($id -ne $Profile.Id -and ($save -eq $saveRoots[$id] -or $save.StartsWith($saveRoots[$id] + '\',[StringComparison]::OrdinalIgnoreCase))) {
            throw 'Duong dan save thuoc mot game khac.'
        }
    }
    if (!$minecraft -and $Profile.Id -eq 'dark-souls-iii' -and
        $save -match ('^'+[regex]::Escape($saveRoots['dark-souls-iii'])+'\\(?:[^\\]+\\)?DS30000\.sl2$')) {
        throw 'Tu choi save vanilla DS30000.sl2 trong thu muc tai khoan mac dinh. Chon save rieng cua seed.'
    }
    $mod = Resolve-SessionPath $ModPath
    if (!(Test-Path -LiteralPath $mod -PathType Container)) { throw 'ModPath phai la thu muc.' }
    if ($minecraft) {
        $instance = Resolve-SessionPath $SessionPath -AllowMissing:$Restore
        if ($save -eq $mod -or $save -eq $instance -or $mod -eq $instance -or
            $instance.StartsWith($save + '\',[StringComparison]::OrdinalIgnoreCase) -or
            $mod.StartsWith($save + '\',[StringComparison]::OrdinalIgnoreCase) -or
            $save.StartsWith($instance + '\',[StringComparison]::OrdinalIgnoreCase)) {
            throw 'World, thu muc runtime va thu muc APMC phai la cac vi tri rieng.'
        }
        if ((Test-Path -LiteralPath $save -PathType Leaf) -or (Test-Path -LiteralPath $instance -PathType Leaf)) { throw 'World va SessionPath phai la thu muc.' }
        if ((Split-Path $save -Leaf) -in 'config','defaultconfigs','mods','libraries','APData') { throw 'Hay chon thu muc world, thay vi thu muc runtime.' }
        if (!$Restore -and !(Test-Path -LiteralPath (Join-Path $save 'level.dat') -PathType Leaf)) { throw 'Thu muc world khong co level.dat.' }
        if (!(Test-Path -LiteralPath (Join-Path $mod $Profile.ModMarker) -PathType Container)) { throw 'Chua co thu muc mods cua server NeoForge.' }
        return @{ Save=$save; Mod=$mod; Instance=$instance; SaveName=(Split-Path $save -Leaf) }
    }
    $name = Split-Path $save -Leaf
    $saveFolder = Split-Path $save
    if ($name -notmatch $Profile.SaveFilePattern -or (Test-Path -LiteralPath $save -PathType Container)) { throw 'Hay chon tep .sl2 rieng cua phien Archipelago.' }
    if ($saveFolder -eq $mod -or $saveFolder.StartsWith($mod + '\',[StringComparison]::OrdinalIgnoreCase) -or $mod.StartsWith($saveFolder + '\',[StringComparison]::OrdinalIgnoreCase)) {
        throw 'Thu muc save va bo mod phai tach rieng.'
    }
    if (!(Test-Path -LiteralPath (Join-Path $mod $Profile.ModMarker) -PathType Leaf)) { throw "Chua tim thay bo mod chinh thuc tai $mod." }
    return @{ Save=$saveFolder; Mod=$mod; Instance=$null; SaveName=$name }
}

function Test-SessionFile($Profile,[string]$Area,[string]$Path,[string]$SaveName) {
    if ($Path -match '\.archiplay-(?:before|incoming|failed)-') { return $false }
    if ($Area -eq 'save') {
        if ($Profile.Id -eq 'minecraft') { return ($Path -notmatch '(?:^|/)session\.lock$') }
        return $Path -match ('^'+[regex]::Escape($SaveName)+'(?:\.(?:bak(?:\d+)?|backup|old))?$')
    }
    if ($Area -eq 'instance') {
        return ($Profile.Id -eq 'minecraft' -and $Path -match '^(?:[^/]+\.apmc|metadata\.json)$')
    }
    return ($Area -eq 'seed' -and $Path -match $Profile.SeedPattern -and
        $Path -notmatch '(?i)(?:^|/)(?:logs?|spoiler_logs|crash-reports|\.git)/|\.(?:exe|dll|jar|msi|bat|cmd|ps1|psm1|vbs|js|hta|lnk|zip|7z|pdb|log)$')
}

function Copy-SessionData([string]$Source,[string]$Destination) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Destination))
    [IO.File]::Copy($Source,$Destination,$false)
    if ((Get-FileHash -LiteralPath $Source).Hash -ne (Get-FileHash -LiteralPath $Destination).Hash) { throw "Du lieu thay doi khi sao chep: $Source" }
    switch ([IO.Path]::GetFileName($Source)) {
        'apconfig.json' {
            $config = Get-Content -LiteralPath $Destination -Raw | ConvertFrom-Json
            if (!$config -or $config -is [array]) { throw 'apconfig.json khong hop le.' }
            foreach ($property in @($config.PSObject.Properties | Where-Object Name -Match 'password|passphrase|secret|token')) {
                $property.Value = $null
            }
            [IO.File]::WriteAllText($Destination,($config | ConvertTo-Json -Depth 50))
        }
        'server.properties' {
            $clean = [IO.File]::ReadAllText($Destination) -replace '(?im)^(\s*rcon\.password\s*[:=]).*','$1'
            [IO.File]::WriteAllText($Destination,$clean)
        }
    }
}

function Get-SessionItems($Profile,$Roots,[string]$Area) {
    $root = switch ($Area) {
        'save' { $Roots.Save }
        'seed' { $Roots.Mod }
        'instance' { $Roots.Instance }
    }
    if (!(Test-Path -LiteralPath $root -PathType Container)) { return }
    if ($Area -eq 'save' -and $Profile.Id -eq 'minecraft') {
        Get-SaveInventory $root | Where-Object { Test-SessionFile $Profile $Area $_.Path $Roots.SaveName }
        return
    }
    foreach ($item in Get-ChildItem -LiteralPath $root -Force) {
        if ($item.PSIsContainer -and $Area -eq 'seed' -and ($item.Name + '/') -match $Profile.SeedPattern) {
            Assert-RegularItem $item
            foreach ($child in Get-SaveInventory $item.FullName) {
                $relative = "$($item.Name)/$($child.Path)"
                if (!$child.Directory -and (Test-SessionFile $Profile $Area $relative $Roots.SaveName)) {
                    [pscustomobject]@{ Path=$relative; FullName=$child.FullName; Directory=$false }
                }
            }
        } elseif (!$item.PSIsContainer -and (Test-SessionFile $Profile $Area $item.Name $Roots.SaveName)) {
            Assert-RegularItem $item
            [pscustomobject]@{ Path=$item.Name; FullName=$item.FullName; Directory=$false }
        }
    }
}

function New-SessionBundle($Profile,$Roots,[string]$OutputPath) {
    Assert-SessionClosed $Profile
    $OutputPath = [IO.Path]::GetFullPath($OutputPath)
    foreach ($root in $Roots.Save,$Roots.Mod,$Roots.Instance) {
        if ($root -and ($OutputPath -eq $root -or $OutputPath.StartsWith($root + '\',[StringComparison]::OrdinalIgnoreCase))) {
            throw 'Hay luu ZIP ngoai save, mod va thu muc APMC.'
        }
    }
    $marker = "archiplay-$($Profile.Id).json"
    $work = New-SessionWork
    try {
        $saveFiles = @(Get-SessionItems $Profile $Roots 'save')
        if ($Profile.Id -eq 'minecraft') {
            if (!($saveFiles | Where-Object { !$_.Directory -and $_.Path -eq 'level.dat' })) { throw 'Thieu level.dat.' }
        } elseif (!($saveFiles | Where-Object Path -eq $Roots.SaveName)) { throw 'Thieu tep save .sl2 da chon.' }
        $instanceFiles = @()
        if ($Profile.Id -eq 'minecraft') {
            $instanceFiles = @(Get-SessionItems $Profile $Roots 'instance')
            if (@($instanceFiles | Where-Object Path -Like '*.apmc').Count -ne 1) { throw 'Can dung mot tep .apmc cua seed/slot trong SessionPath.' }
        }
        $groups = @{ save=$saveFiles; seed=@(Get-SessionItems $Profile $Roots 'seed'); instance=$instanceFiles }
        foreach ($area in $groups.Keys) {
            foreach ($item in $groups[$area]) {
                $destination = Join-Path (Join-Path $work $area) $item.Path.Replace('/','\')
                if ($item.Directory) { [void][IO.Directory]::CreateDirectory($destination) }
                else { Copy-SessionData $item.FullName $destination }
            }
        }
        Write-SessionMarker $Profile $Roots $work
        Assert-SessionClosed $Profile
        Write-SessionZip $Profile $work $OutputPath
    } finally { Remove-SessionWork $work }
}

function New-SessionWork {
    $path = Join-Path ([IO.Path]::GetTempPath()) ('archiplay-session-' + [guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($path)
    $path
}

function Remove-SessionWork([string]$Path) {
    $resolved = [IO.Path]::GetFullPath($Path)
    if ([IO.Path]::GetDirectoryName($resolved).TrimEnd('\') -ne [IO.Path]::GetTempPath().TrimEnd('\') -or [IO.Path]::GetFileName($resolved) -notmatch '^archiplay-session-[0-9a-f]{32}$') {
        throw "Duong dan don dep khong hop le: $resolved"
    }
    Remove-Item -LiteralPath $resolved -Recurse -Force
}

function Write-SessionMarker($Profile,$Roots,[string]$Folder) {
    [IO.File]::WriteAllText((Join-Path $Folder "archiplay-$($Profile.Id).json"),
        (@{ version=1; game=$Profile.Id; save=$Roots.SaveName } | ConvertTo-Json -Compress))
}

function Write-SessionZip($Profile,[string]$Folder,[string]$Zip) {
    $zipProfile = $Profile.Clone()
    $zipProfile.SaveMarker = '^archiplay-'+[regex]::Escape($Profile.Id)+'\.json$'
    New-SaveZip $zipProfile $Folder $Zip -MaxBytes 8GB -MaxEntries 100000
}

function Restore-SessionBundle($Profile,$Roots,[string]$Zip,[string]$BackupFolder) {
    Assert-SessionClosed $Profile
    $work = New-SessionWork
    try {
        $bundle = Join-Path $work 'bundle'
        $zipProfile = $Profile.Clone()
        $zipProfile.SaveMarker = '^archiplay-'+[regex]::Escape($Profile.Id)+'\.json$'
        Restore-SaveZip $zipProfile $Zip $bundle $BackupFolder -MaxBytes 8GB -MaxEntries 100000 | Out-Null
        $marker = "archiplay-$($Profile.Id).json"
        $manifest = Get-Content -LiteralPath (Join-Path $bundle $marker) -Raw | ConvertFrom-Json
        if ($manifest.version -ne 1 -or $manifest.game -ne $Profile.Id -or $manifest.save -cne $Roots.SaveName) {
            throw 'ZIP khong khop game hoac ten save/world da chon.'
        }
        $minecraft = $Profile.Id -eq 'minecraft'
        $archiveFiles = @(Get-SaveInventory $bundle | Where-Object { !$_.Directory -and $_.Path -ne $marker })
        foreach ($item in $archiveFiles) {
            $parts = $item.Path.Split('/',2)
            if ($parts.Count -ne 2 -or !(Test-SessionFile $Profile $parts[0] $parts[1] $Roots.SaveName)) { throw "Tep khong thuoc phien da chon: $($item.Path)" }
        }
        $requiredSave = if ($minecraft) { 'save/level.dat' } else { "save/$($Roots.SaveName)" }
        if ($requiredSave -notin @($archiveFiles | ForEach-Object Path)) { throw 'ZIP thieu tep save chinh.' }
        if ($minecraft -and @($archiveFiles | Where-Object Path -Like 'instance/*.apmc').Count -ne 1) { throw 'ZIP phai co dung mot .apmc.' }

        $undo = Join-Path $work 'undo'
        [void][IO.Directory]::CreateDirectory($undo)
        $destinations = @{ save=$Roots.Save; seed=$Roots.Mod; instance=$Roots.Instance }
        $seenDestinations = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $changes = foreach ($item in $archiveFiles) {
            $parts = $item.Path.Split('/',2)
            if ($minecraft -and $parts[0] -eq 'save') { continue }
            $dest = Resolve-SessionPath (Join-Path $destinations[$parts[0]] $parts[1].Replace('/','\')) -AllowMissing
            if (!$seenDestinations.Add($dest)) { throw "Hai muc ZIP cung den mot tep: $dest" }
            if (Test-Path -LiteralPath $dest -PathType Container) { throw "Tep ZIP trung voi thu muc: $dest" }
            if (Test-Path -LiteralPath $dest -PathType Leaf) {
                $original = Join-Path $undo $item.Path.Replace('/','\')
                Copy-SessionData $dest $original
            }
            [pscustomobject]@{ Source=$item.FullName; Destination=$dest }
        }
        if ($minecraft -and (Test-Path -LiteralPath $Roots.Save -PathType Container)) {
            foreach ($item in Get-SaveInventory $Roots.Save) {
                $original = Join-Path (Join-Path $undo 'save') $item.Path.Replace('/','\')
                if ($item.Directory) { [void][IO.Directory]::CreateDirectory($original) }
                else { Copy-SessionData $item.FullName $original }
            }
        }
        Write-SessionMarker $Profile $Roots $undo
        [void][IO.Directory]::CreateDirectory($BackupFolder)
        $id = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0,8)
        $backup = Write-SessionZip $Profile $undo (Join-Path $BackupFolder "$($Profile.Id)-before-restore-$id.zip")
        Write-Host "ZIP du phong truoc restore: $($backup.Path)"
        Assert-SessionClosed $Profile
        $worldOriginal = $null
        $installed = [Collections.Generic.List[object]]::new()
        try {
            foreach ($change in $changes) {
                [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($change.Destination))
                $temp = $change.Destination + ".archiplay-incoming-$id"
                $previous = $null
                try {
                    Copy-SessionData $change.Source $temp
                    if (Test-Path -LiteralPath $change.Destination -PathType Leaf) {
                        $previous = $change.Destination + ".archiplay-before-$id"
                        [IO.File]::Replace($temp,$change.Destination,$previous)
                    } else {
                        [IO.File]::Move($temp,$change.Destination)
                    }
                    $installed.Add(@{ Path=$change.Destination; Previous=$previous })
                } finally { if (Test-Path -LiteralPath $temp -PathType Leaf) { [IO.File]::Delete($temp) } }
            }
            if ($minecraft) {
                $destParent = [IO.Path]::GetDirectoryName($Roots.Save)
                [void][IO.Directory]::CreateDirectory($destParent)
                $nearWorld = Join-Path $destParent ".archiplay-world-$id"
                [void][IO.Directory]::CreateDirectory($nearWorld)
                try {
                    foreach ($item in Get-SaveInventory (Join-Path $bundle 'save')) {
                        $destination = Join-Path $nearWorld $item.Path.Replace('/','\')
                        if ($item.Directory) { [void][IO.Directory]::CreateDirectory($destination) }
                        else { Copy-SessionData $item.FullName $destination }
                    }
                    Assert-SessionClosed $Profile
                    if (Test-Path -LiteralPath $Roots.Save -PathType Container) {
                        $worldOriginal = $Roots.Save + " - before ArchiPlay $id"
                        [IO.Directory]::Move($Roots.Save,$worldOriginal)
                    }
                    [IO.Directory]::Move($nearWorld,$Roots.Save)
                } catch {
                    if ($worldOriginal -and [IO.Directory]::Exists($worldOriginal) -and ![IO.Directory]::Exists($Roots.Save)) {
                        [IO.Directory]::Move($worldOriginal,$Roots.Save)
                    }
                    throw
                } finally {
                    if ([IO.Directory]::Exists($nearWorld) -and [IO.Path]::GetDirectoryName($nearWorld) -eq $destParent -and [IO.Path]::GetFileName($nearWorld) -eq ".archiplay-world-$id") {
                        Remove-Item -LiteralPath $nearWorld -Recurse -Force
                    }
                }
            }
        } catch {
            for ($i=$installed.Count-1; $i -ge 0; $i--) {
                $entry = $installed[$i]
                if ($entry.Previous) {
                    try { [IO.File]::Replace($entry.Previous,$entry.Path,($entry.Path + ".archiplay-failed-$id")) }
                    catch { Write-Warning "Ban goc nam tai $($entry.Previous)." }
                } else {
                    [IO.File]::Delete($entry.Path)
                }
            }
            throw
        }
        [pscustomobject]@{ Backup=$backup; WorldOriginal=$worldOriginal; Previous=@($installed | ForEach-Object { $_.Previous } | Where-Object { $_ }) }
    } finally { Remove-SessionWork $work }
}


function Confirm-SessionMod($Profile,[string]$ModPath) {
    if (!$ModPath) {
        Write-Host "Huong dan: $($Profile.SetupGuide)"
        Write-Host "Ban phat hanh chinh thuc: $($Profile.Releases)"
        if ($Profile.Id -eq 'minecraft') {
            Write-Host 'Dung Install APWorld va Minecraft Client trong Archipelago Launcher. Mo APMC cua dung slot de cong cu cai Java, NeoForge va mod.'
        } else {
            Write-Host 'Giai nen bo mod chinh thuc vao mot thu muc rieng cho seed/slot va chay trinh cai dat/randomizer cua goi.'
        }
        $ModPath = Read-Host 'Nhap thu muc mod/runtime da cai, hoac Enter de huy'
    }
    $root = Resolve-SessionPath $ModPath
    $marker = Join-Path $root $Profile.ModMarker
    if (!(Test-Path -LiteralPath $marker)) {
        throw "Thieu thanh phan $marker. Cai thu cong theo huong dan: $($Profile.SetupGuide)"
    }
    $root
}

function Get-SessionLauncher($Profile,[string]$ModPath,[string]$LauncherPath) {
    if ($Profile.Id -eq 'minecraft') {
        if (!$LauncherPath) { return }
        $file = Resolve-SessionPath $LauncherPath
        if ((Split-Path $file -Leaf) -ne 'ArchipelagoLauncher.exe' -or !(Test-Path -LiteralPath $file -PathType Leaf)) {
            throw 'Chon ArchipelagoLauncher.exe da cai tu nguon chinh thuc.'
        }
        return $file
    }
    $file = Resolve-SessionPath (Join-Path $ModPath $Profile.LaunchFile)
    if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Thieu launcher chinh thuc: $file" }
    $file
}

function Start-SessionGame($Profile,[string]$Launcher) {
    Assert-SessionClosed $Profile
    if ($Launcher) { Start-Process -FilePath $Launcher -WorkingDirectory (Split-Path $Launcher) }
    if ($Profile.Id -eq 'minecraft') {
        Write-Host 'Trong Archipelago Launcher, mo Minecraft Client va chon world/APMC cua dung seed. Sau khi server san sang, mo Minecraft Java va ket noi.'
    }
    if ($Profile.Id -eq 'elden-ring') { Write-Host 'Trong Randomizer, kiem tra dung seed/slot roi chon Launch Elden Ring.' }
}
