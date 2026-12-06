param(
    [switch]$Setup,
    [switch]$Once,
    [switch]$ShowStatus,
    [string]$DataDir = (Join-Path $env:LOCALAPPDATA 'MusicInboxBridge')
)
$ErrorActionPreference = 'Stop'
$configPath = Join-Path $DataDir 'settings.xml'
$worker = Join-Path $DataDir 'MusicInbox.ps1'
$iconPath = Join-Path $DataDir 'Uploader.ico'
$powerShellExe = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
$workerArgs = '-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File "' + $worker + '" -DataDir "' + $DataDir + '"'
$lockPath = Join-Path $DataDir 'worker.lock'
$statusRequest = Join-Path $DataDir 'show-status'
$appName = 'Auto Apple Music Uploader'

function Get-SettingsDefaults($previous, $profilePath, $musicPath) {
    $icloud = @('iCloudDrive', 'iCloud Drive') | ForEach-Object { Join-Path $profilePath $_ } |
        Where-Object { [IO.Directory]::Exists($_) } | Select-Object -First 1
    $defaultInbox = if ($icloud) { Join-Path $icloud 'Music Inbox' }
    $destination = if ($previous.Destination) { $previous.Destination } else {
        @('Apple Music\Automatically Add to Apple Music',
          'Apple Music\Media\Automatically Add to Apple Music',
          'iTunes\iTunes Media\Automatically Add to Apple Music') |
            ForEach-Object { Join-Path $musicPath $_ } |
            Where-Object { [IO.Directory]::Exists($_) } | Select-Object -First 1
    }
    $ffmpeg = if ($previous -and $previous.ContainsKey('FFmpeg')) {
        if ($previous.FFmpeg -and [IO.File]::Exists($previous.FFmpeg)) { $previous.FFmpeg }
    } else {
        (Get-Command ffmpeg.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
    }
    return @{
        Inbox = if ($previous.Inbox) { $previous.Inbox } else { $defaultInbox }
        CreateInbox = $defaultInbox
        Destination = $destination
        FFmpeg = $ffmpeg
        StartAtSignIn = !$previous -or $previous.StartAtSignIn -ne $false
        OpenAppleMusic = $previous.OpenAppleMusic -eq $true
    }
}

function Save-Settings($settings, $startupFolder, $programsFolder) {
    [IO.Directory]::CreateDirectory($DataDir) | Out-Null
    if ($PSCommandPath -ne $worker) { Copy-Item -LiteralPath $PSCommandPath -Destination $worker -Force }
    $sourceIcon = Join-Path $PSScriptRoot 'Uploader.ico'
    if ($sourceIcon -ne $iconPath) { Copy-Item -LiteralPath $sourceIcon -Destination $iconPath -Force }

    $shell = New-Object -ComObject WScript.Shell
    $startMenu = $shell.CreateShortcut((Join-Path $programsFolder "$appName.lnk"))
    $startMenu.TargetPath = $powerShellExe
    $startMenu.Arguments = "$workerArgs -ShowStatus"
    $startMenu.IconLocation = "$iconPath,0"
    $startMenu.Save()
    $startupPath = Join-Path $startupFolder 'Music Inbox Bridge.lnk'
    if ($settings.StartAtSignIn) {
        $startup = $shell.CreateShortcut($startupPath)
        $startup.TargetPath = $powerShellExe
        $startup.Arguments = $workerArgs
        $startup.IconLocation = "$iconPath,0"
        $startup.Save()
    } else {
        [IO.File]::Delete($startupPath)
    }

    $tempConfig = Join-Path $DataDir ("settings-" + [Guid]::NewGuid() + '.tmp')
    try {
        $settings | Export-Clixml -LiteralPath $tempConfig
        if ([IO.File]::Exists($configPath)) {
            [IO.File]::Replace($tempConfig, $configPath, [NullString]::Value)
        } else {
            [IO.File]::Move($tempConfig, $configPath)
        }
    } finally { [IO.File]::Delete($tempConfig) }
}

function New-AppWindow($title, $width, $height) {
    $window = [Windows.Forms.Form]::new()
    $window.Text = $title
    $window.StartPosition = 'CenterScreen'
    $window.AutoScaleMode = 'Font'
    $window.Font = [Drawing.SystemFonts]::MessageBoxFont
    $window.ClientSize = [Drawing.Size]::new($width,$height)
    $window.FormBorderStyle = 'FixedDialog'
    $window.MaximizeBox = $false
    if ([IO.File]::Exists($iconPath)) {
        $window.Icon = [Drawing.Icon]::new($iconPath)
    }
    return $window
}

function New-WindowLayout($window) {
    $layout = [Windows.Forms.TableLayoutPanel]::new()
    $layout.Dock = 'Fill'
    $layout.Padding = [Windows.Forms.Padding]::new(16)
    $layout.ColumnCount = 2
    $layout.AutoScroll = $true
    [void]$layout.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Percent',100))
    [void]$layout.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('AutoSize'))
    $window.Controls.Add($layout)
    return $layout
}

