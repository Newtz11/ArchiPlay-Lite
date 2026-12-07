Set-StrictMode -Version Latest
Add-Type -AssemblyName System.IO.Compression,System.IO.Compression.FileSystem

function Select-GameProfile {
    $profiles = @(Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'Profiles') -Filter '*.psd1' -File |
        Sort-Object @{Expression={ $_.BaseName -ne 'HollowKnight' }},Name | ForEach-Object { Import-PowerShellDataFile $_.FullName })
    for ($i=0; $i -lt $profiles.Count; $i++) { Write-Host "$($i+1). $($profiles[$i].Name)" }
    $choice = Read-Host 'Chon game (Enter de huy)'
    $number = 0
    if (![int]::TryParse($choice,[ref]$number) -or $number -lt 1 -or $number -gt $profiles.Count) { throw 'Da huy chon game.' }
    $profiles[$number-1]
}
function Assert-GameClosed($Profile) {
    if (Get-Process -Name $Profile.ProcessName -ErrorAction SilentlyContinue) {
        throw "Hay thoat $($Profile.Name) hoan toan truoc khi tiep tuc."
    }
}

function Enter-SaveLock($Profile) {
    $location = Join-Path $env:LOCALAPPDATA 'ArchiPlay-Lite'
    [void][IO.Directory]::CreateDirectory($location)
    try {
        [IO.File]::Open((Join-Path $location "$($Profile.Id).lock"), 'OpenOrCreate', 'ReadWrite', 'None')
    } catch [IO.IOException] {
        throw 'Khong the khoa save. Hay dong phien ArchiPlay Lite khac va thu lai.'
    }
}

function Get-SavePath($Profile) {
    Join-Path $env:USERPROFILE $Profile.SaveRelativePath
}

function Assert-RegularItem($Item) {
    if ($Item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Khong ho tro symlink/junction: $($Item.FullName)"
    }
}

