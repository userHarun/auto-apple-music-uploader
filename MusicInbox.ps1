param(
    [switch]$Setup,
    [switch]$Once,
    [string]$DataDir = (Join-Path $env:LOCALAPPDATA 'MusicInboxBridge')
)
$ErrorActionPreference = 'Stop'
$configPath = Join-Path $DataDir 'settings.xml'
$worker = Join-Path $DataDir 'MusicInbox.ps1'
$iconPath = Join-Path $DataDir 'Uploader.ico'
$powerShellExe = Join-Path $PSHOME 'powershell.exe'

function Select-Folder($label, $suggestion) {
    $answer = Read-Host "$label (press Enter for $suggestion)"
    if (!$answer) { $answer = $suggestion }
    $folder = Get-Item -LiteralPath ($answer.Trim('"'))
    if (!$folder.PSIsContainer) { throw "Expected a folder: $answer" }
    return $folder.FullName
}

if ($Setup) {
    $previous = if (Test-Path -LiteralPath $configPath) { Import-Clixml -LiteralPath $configPath }
    $inboxDefault = if ($previous.Inbox) { $previous.Inbox } else { Join-Path $env:USERPROFILE 'iCloudDrive\Music Inbox' }
    $destinationDefault = if ($previous.Destination) { $previous.Destination } else {
        Join-Path ([Environment]::GetFolderPath('MyMusic')) 'iTunes\iTunes Media\Automatically Add to Apple Music'
    }
    $inbox = Select-Folder 'Folder where you save audio files' $inboxDefault
    $destination = Select-Folder 'Apple Music auto-add folder' $destinationDefault
    if ($inbox -eq $destination) { throw 'Choose two different folders.' }
    $ffmpeg = Get-Command ffmpeg.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $ffmpegPath = if ($ffmpeg) { $ffmpeg.Source } else { $previous.FFmpeg }
    if (!$ffmpegPath -or ![IO.File]::Exists($ffmpegPath)) {
        throw 'Install FFmpeg and add its bin folder to PATH, then run Setup again.'
    }
    [IO.Directory]::CreateDirectory($DataDir) | Out-Null
    if ($PSCommandPath -ne $worker) { Copy-Item -LiteralPath $PSCommandPath -Destination $worker -Force }
    $sourceIcon = Join-Path $PSScriptRoot 'Uploader.ico'
    if ($sourceIcon -ne $iconPath) { Copy-Item -LiteralPath $sourceIcon -Destination $iconPath -Force }
    @{Inbox=$inbox; Destination=$destination; FFmpeg=$ffmpegPath} | Export-Clixml -LiteralPath $configPath
    $link = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path ([Environment]::GetFolderPath('Startup')) 'Music Inbox Bridge.lnk'))
    $link.TargetPath = $powerShellExe
    $link.Arguments = '-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File "' + $worker + '"'
    $link.IconLocation = "$iconPath,0"
    $link.Save()
    try {
        $probe = [IO.File]::Open((Join-Path $DataDir 'worker.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
        $probe.Dispose()
        Start-Process -FilePath $powerShellExe -ArgumentList $link.Arguments -WindowStyle Hidden
        Write-Host 'Installed. Look for the music note by the Windows clock.'
    } catch [IO.IOException] {
        Write-Host 'Updated. Sign out of Windows and back in to start the new version.'
    }
    return
}

$scanLoop = {
    param($DataDir, $Once, $state)
    $ErrorActionPreference = 'Stop'
    $configPath = Join-Path $DataDir 'settings.xml'
    $history = [IO.Directory]::CreateDirectory((Join-Path $DataDir 'history')).FullName
    $logPath = Join-Path $DataDir 'activity.log'
    $indexPath = Join-Path $DataDir 'audio-index.xml'
    $audioExtensions = @('.mp3', '.m4a', '.wav', '.aac', '.aif', '.aiff', '.aifc', '.alac', '.flac', '.ogg', '.opus', '.wma')
    function Log($message) {
        if ([IO.File]::Exists($logPath) -and (Get-Item -LiteralPath $logPath).Length -gt 1MB) {
            Copy-Item -LiteralPath $logPath -Destination "$logPath.old" -Force
            [IO.File]::WriteAllText($logPath,'')
        }
        Add-Content -LiteralPath $logPath -Value "$(Get-Date -Format s) $message"
    }
    $cache = @{}
    $audioIndex = @{}
    if ([IO.File]::Exists($indexPath)) {
        try { $audioIndex = Import-Clixml -LiteralPath $indexPath } catch { Log 'Rebuilding the audio index.' }
    }
    $scan = @{ Library = $null; IndexChanged = $false }

    function Get-FileStamp($file) {
        return "$($file.Length)/$($file.LastWriteTimeUtc.Ticks)/$($file.CreationTimeUtc.Ticks)"
    }

    function Get-AudioFingerprint($ffmpeg, $path) {
        # Use a binary pipe so PowerShell never decodes the WAV data as text.
        $start = [Diagnostics.ProcessStartInfo]::new()
        # The metadata-free WAV header includes the sample rate and channel layout.
        $start.FileName = $ffmpeg
        $start.Arguments = '-hide_banner -nostdin -loglevel error -protocol_whitelist file,pipe -i "' +
            $path + '" -map 0:a:0 -map_metadata -1 -map_chapters -1 -bitexact -c:a pcm_s32le -f wav pipe:1'
        $start.UseShellExecute = $false
        $start.CreateNoWindow = $true
        $start.RedirectStandardError = $true
        $start.RedirectStandardOutput = $true
        $process = [Diagnostics.Process]::Start($start)
        try {
            $errors = $process.StandardError.ReadToEndAsync()
            $digest = (Get-FileHash -InputStream $process.StandardOutput.BaseStream -Algorithm SHA256).Hash
            $process.WaitForExit()
            if ($process.ExitCode -ne 0) { throw "FFmpeg could not read the audio: $($errors.GetAwaiter().GetResult().Trim())" }
            return $digest
        } finally { $process.Dispose() }
    }

    function Find-LibraryMatch($config, $audioHash) {
        if ($null -eq $scan.Library) {
            $media = Join-Path (Split-Path $config.Destination -Parent) 'Music'
            $scan.Library = @(
                if ([IO.Directory]::Exists($media)) { Get-ChildItem -LiteralPath $media -File -Recurse }
                Get-ChildItem -LiteralPath $config.Destination -File
            ) | Where-Object { $_.Extension -in $audioExtensions }
            if (!$scan.Library) { $scan.Library = @() }
            $present = @{}
            foreach ($file in $scan.Library) { $present[$file.FullName] = $true }
            foreach ($path in @($audioIndex.Keys)) {
                if (!$present.ContainsKey($path)) {
                    $audioIndex.Remove($path)
                    $scan.IndexChanged = $true
                }
            }
        }
        foreach ($file in $scan.Library) {
            $stamp = Get-FileStamp $file
            $entry = $audioIndex[$file.FullName]
            if (!$entry -or $entry.Stamp -ne $stamp) {
                try {
                    $entry = @{ Stamp = $stamp; AudioHash = (Get-AudioFingerprint $config.FFmpeg $file.FullName) }
                } catch {
                    if ([IO.File]::Exists($file.FullName)) { Log "Could not compare library file $($file.Name): $_" }
                    continue
                }
                $audioIndex[$file.FullName] = $entry
                $scan.IndexChanged = $true
            }
            if ($entry.AudioHash -eq $audioHash) { return $true }
            if ($state.Stop) { throw 'Scan interrupted.' }
        }
        return $false
    }

    function Submit($song, $config) {
        $stamp = Get-FileStamp $song
        if ($cache[$song.FullName] -eq $stamp) { return }
        if (!$song.Length -or $song.LastWriteTimeUtc -gt [DateTime]::UtcNow.AddSeconds(-5)) { return }
        $stream = [IO.File]::Open($song.FullName,'Open','Read','Read')
        try {
            $hash = (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash
            $receipt = Join-Path $history $hash
            $parent = Split-Path $config.Destination -Parent
            $stageDir = Join-Path $parent '.MusicInboxBridge-staging'
            $stage = Join-Path $stageDir "$hash.part"
            $recorded = [IO.File]::Exists($receipt)
            if ($recorded -and ![IO.File]::Exists($stage)) {
                $cache[$song.FullName] = $stamp
                return
            }
            $audioHash = Get-AudioFingerprint $config.FFmpeg $song.FullName
            $audioReceipt = Join-Path $history "audio-$audioHash"
            $previousSource = if ([IO.File]::Exists($audioReceipt)) { [IO.File]::ReadAllText($audioReceipt) }
            if (($previousSource -and $previousSource -ne $hash) -or (Find-LibraryMatch $config $audioHash)) {
                if ([IO.File]::Exists($stage)) { [IO.File]::Delete($stage) }
                $cache[$song.FullName] = $stamp
                Log "Skipped duplicate audio: $($song.Name)"
                return
            }

            if (!$recorded) {
                [IO.Directory]::CreateDirectory($stageDir) | Out-Null
                $stream.Position = 0
                $copy = [IO.File]::Create($stage)
                try { $stream.CopyTo($copy); $copy.Flush($true) } finally { $copy.Dispose() }
                # A completed stage remains available to retry after a restart.
                [IO.File]::WriteAllText($receipt,'')
            }
            $target = Join-Path $config.Destination $song.Name
            if ([IO.File]::Exists($target)) {
                try { $targetHash = Get-AudioFingerprint $config.FFmpeg $target } catch {
                    if ([IO.File]::Exists($target)) { throw }
                }
                if ($targetHash -eq $audioHash) {
                    [IO.File]::Delete($stage)
                    $cache[$song.FullName] = $stamp
                    Log "Skipped duplicate audio: $($song.Name)"
                    return
                }
                $target = Join-Path $config.Destination "$($song.BaseName) ($hash)$($song.Extension)"
            }
            [IO.File]::WriteAllText($audioReceipt,$hash)
            [IO.File]::Move($stage,$target)
            $state.LastSong = $song.Name
            Log "Sent to Apple Music: $($song.Name)"
            $cache[$song.FullName] = $stamp
        } finally { $stream.Dispose() }
    }
    do {
        $state.Status = 'Checking for audio files'
        $status = 'Running'
        try {
            $config = Import-Clixml -LiteralPath $configPath
            $state.Inbox = $config.Inbox
            if (!(Test-Path -LiteralPath $config.Destination -PathType Container)) { throw 'Apple Music folder unavailable' }
            if (!$config.FFmpeg -or ![IO.File]::Exists($config.FFmpeg)) {
                $config.FFmpeg = (Get-Command ffmpeg.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
                if (!$config.FFmpeg) { throw 'FFmpeg was not found. Add its bin folder to PATH and restart the bridge.' }
            }
            $scan.Library = $null
            $songs = Get-ChildItem -LiteralPath $config.Inbox -File | Where-Object { $_.Extension -in $audioExtensions }
            foreach ($song in $songs) {
                if ($state.Stop) { break }
                try { Submit $song $config } catch {
                    $status = 'Waiting to retry a file'
                    Log "Retry $($song.Name): $_"
                }
            }
            if ($scan.IndexChanged) {
                $audioIndex | Export-Clixml -LiteralPath $indexPath
                $scan.IndexChanged = $false
            }
        } catch {
            $status = 'Check activity log'
            Log "Scan failed: $_"
        }
        $state.LastCheck = Get-Date -Format 'h:mm:ss tt'
        $state.Status = $status
        if (!$Once -and !$state.Stop) { [void]$state.Wake.WaitOne(60000) }
    } while (!$Once -and !$state.Stop)
}

$lock = [IO.File]::Open((Join-Path $DataDir 'worker.lock'), 'OpenOrCreate','ReadWrite','None')
try {
    $state = [hashtable]::Synchronized(@{
        Status = 'Starting'
        LastCheck = 'Waiting for first scan'
        LastSong = 'None this session'
        Inbox = ''
        Stop = $false
    })
    if ($Once) {
        & $scanLoop $DataDir $Once $state
        return
    }

    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $name = 'Auto Apple Music Uploader'
    $logPath = Join-Path $DataDir 'activity.log'
    $state.Wake = [Threading.AutoResetEvent]::new($false)
    $background = [PowerShell]::Create()
    $app = [Windows.Forms.ApplicationContext]::new()
    $menu = [Windows.Forms.ContextMenuStrip]::new()
    $tray = [Windows.Forms.NotifyIcon]::new()
    try {
        $icon = [Drawing.Icon]::new((Join-Path $PSScriptRoot 'Uploader.ico'))
        $tray.Icon = $icon
        $tray.Text = "$name - Starting"
        $tray.ContextMenuStrip = $menu
        $statusItem = $menu.Items.Add('Starting')
        $checkItem = $menu.Items.Add('Last checked: Waiting for first scan')
        $songItem = $menu.Items.Add('Last sent: None this session')
        foreach ($item in @($statusItem, $checkItem, $songItem)) { $item.Enabled = $false }
        [void]$menu.Items.Add([Windows.Forms.ToolStripSeparator]::new())
        $scanItem = $menu.Items.Add('Scan now')
        $scanItem.add_Click({ [void]$state.Wake.Set() })
        $inboxItem = $menu.Items.Add('Open inbox folder')
        $inboxItem.add_Click({ Start-Process -FilePath explorer.exe -ArgumentList ('"' + $state.Inbox + '"') })
        $logItem = $menu.Items.Add('Open activity log')
        $logItem.add_Click({ Start-Process -FilePath notepad.exe -ArgumentList ('"' + $logPath + '"') })
        [void]$menu.Items.Add([Windows.Forms.ToolStripSeparator]::new())
        $quitItem = $menu.Items.Add('Quit until next sign-in')
        $quitItem.add_Click({ $app.ExitThread() })
        $menu.add_Opening({
            $checkItem.Text = "Last checked: $($state.LastCheck)"
            $songItem.Text = "Last sent: $($state.LastSong)"
            $scanItem.Enabled = !$task.IsCompleted
            $inboxItem.Enabled = [IO.Directory]::Exists($state.Inbox)
            $logItem.Enabled = [IO.File]::Exists($logPath)
        })
        $timer = [Windows.Forms.Timer]::new()
        $timer.Interval = 1000
        $timer.add_Tick({
            $status = if ($task.IsCompleted) { 'Stopped' } else { $state.Status }
            $statusItem.Text = $status
            $tray.Text = "$name - $status"
        })
        $task = $background.AddScript($scanLoop.ToString()).AddArgument($DataDir).AddArgument($false).AddArgument($state).BeginInvoke()
        $tray.Visible = $true
        $timer.Start()
        [Windows.Forms.Application]::Run($app)
    } finally {
        if ($timer) { $timer.Dispose() }
        $tray.Dispose()
        $menu.Dispose()
        $app.Dispose()
        if ($icon) { $icon.Dispose() }
        $state.Stop = $true
        [void]$state.Wake.Set()
        if ($task -and !$task.AsyncWaitHandle.WaitOne(1000)) { $background.Stop() }
        $background.Dispose()
        $state.Wake.Dispose()
    }
} finally { $lock.Dispose() }