function Add-WideControl($layout, $control, $row) {
    $layout.Controls.Add($control,0,$row)
    $layout.SetColumnSpan($control,2)
}

function New-AppLabel($text) {
    $label = [Windows.Forms.Label]::new()
    $label.Text = $text
    $label.AutoSize = $true
    $label.Margin = [Windows.Forms.Padding]::new(3,7,3,4)
    return $label
}

function New-AppButton($text) {
    $button = [Windows.Forms.Button]::new()
    $button.Text = $text
    $button.AutoSize = $true
    $button.Padding = [Windows.Forms.Padding]::new(6,2,6,2)
    return $button
}

function Add-PathPicker($layout, $row, $labelText, $accessName, $path, [switch]$Executable) {
    $label = New-AppLabel $labelText
    Add-WideControl $layout $label $row
    $box = [Windows.Forms.TextBox]::new()
    $box.Text = $path
    $box.Dock = 'Fill'
    $box.AccessibleName = $accessName
    $label.TabIndex = $row * 3
    $box.TabIndex = $label.TabIndex + 1
    $layout.Controls.Add($box,0,($row + 1))
    $browse = New-AppButton 'Browse...'
    $browse.TabIndex = $box.TabIndex + 1
    $browse.AccessibleName = "Browse for $accessName"
    $browse.Tag = @{ Box = $box; Executable = [bool]$Executable }
    $browse.add_Click({
        param($sender, $eventArgs)
        $inputBox = $sender.Tag.Box
        if ($sender.Tag.Executable) {
            $dialog = [Windows.Forms.OpenFileDialog]::new()
            $dialog.Title = 'Find ffmpeg.exe'
            $dialog.Filter = 'FFmpeg (ffmpeg.exe)|ffmpeg.exe'
            try {
                if ($dialog.ShowDialog($sender.FindForm()) -eq 'OK') { $inputBox.Text = $dialog.FileName }
            } finally { $dialog.Dispose() }
        } else {
            $dialog = [Windows.Forms.FolderBrowserDialog]::new()
            $dialog.Description = "Choose the $($inputBox.AccessibleName)"
            $dialog.SelectedPath = $inputBox.Text
            $dialog.ShowNewFolderButton = $inputBox.AccessibleName -eq 'music inbox folder'
            try {
                if ($dialog.ShowDialog($sender.FindForm()) -eq 'OK') { $inputBox.Text = $dialog.SelectedPath }
            } finally { $dialog.Dispose() }
        }
    })
    $layout.Controls.Add($browse,1,($row + 1))
    return $box
}