function Get-SaveInventory([string]$Root) {
    $rootItem = Get-Item -LiteralPath $Root -Force
    Assert-RegularItem $rootItem
    $queue = [Collections.Generic.Queue[IO.DirectoryInfo]]::new()
    $queue.Enqueue($rootItem)
    $prefix = $rootItem.FullName.TrimEnd('\') + '\'
    while ($queue.Count) {
        foreach ($item in Get-ChildItem -LiteralPath ($queue.Dequeue().FullName) -Force) {
            Assert-RegularItem $item
            $relative = $item.FullName.Substring($prefix.Length).Replace('\','/')
            if ($item.PSIsContainer) {
                $queue.Enqueue($item)
                [pscustomobject]@{ Path=$relative; FullName=$item.FullName; Directory=$true; Bytes=0 }
            } else {
                [pscustomobject]@{ Path=$relative; FullName=$item.FullName; Directory=$false; Bytes=$item.Length }
            }
        }
    }
}

function Get-StreamHash($Stream) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { [BitConverter]::ToString($sha.ComputeHash($Stream)).Replace('-','') }
    finally { $sha.Dispose() }
}

function Assert-ZipReadable([string]$Path) {
    $tar = Join-Path $env:SystemRoot 'System32\tar.exe'
    if (!(Test-Path -LiteralPath $tar)) { throw 'Can tar.exe co san tren Windows 10/11 de kiem tra CRC cua ZIP.' }
    $proc = [Diagnostics.Process]::new()
    try {
        $proc.StartInfo.FileName = $tar
        $proc.StartInfo.Arguments = '-xOf "' + $Path + '"'
        $proc.StartInfo.UseShellExecute = $false
        $proc.StartInfo.CreateNoWindow = $true
        $proc.StartInfo.RedirectStandardOutput = $true
        $proc.StartInfo.RedirectStandardError = $true
        [void]$proc.Start()
        $errors = $proc.StandardError.ReadToEndAsync()
        $proc.StandardOutput.BaseStream.CopyTo([IO.Stream]::Null)
        $proc.WaitForExit()
        if ($proc.ExitCode -ne 0) { throw "ZIP loi CRC hoac khong doc duoc: $($errors.GetAwaiter().GetResult().Trim())" }
    } finally { $proc.Dispose() }
}

function Get-ZipLayout($Archive, [long]$MaxBytes = 2GB, [int]$MaxEntries = 20000) {
    $paths = [Collections.Generic.Dictionary[string,bool]]::new([StringComparer]::OrdinalIgnoreCase)
    $total = 0L
    if ($Archive.Entries.Count -gt $MaxEntries) { throw "ZIP qua $MaxEntries muc." }
    foreach ($entry in $Archive.Entries) {
        $name = $entry.FullName.Replace('\','/')
        $directory = $name.EndsWith('/')
        $relative = if ($directory) { $name.Substring(0,$name.Length-1) } else { $name }
        $unixType = ($entry.ExternalAttributes -shr 16) -band 0xF000
        if (!$relative -or ($entry.ExternalAttributes -band 0x400) -or $unixType -notin 0,0x4000,0x8000 -or ($directory -and $entry.Length -ne 0)) {
            throw "Muc ZIP khong phai file/thu muc thong thuong: $name"
        }
        foreach ($segment in $relative.Split('/')) {
            if (!$segment -or $segment -match '[<>:"|?*\x00-\x1f]|[. ]$|^(CON|PRN|AUX|NUL|COM[1-9¹²³]|LPT[1-9¹²³])(?:\.|$)') {
                throw "Duong dan ZIP khong an toan: $name"
            }
        }
        if ($paths.ContainsKey($relative)) { throw "Duong dan ZIP trung nhau: $name" }
        $paths.Add($relative,$directory)
        $total += $entry.Length
        if ($total -gt $MaxBytes) { throw "ZIP vuot gioi han $($MaxBytes / 1GB) GiB sau giai nen." }
        [pscustomobject]@{ Entry=$entry; Path=$relative; Directory=$directory }
    }
    foreach ($name in $paths.Keys) {
        $parent = $name
        while ($parent.Contains('/')) {
            $parent = $parent.Substring(0,$parent.LastIndexOf('/'))
            if ($paths.ContainsKey($parent) -and !$paths[$parent]) { throw "ZIP co file trung ten voi thu muc: $parent" }
        }
    }
}

function New-SaveZip($Profile,[string]$Source,[string]$Destination,[switch]$AllowNoSlot,[long]$MaxBytes=2GB,[int]$MaxEntries=20000) {
    Assert-GameClosed $Profile
    $Source = [IO.Path]::GetFullPath($Source).TrimEnd('\')
    $Destination = [IO.Path]::GetFullPath($Destination)
    if ([IO.Path]::GetExtension($Destination) -ne '.zip' -or $Destination.StartsWith($Source + '\',[StringComparison]::OrdinalIgnoreCase)) {
        throw 'Hay chon file ZIP nam ngoai thu muc save.'
    }
    if (Test-Path -LiteralPath $Destination) { throw "File da ton tai: $Destination" }
    $parent = [IO.Path]::GetDirectoryName($Destination)
    if (!(Test-Path -LiteralPath $parent -PathType Container)) { throw "Khong tim thay thu muc dich: $parent" }
    # Reject junctions in the output path so a ZIP cannot be staged inside the save.
    $ancestor = Get-Item -LiteralPath $parent -Force
    while ($null -ne $ancestor) { Assert-RegularItem $ancestor; $ancestor = $ancestor.Parent }
    $items = @(Get-SaveInventory $Source)
    if (!$AllowNoSlot -and !($items | Where-Object { !$_.Directory -and $_.Path -match $Profile.SaveMarker } | Select-Object -First 1)) {
        throw 'Khong tim thay save slot Hollow Knight trong thu muc nguon.'
    }
    $temporary = Join-Path $parent ('.archiplay-' + [guid]::NewGuid().ToString('N') + '.tmp')
    try {
        $archive = [IO.Compression.ZipFile]::Open($temporary,'Create')
        try {
            foreach ($item in $items) {
                if ($item.Directory) { [void]$archive.CreateEntry($item.Path + '/'); continue }
                [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive,$item.FullName,$item.Path,'Optimal')
            }
        } finally { $archive.Dispose() }
        $archive = [IO.Compression.ZipFile]::OpenRead($temporary)
        try {
            $layout = @(Get-ZipLayout $archive -MaxBytes $MaxBytes -MaxEntries $MaxEntries)
            $current = @(Get-SaveInventory $Source)
            if ($layout.Count -ne $current.Count) { throw 'Save thay doi trong khi backup.' }
            foreach ($item in $current) {
                $name = if ($item.Directory) { $item.Path + '/' } else { $item.Path }
                $entry = $archive.GetEntry($name)
                if ($null -eq $entry) { throw "Save thay doi trong khi backup: $name" }
                if (!$item.Directory) {
                    $stream = $entry.Open()
                    try {
                        if ((Get-StreamHash $stream) -ne (Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash) {
                            throw "SHA-256 khong khop: $name"
                        }
                    } finally { $stream.Dispose() }
                }
            }
            Assert-ZipReadable $temporary
        } finally { $archive.Dispose() }
        Assert-GameClosed $Profile
        $hash = (Get-FileHash -LiteralPath $temporary -Algorithm SHA256).Hash
        [IO.File]::Move($temporary,$Destination)
        [pscustomobject]@{ Path=$Destination; SHA256=$hash }
    } finally {
        if (Test-Path -LiteralPath $temporary -PathType Leaf) { [IO.File]::Delete($temporary) }
    }
}

function Restore-SaveZip($Profile,[string]$Zip,[string]$Save,[string]$BackupFolder,[long]$MaxBytes=2GB,[int]$MaxEntries=20000) {
    Assert-GameClosed $Profile
    $Zip = (Get-Item -LiteralPath $Zip -Force).FullName
    if ([IO.Path]::GetExtension($Zip) -ne '.zip') { throw 'Hay chon file .zip.' }
    $parent = [IO.Path]::GetDirectoryName($Save)
    $ancestor = [IO.DirectoryInfo]::new($parent)
    while ($null -ne $ancestor) {
        if ($ancestor.Exists) { Assert-RegularItem $ancestor }
        $ancestor = $ancestor.Parent
    }
    [void][IO.Directory]::CreateDirectory($parent)
    $id = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0,8)
    $staging = Join-Path $parent ".archiplay-stage-$id"
    $original = Join-Path $parent "$($Profile.SaveFolderName) - before ArchiPlay $id"
    $backup = $null
    $moved = $false
    try {
        $archive = [IO.Compression.ZipFile]::OpenRead($Zip)
        try {
            $layout = @(Get-ZipLayout $archive -MaxBytes $MaxBytes -MaxEntries $MaxEntries)
            $direct = $layout | Where-Object { !$_.Directory -and $_.Path -match $Profile.SaveMarker } | Select-Object -First 1
            $wrapper = $Profile.SaveFolderName + '/'
            if (!$direct) {
                $wrapped = $layout | Where-Object { !$_.Directory -and $_.Path.StartsWith($wrapper,[StringComparison]::OrdinalIgnoreCase) -and $_.Path.Substring($wrapper.Length) -match $Profile.SaveMarker } | Select-Object -First 1
                if (!$wrapped -or ($layout | Where-Object { $_.Path -ne $Profile.SaveFolderName -and !$_.Path.StartsWith($wrapper,[StringComparison]::OrdinalIgnoreCase) })) {
                    throw 'ZIP phai chua save slot o root hoac trong mot thu muc Hollow Knight.'
                }
            }
            Assert-ZipReadable $Zip
            [void][IO.Directory]::CreateDirectory($staging)
            foreach ($item in $layout) {
                $relative = $item.Path
                if (!$direct) {
                    if ($relative -eq $Profile.SaveFolderName) { continue }
                    $relative = $relative.Substring($wrapper.Length)
                }
                $destination = Join-Path $staging $relative.Replace('/','\')
                if ($item.Directory) { [void][IO.Directory]::CreateDirectory($destination); continue }
                [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($destination))
                [IO.Compression.ZipFileExtensions]::ExtractToFile($item.Entry,$destination,$false)
                if ((Get-Item -LiteralPath $destination).Length -ne $item.Entry.Length) { throw "Kich thuoc khong khop: $relative" }
            }
        } finally { $archive.Dispose() }
        Assert-GameClosed $Profile
        if (Test-Path -LiteralPath $Save) {
            [void][IO.Directory]::CreateDirectory($BackupFolder)
            $backupPath = Join-Path $BackupFolder "$($Profile.Id)-before-restore-$id.zip"
            # An empty save directory has no slot but must still be preserved.
            $backup = New-SaveZip $Profile $Save $backupPath -AllowNoSlot
            Assert-GameClosed $Profile
            [IO.Directory]::Move($Save,$original)
            $moved = $true
        }
        try { [IO.Directory]::Move($staging,$Save) }
        catch {
            if ($moved -and !(Test-Path -LiteralPath $Save)) { [IO.Directory]::Move($original,$Save) }
            throw "Restore chua hoan tat. Save goc o $Save hoac $original. $($_.Exception.Message)"
        }
        [pscustomobject]@{ Save=$Save; Backup=$backup; Original=if ($moved) { $original } }
    } finally {
        if ([IO.Directory]::Exists($staging)) {
            $resolved = [IO.Path]::GetFullPath($staging)
            if ([IO.Path]::GetDirectoryName($resolved) -eq [IO.Path]::GetFullPath($parent) -and [IO.Path]::GetFileName($resolved) -like '.archiplay-stage-*') {
                Remove-Item -LiteralPath $resolved -Recurse -Force
            }
        }
    }
}
