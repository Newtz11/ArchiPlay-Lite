@{
    Id = 'hollow-knight'
    Name = 'Hollow Knight'
    Executable = 'hollow_knight.exe'
    ProcessName = 'hollow_knight'
    SteamAppId = '367520'
    InstallFolder = 'Hollow Knight'
    SaveRelativePath = 'AppData\LocalLow\Team Cherry\Hollow Knight'
    SaveFolderName = 'Hollow Knight'
    SaveMarker = '^user[1-4]\.dat(?:\..+)?$'
    ManagedFolder = 'hollow_knight_Data\Managed'
    ModAssemblies = @(
        @{ Name = 'Archipelago'; File = 'Archipelago.HollowKnight.dll' }
        @{ Name = 'Archipelago Map Mod'; File = 'ArchipelagoMapMod.dll' }
    )
    LumaflyRepository = 'TheMulhima/Lumafly'
    SetupGuide = 'https://archipelago.gg/tutorial/Hollow%20Knight/setup_en'
}