function Get-ValidatedSettings($inbox, $destination, $ffmpeg, $defaultInbox, $startAtSignIn, $openAppleMusic) {
    $inbox = $inbox.Trim().Trim('"')
    $destination = $destination.Trim().Trim('"')
    $ffmpeg = ([string]$ffmpeg).Trim().Trim('"')
    $createInbox = $inbox -and $inbox -eq $defaultInbox -and [IO.Directory]::Exists((Split-Path $inbox -Parent))
    if (![IO.Directory]::Exists($inbox) -and !$createInbox) { throw 'Choose the iCloud Drive folder where you save songs.' }
    if (![IO.Directory]::Exists($destination)) { throw 'Choose the existing Automatically Add to Apple Music folder. Open Apple Music first if you just installed it.' }
    if ($ffmpeg -and (![IO.File]::Exists($ffmpeg) -or [IO.Path]::GetFileName($ffmpeg) -ne 'ffmpeg.exe')) {
        throw 'Choose an existing ffmpeg.exe or leave that field blank.'
    }
    $destination = (Get-Item -LiteralPath $destination).FullName
    $inbox = [IO.Path]::GetFullPath($inbox)
    if ($inbox.TrimEnd('\') -eq $destination.TrimEnd('\')) { throw 'Choose different folders for your inbox and Apple Music.' }
    if ($createInbox) { [void][IO.Directory]::CreateDirectory($inbox) }
    $ffmpegPath = if ($ffmpeg) { (Get-Item -LiteralPath $ffmpeg).FullName } else { '' }
    return @{
        Inbox=$inbox; Destination=$destination; FFmpeg=$ffmpegPath
        StartAtSignIn=$startAtSignIn; OpenAppleMusic=$openAppleMusic
    }
}

function Show-SettingsWindow($owner) {
    $previous = if ([IO.File]::Exists($configPath)) { Import-Clixml -LiteralPath $configPath }
    $defaults = Get-SettingsDefaults $previous $env:USERPROFILE ([Environment]::GetFolderPath('MyMusic'))
    $form = New-AppWindow "$appName - Settings" 620 390
    try {
        $layout = New-WindowLayout $form
        $inboxBox = Add-PathPicker $layout 0 '&Music inbox folder' 'music inbox folder' $defaults.Inbox
        $inboxHelp = if ($defaults.CreateInbox) {
            'Save songs from your iPhone here. Setup creates the suggested Music Inbox if needed.'
        } else {
            'Choose the folder you save songs to. Set up iCloud Drive first if it is missing.'
        }
        Add-WideControl $layout (New-AppLabel $inboxHelp) 2
        $destinationBox = Add-PathPicker $layout 3 '&Apple Music auto-add folder' 'Apple Music auto-add folder' $defaults.Destination
        Add-WideControl $layout (New-AppLabel 'Choose the existing Automatically Add to Apple Music folder.') 5
        $ffmpegBox = Add-PathPicker $layout 6 '&FFmpeg (optional)' 'FFmpeg file (optional)' $defaults.FFmpeg -Executable
        Add-WideControl $layout (New-AppLabel 'Leave blank for exact-file checks. Add FFmpeg to catch duplicates with edited tags.') 8

        $start = [Windows.Forms.CheckBox]::new()
        $start.Text = 'Start when I sign &in'
        $start.AutoSize = $true
        $start.Checked = $defaults.StartAtSignIn
        $start.TabIndex = 27
        Add-WideControl $layout $start 9

        $openMusic = [Windows.Forms.CheckBox]::new()
        $openMusic.Text = '&Open Apple Music when songs are waiting'
        $openMusic.AutoSize = $true
        $openMusic.Checked = $defaults.OpenAppleMusic
        $openMusic.TabIndex = 28
        Add-WideControl $layout $openMusic 10

        $actions = [Windows.Forms.FlowLayoutPanel]::new()
        $actions.AutoSize = $true
        $actions.TabIndex = 29
        $saveText = if ($owner) { '&Save settings' } else { '&Save and start' }
        $save = New-AppButton $saveText
        $cancel = New-AppButton 'Cancel'
        $cancel.DialogResult = 'Cancel'
        $actions.Controls.Add($save)
        $actions.Controls.Add($cancel)
        Add-WideControl $layout $actions 11
        $form.AcceptButton = $save
        $form.CancelButton = $cancel
        $save.add_Click({
            try {
                $settings = Get-ValidatedSettings $inboxBox.Text $destinationBox.Text $ffmpegBox.Text $defaults.CreateInbox $start.Checked $openMusic.Checked
                Save-Settings $settings ([Environment]::GetFolderPath('Startup')) ([Environment]::GetFolderPath('Programs'))
                $form.DialogResult = 'OK'
            } catch {
                [void][Windows.Forms.MessageBox]::Show($form,$_.Exception.Message,'Check your settings','OK','Warning')
            }
        })
        $form.ActiveControl = $inboxBox
        if ($owner) { return $form.ShowDialog($owner) -eq 'OK' }
        return $form.ShowDialog() -eq 'OK'
    } finally { $form.Dispose() }
}

if ($Setup -or !$Once) {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    [Windows.Forms.Application]::EnableVisualStyles()
}

if ($Setup) {
    if (!(Show-SettingsWindow)) { return }
    try {
        $probe = [IO.File]::Open($lockPath,'OpenOrCreate','ReadWrite','None')
    } catch [IO.IOException] {
        [void][Windows.Forms.MessageBox]::Show(
            'Settings saved. To load this update, quit the uploader from the music note by the clock, then open it from the Start menu.',
            $appName,'OK','Information')
        return
    }
    $probe.Dispose()
    Start-Process -FilePath $powerShellExe -ArgumentList "$workerArgs -ShowStatus" -WindowStyle Hidden
    return
}

$scanLoop = {
    param($DataDir, $Once, $state)
    $ErrorActionPreference = 'Stop'
    $configPath = Join-Path $DataDir 'settings.xml'
    $history = [IO.Directory]::CreateDirectory((Join-Path $DataDir 'history')).FullName
    $logPath = Join-Path $DataDir 'activity.log'
    $indexPath = Join-Path $DataDir 'audio-index.xml'
    $audioExtensions = @('.mp3', '.m4a', '.alac', '.wav', '.aif', '.aiff')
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
    $scan = @{ Library = $null; IndexChanged = $false; Configuration = $null; LastOpenRequest = $null }

    function Get-FileStamp($file) {
        return "$($file.Length)/$($file.LastWriteTimeUtc.Ticks)/$($file.CreationTimeUtc.Ticks)"
    }

    function Get-QueuedSongCount($config) {
        if (!$config.Destination -or ![IO.Directory]::Exists($config.Destination)) { return 0 }
        $queued = @(Get-ChildItem -LiteralPath $config.Destination -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Extension -in $audioExtensions })
        if (!$queued.Count -or !$config.OpenAppleMusic) { $scan.LastOpenRequest = $null }
        if (!$queued.Count -or !$config.OpenAppleMusic -or $Once -or $state.Stop) { return $queued.Count }

        $batch = ($queued | Sort-Object FullName | ForEach-Object { "$($_.FullName)|$(Get-FileStamp $_)" }) -join [Environment]::NewLine
        if ($batch -ne $scan.LastOpenRequest) {
            $session = [Diagnostics.Process]::GetCurrentProcess().SessionId
            $running = Get-Process -Name AppleMusic,AppleMusicWin -ErrorAction SilentlyContinue |
                Where-Object { $_.SessionId -eq $session } | Select-Object -First 1
            if (!$running) {
                # Do not keep reopening Apple Music for the same files if they remain queued.
                $scan.LastOpenRequest = $batch
                try {
                    $appId = 'AppleInc.AppleMusicWin_nzyj5cx40ttqa!App'
                    if (!(Get-StartApps | Where-Object AppID -eq $appId)) { throw 'Apple Music was not found in Start.' }
                    Start-Process -FilePath explorer.exe -ArgumentList ('shell:AppsFolder\' + $appId) -WindowStyle Hidden
                    Log 'Asked Windows to open Apple Music for queued songs.'
                } catch { Log "Open Apple Music to finish importing the queued songs. $_" }
            }
        }
        return $queued.Count
    }

    function Get-AudioFingerprint($ffmpeg, $path) {
        # Use a binary pipe so PowerShell never decodes the WAV data as text.
        $start = [Diagnostics.ProcessStartInfo]::new()
        # The metadata-free WAV header includes the sample rate and channel layout.
        $start.FileName = $ffmpeg
        $start.Arguments = '-hide_banner -nostdin -loglevel error -xerror -protocol_whitelist file,pipe -format_whitelist mp3,mov,wav,aiff -i "' +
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
            [void]$errors.GetAwaiter().GetResult()
            if ($process.ExitCode -ne 0) { throw [IO.InvalidDataException]::new('Could not read the audio.') }
            return $digest
        } finally { $process.Dispose() }
    }

    function Find-LibraryMatch($config, $length, $hash, $audioHash) {
        if ($null -eq $scan.Library) {
            $state.Status = 'Checking for duplicate songs'
            $media = Join-Path (Split-Path $config.Destination -Parent) 'Music'
            $scan.Library = @(
                if ([IO.Directory]::Exists($media)) { Get-ChildItem -LiteralPath $media -File -Recurse }
                Get-ChildItem -LiteralPath $config.Destination -File
            ) | Where-Object { $_.Extension -in $audioExtensions }
            if (!$scan.Library) { $scan.Library = @() }
            if ($audioHash) {
                $present = @{}
                foreach ($file in $scan.Library) { $present[$file.FullName] = $true }
                foreach ($path in @($audioIndex.Keys)) {
                    if (!$present.ContainsKey($path)) {
                        $audioIndex.Remove($path)
                        $scan.IndexChanged = $true
                    }
                }
            }
        }
        if (!$audioHash) {
            foreach ($file in $scan.Library) {
                if ($state.Stop) { throw 'Scan interrupted.' }
                if ($file.Length -ne $length) { continue }
                try {
                    if ((Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash -eq $hash) { return $true }
                } catch {
                    if ([IO.File]::Exists($file.FullName)) { throw }
                }
            }
            return $false
        }
        # Check fingerprints we already have before reading any more library audio.
        $unindexed = [Collections.Generic.List[IO.FileInfo]]::new()
        foreach ($file in $scan.Library) {
            $stamp = Get-FileStamp $file
            $entry = $audioIndex[$file.FullName]
            if (!$entry -or $entry.Stamp -ne $stamp) {
                $unindexed.Add($file)
            } elseif ($entry.AudioHash -eq $audioHash) {
                return $true
            }
        }
        foreach ($file in $unindexed) {
            if ($state.Stop) { throw 'Scan interrupted.' }
            $stamp = Get-FileStamp $file
            $libraryHash = $null
            try { $libraryHash = Get-AudioFingerprint $config.FFmpeg $file.FullName } catch [IO.InvalidDataException] {
                if (![IO.File]::Exists($file.FullName)) { continue }
                Log "Skipped unreadable library file: $($file.Name)"
            }
            $audioIndex[$file.FullName] = @{ Stamp = $stamp; AudioHash = $libraryHash }
            $scan.IndexChanged = $true
            if ($libraryHash -eq $audioHash) { return $true }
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
            $audioHash = $null
            if ($config.FFmpeg) {
                try { $audioHash = Get-AudioFingerprint $config.FFmpeg $song.FullName } catch [IO.InvalidDataException] {
                    $cache[$song.FullName] = $stamp
                    Log "Skipped unreadable inbox file: $($song.Name)"
                    return
                } catch [ComponentModel.Win32Exception] {
                    $config.FFmpeg = $null
                    Log 'Could not start FFmpeg. Using exact-file duplicate checks.'
                }
            }
            $audioReceipt = if ($audioHash) { Join-Path $history "audio-$audioHash" }
            $previousSource = if ($audioReceipt -and [IO.File]::Exists($audioReceipt)) { [IO.File]::ReadAllText($audioReceipt) }
            if (($previousSource -and $previousSource -ne $hash) -or (Find-LibraryMatch $config $song.Length $hash $audioHash)) {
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
                # An unreadable file with the same name should not block a good import.
                $sameTrack = $false
                try {
                    $sameTrack = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -eq $hash
                    if (!$sameTrack -and $audioHash) { $sameTrack = (Get-AudioFingerprint $config.FFmpeg $target) -eq $audioHash }
                } catch [IO.InvalidDataException] {
                    $sameTrack = $false
                } catch {
                    if ([IO.File]::Exists($target)) { throw }
                }
                if ($sameTrack) {
                    [IO.File]::Delete($stage)
                    $cache[$song.FullName] = $stamp
                    Log "Skipped duplicate audio: $($song.Name)"
                    return
                }
                $target = Join-Path $config.Destination "$($song.BaseName) ($hash)$($song.Extension)"
            }
            if ($audioReceipt) { [IO.File]::WriteAllText($audioReceipt,$hash) }
            [IO.File]::Move($stage,$target)
            $state.LastSong = $song.Name
            Log "Sent to Apple Music: $($song.Name)"
            $cache[$song.FullName] = $stamp
        } finally { $stream.Dispose() }
    }
    do {
        $state.Status = 'Checking for audio files'
        $status = 'Up to date'
        $config = $null
        try {
            $config = Import-Clixml -LiteralPath $configPath
            $state.Inbox = $config.Inbox
            if (!(Test-Path -LiteralPath $config.Destination -PathType Container)) { throw 'Apple Music folder unavailable' }
            if (!$config.FFmpeg -or ![IO.File]::Exists($config.FFmpeg)) {
                $config.FFmpeg = $null
            }
            $configuration = "$($config.Inbox)|$($config.Destination)|$($config.FFmpeg)"
            if ($scan.Configuration -ne $configuration) {
                $cache.Clear()
                $scan.Configuration = $configuration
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
        $queuedCount = Get-QueuedSongCount $config
        if ($queuedCount -and $status -eq 'Up to date') { $status = "Waiting for Apple Music ($queuedCount)" }
        $state.LastCheck = Get-Date -Format 'h:mm:ss tt'
        $state.Status = $status
        if (!$Once -and !$state.Stop) { [void]$state.Wake.WaitOne(60000) }
    } while (!$Once -and !$state.Stop)
}

try {
    $lock = [IO.File]::Open($lockPath,'OpenOrCreate','ReadWrite','None')
} catch [IO.IOException] {
    if (!$ShowStatus -or ![IO.Directory]::Exists($DataDir)) { throw }
    # The existing tray process owns the status window.
    [IO.File]::WriteAllText($statusRequest,'')
    return
}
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

    $logPath = Join-Path $DataDir 'activity.log'
    $state.Wake = [Threading.AutoResetEvent]::new($false)
    $background = [PowerShell]::Create()
    $app = [Windows.Forms.ApplicationContext]::new()
    $menu = [Windows.Forms.ContextMenuStrip]::new()
    $tray = [Windows.Forms.NotifyIcon]::new()
    $statusWindow = New-AppWindow $appName 540 245
    try {
        $icon = [Drawing.Icon]::new((Join-Path $PSScriptRoot 'Uploader.ico'))
        $tray.Icon = $icon
        $tray.Text = "$appName - Starting"
        $tray.ContextMenuStrip = $menu
        $layout = New-WindowLayout $statusWindow
        $statusLabel = New-AppLabel 'Starting'
        $checkLabel = New-AppLabel 'Last checked: Waiting for first scan'
        $songLabel = New-AppLabel 'Last sent to Apple Music: None this session'
        $songLabel.MaximumSize = [Drawing.Size]::new(480,0)
        Add-WideControl $layout $statusLabel 0
        Add-WideControl $layout $checkLabel 1
        Add-WideControl $layout $songLabel 2
        Add-WideControl $layout (New-AppLabel 'Save a new song to your inbox to try it. Open Apple Music on this PC to finish the import.') 3
        $layout.GetControlFromPosition(0,3).MaximumSize = [Drawing.Size]::new(480,0)

        $statusActions = [Windows.Forms.FlowLayoutPanel]::new()
        $statusActions.AutoSize = $true
        $openInbox = New-AppButton '&Open inbox'
        $scanNow = New-AppButton 'Scan &now'
        $settingsButton = New-AppButton '&Settings'
        $closeStatus = New-AppButton 'Close'
        foreach ($button in @($openInbox,$scanNow,$settingsButton,$closeStatus)) { $statusActions.Controls.Add($button) }
        Add-WideControl $layout $statusActions 4
        $statusWindow.CancelButton = $closeStatus
        $closeStatus.add_Click({ $statusWindow.Hide() })
        $statusWindow.add_FormClosing({
            param($sender,$eventArgs)
            if ($eventArgs.CloseReason -eq 'UserClosing') {
                $eventArgs.Cancel = $true
                $sender.Hide()
            }
        })

        $showWindow = {
            if (!$statusWindow.Visible) { $statusWindow.Show() }
            $statusWindow.WindowState = 'Normal'
            [void]$statusWindow.Activate()
        }
        $openFolder = {
            if ([IO.Directory]::Exists($state.Inbox)) {
                Start-Process -FilePath explorer.exe -ArgumentList ('"' + $state.Inbox + '"')
            }
        }
        $editSettings = {
            if (Show-SettingsWindow $statusWindow) { [void]$state.Wake.Set() }
        }
        $openInbox.add_Click($openFolder)
        $scanNow.add_Click({ [void]$state.Wake.Set() })
        $settingsButton.add_Click($editSettings)
        $tray.add_MouseClick({
            param($sender,$eventArgs)
            if ($eventArgs.Button -eq 'Left') { & $showWindow }
        })

        $viewItem = $menu.Items.Add('Open uploader')
        $viewItem.add_Click($showWindow)
        $checkItem = $menu.Items.Add('Last checked: Waiting for first scan')
        $songItem = $menu.Items.Add('Last sent: None this session')
        foreach ($item in @($checkItem,$songItem)) { $item.Enabled = $false }
        [void]$menu.Items.Add([Windows.Forms.ToolStripSeparator]::new())
        $scanItem = $menu.Items.Add('Scan now')
        $scanItem.add_Click({ [void]$state.Wake.Set() })
        $inboxItem = $menu.Items.Add('Open inbox folder')
        $inboxItem.add_Click($openFolder)
        $settingsItem = $menu.Items.Add('Settings')
        $settingsItem.add_Click({ & $showWindow; & $editSettings })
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
            $tray.Text = "$appName - $status"
            if ([IO.File]::Exists($statusRequest)) {
                [IO.File]::Delete($statusRequest)
                & $showWindow
            }
            if ($statusWindow.Visible) {
                $statusLabel.Text = $status
                $checkLabel.Text = "Last checked: $($state.LastCheck)"
                $songLabel.Text = "Last sent to Apple Music: $($state.LastSong)"
                $scanNow.Enabled = !$task.IsCompleted
                $openInbox.Enabled = [IO.Directory]::Exists($state.Inbox)
            }
        })
        $task = $background.AddScript($scanLoop.ToString()).AddArgument($DataDir).AddArgument($false).AddArgument($state).BeginInvoke()
        $tray.Visible = $true
        $timer.Start()
        if ($ShowStatus) { & $showWindow }
        [Windows.Forms.Application]::Run($app)
    } finally {
        if ($timer) { $timer.Dispose() }
        $statusWindow.Dispose()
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
