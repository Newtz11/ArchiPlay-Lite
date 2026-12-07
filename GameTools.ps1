function Find-GameInstall($Profile) {
    $roots = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $steamRoots = @(
        (Get-ItemPropertyValue 'HKCU:\Software\Valve\Steam' SteamPath -ErrorAction SilentlyContinue)
        (Get-ItemPropertyValue 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam' InstallPath -ErrorAction SilentlyContinue)
        "${env:ProgramFiles(x86)}\Steam"
        "$env:ProgramFiles\Steam"
    )
    if ($env:ARCHIPLAY_GAME_PATH) { [void]$roots.Add($env:ARCHIPLAY_GAME_PATH) }
    foreach ($steam in $steamRoots) {
        if (!$steam -or !(Test-Path -LiteralPath $steam -PathType Container)) { continue }
        [void]$roots.Add((Join-Path $steam "steamapps\common\$($Profile.InstallFolder)"))
        $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
        if (Test-Path -LiteralPath $vdf -PathType Leaf) {
            $data = Get-Content -LiteralPath $vdf -Raw
            if ($data) {
                foreach ($match in [regex]::Matches($data,'(?m)^\s*"(?:path|\d+)"\s+"([A-Za-z]:[^"]+)"')) {
                    $library = $match.Groups[1].Value.Replace('\\','\')
                    $common = Join-Path $library 'steamapps\common'
                    $manifest = Join-Path $library "steamapps\appmanifest_$($Profile.SteamAppId).acf"
                    if (Test-Path -LiteralPath $manifest -PathType Leaf) {
                        $name = [regex]::Match((Get-Content -LiteralPath $manifest -Raw),'(?m)^\s*"installdir"\s+"([^"]+)"').Groups[1].Value
                        if ($name -and [IO.Path]::GetFileName($name) -eq $name -and $name -notin '.','..') {
                            [void]$roots.Add((Join-Path $common $name))
                        }
                    }
                    [void]$roots.Add((Join-Path $common $Profile.InstallFolder))
                }
            }
        }
    }
    foreach ($drive in Get-PSDrive -PSProvider FileSystem) {
        foreach ($parent in 'Games','RevoltG','RevoltG\Games','RevoltPC\Games','SteamLibrary\steamapps\common','Steam\steamapps\common','') {
            $relative = if ($parent) { "$parent\$($Profile.InstallFolder)" } else { $Profile.InstallFolder }
            [void]$roots.Add((Join-Path $drive.Root $relative))
        }
    }
    foreach ($root in $roots) {
        if (Test-Path -LiteralPath (Join-Path $root "Game\$($Profile.Executable)") -PathType Leaf) {
            (Get-Item -LiteralPath (Join-Path $root 'Game')).FullName
            continue
        }
        if (Test-Path -LiteralPath (Join-Path $root $Profile.Executable) -PathType Leaf) {
            (Get-Item -LiteralPath $root).FullName
        }
    }
}

function Select-GameInstall($Profile,[string]$GamePath) {
    if (!$GamePath) {
        $locations = @(Find-GameInstall $Profile | Select-Object -Unique)
        for ($i=0; $i -lt $locations.Count; $i++) { Write-Host "$($i+1). $($locations[$i])" }
        if ($locations.Count) {
            $choice = Read-Host 'Chon so (Enter chon 1), hoac nhap duong dan khac'
            if (!$choice) { return $locations[0] }
            $number = 0
            if ([int]::TryParse($choice,[ref]$number) -and $number -ge 1 -and $number -le $locations.Count) { return $locations[$number-1] }
            $GamePath = $choice
        } else {
            $GamePath = Read-Host 'Nhap thu muc game (hoac duong dan EXE)'
        }
    }
    if (!$GamePath) { throw 'Chua chon thu muc game.' }
    $item = Get-Item -LiteralPath ($GamePath.Trim().Trim('"')) -ErrorAction Stop
    if (!$item.PSIsContainer -and $item.Name -eq $Profile.Executable) { $item = $item.Directory }
    if ($item.PSIsContainer -and (Test-Path -LiteralPath (Join-Path $item.FullName "Game\$($Profile.Executable)") -PathType Leaf)) {
        $item = Get-Item -LiteralPath (Join-Path $item.FullName 'Game')
    }
    if (!$item.PSIsContainer -or !(Test-Path -LiteralPath (Join-Path $item.FullName $Profile.Executable) -PathType Leaf)) {
        throw "Khong tim thay $($Profile.Executable) trong duong dan da chon."
    }
    $item.FullName
}

function Get-MissingMods($Profile,[string]$Install) {
    $managed = Join-Path $Install $Profile.ManagedFolder
    $api = Join-Path $managed 'MMHOOK_Assembly-CSharp.dll'
    if (!(Test-Path -LiteralPath $api -PathType Leaf)) { 'Modding API' }
    $mods = Join-Path $managed 'Mods'
    $active = @()
    if (Test-Path -LiteralPath $mods -PathType Container) {
        $active = @(Get-ChildItem -LiteralPath $mods -File -Filter '*.dll')
        foreach ($folder in Get-ChildItem -LiteralPath $mods -Directory) {
            if ($folder.Name -in 'Disabled','DisabledMods') { continue }
            $active += @(Get-ChildItem -LiteralPath $folder.FullName -File -Filter '*.dll')
        }
    }
    foreach ($mod in $Profile.ModAssemblies) {
        if ($mod.File -notin @($active | ForEach-Object Name)) { $mod.Name }
    }
}

function Get-Lumafly($Profile) {
    $cache = Join-Path $env:LOCALAPPDATA 'ArchiPlay-Lite\Lumafly'
    [void][IO.Directory]::CreateDirectory($cache)
    $repo = $Profile.LumaflyRepository
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $release = Invoke-RestMethod "https://api.github.com/repos/$repo/releases/latest" -UseBasicParsing -TimeoutSec 30
    $asset = @($release.assets | Where-Object name -eq 'Lumafly.exe')
    $expectedUrl = "https://github.com/$repo/releases/download/$($release.tag_name)/Lumafly.exe"
    if ($asset.Count -ne 1 -or $release.tag_name -notmatch '^v?[0-9][0-9.]*$' -or $asset[0].browser_download_url -ne $expectedUrl) {
        throw 'Khong nhan dien duoc Lumafly.exe tu GitHub Release chinh thuc.'
    }
    $version = Join-Path $cache $release.tag_name
    [void][IO.Directory]::CreateDirectory($version)
    $exe = Join-Path $version 'Lumafly.exe'
    $digest = if ($asset[0].PSObject.Properties['digest']) { $asset[0].digest }
    $receipt = Join-Path $version 'Lumafly.sha256'
    if (Test-Path -LiteralPath $exe -PathType Leaf) {
        $localHash = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
        if ($digest -match '^sha256:([a-f0-9]{64})$') {
            if ($localHash -eq $Matches[1]) { return $exe }
        } elseif ((Test-Path -LiteralPath $receipt -PathType Leaf) -and
            $localHash -eq (Get-Content -LiteralPath $receipt -Raw).Trim()) {
            return $exe
        }
    }
    $temp = Join-Path $version ('download-' + [guid]::NewGuid().ToString('N') + '.tmp')
    try {
        Write-Host "Dang tai Lumafly $($release.tag_name) tu GitHub chinh thuc..."
        Invoke-WebRequest $expectedUrl -UseBasicParsing -OutFile $temp -TimeoutSec 300
        if ((Get-Item -LiteralPath $temp).Length -ne $asset[0].size) { throw 'Kich thuoc Lumafly tai ve khong khop.' }
        $hash = (Get-FileHash -LiteralPath $temp -Algorithm SHA256).Hash
        if ($digest -match '^sha256:([a-f0-9]{64})$') {
            if ($hash -ne $Matches[1]) { throw 'SHA-256 Lumafly khong khop metadata GitHub.' }
        } else {
            Write-Host "GitHub Release khong cong bo digest. SHA-256 file vua tai: $hash"
        }
        if (Test-Path -LiteralPath $exe -PathType Leaf) {
            $previous = "$temp.previous"
            [IO.File]::Replace($temp,$exe,$previous)
            [IO.File]::Delete($previous)
        }
        else { [IO.File]::Move($temp,$exe) }
        [IO.File]::WriteAllText($receipt,$hash)
        $exe
    } finally {
        if (Test-Path -LiteralPath $temp -PathType Leaf) { [IO.File]::Delete($temp) }
    }
}

function Confirm-GameMods($Profile,[string]$Install) {
    $missing = @(Get-MissingMods $Profile $Install)
    if (!$missing.Count) {
        Write-Host 'Da tim thay Modding API, Archipelago va Archipelago Map Mod. Kiem tra dependency trong Lumafly neu mod khong nap.'
        return
    }
    Write-Host "Chua tim thay: $($missing -join ', ')"
    Write-Host "Huong dan: $($Profile.SetupGuide)"
    if ((Read-Host 'Tai va mo Lumafly de cai mod (nhap Y), hoac Enter de huy') -ne 'Y') { throw 'Da huy cai mod.' }
    $exe = Get-Lumafly $Profile
    Write-Host "Trong Lumafly, chon thu muc game: $Install"
    Write-Host 'Cai/bat Modding API, Archipelago va Archipelago Map Mod. Dong y de Lumafly cai dependencies.'
    Start-Process -FilePath $exe -WorkingDirectory ([IO.Path]::GetDirectoryName($exe))
    [void](Read-Host 'Sau khi xong, dong Lumafly va nhan Enter de kiem tra lai')
    Assert-GameClosed $Profile
    $missing = @(Get-MissingMods $Profile $Install)
    if ($missing.Count) { throw "Van thieu hoac chua bat: $($missing -join ', ')." }
}
