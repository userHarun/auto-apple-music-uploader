# Auto Apple Music Uploader

I wanted to save a song on my iPhone and play it in Apple Music without importing every file by hand. I save it to iCloud Drive, and this script copies it into the auto-add folder on my PC.

## Set it up once

1. Open **iCloud for Windows** and turn on iCloud Drive. Check that **iCloud Drive** appears in File Explorer. Open **Apple Music** on the PC at least once.
2. On this GitHub page, choose **Code → Download ZIP**. In File Explorer, right-click the ZIP and choose **Extract All**. In the extracted folder, double-click `Setup.cmd`.
3. In the setup window, check both folders. **Music inbox folder** is where you save songs from your iPhone. Setup can create the suggested `Music Inbox` in iCloud Drive. **Apple Music auto-add folder** is an existing folder named `Automatically Add to Apple Music`. Use **Browse** if either suggestion needs changing. You can find the media folder location under **Apple Music → Settings → Files**. [Apple Music Files settings](https://support.apple.com/guide/music-windows/mus0f5accea/windows)
4. Leave **Start when I sign in** checked if you want the uploader to run after a restart. Choose **Save and start**. You can leave **FFmpeg (optional)** blank.

To import songs saved while your PC was off, check **Open Apple Music when songs are waiting** too. After you sign in, the uploader picks up files as iCloud Drive makes them available. It opens Apple Music if it finds songs in the auto-add folder and the app is closed. Apple Music can then import the files and sync them to your iPhone.

## Try one song

1. In the uploader, choose **Open inbox** to see where your songs go. On your iPhone, save a new song to the same folder in **Files → iCloud Drive**.
2. Once the file shows up in the Windows inbox, select **Scan now**. Look for its name under **Last sent to Apple Music**, then check **Recently Added** in Apple Music on your PC. Leave Apple Music open while testing.
3. Check **Recently Added** on your iPhone after it syncs. You’ll need **Sync Library** enabled on both devices using the same Apple Account and an Apple Music or iTunes Match subscription. [Apple’s Sync Library guide](https://support.apple.com/guide/music-windows/access-your-music-library-on-all-your-devices-musa3dd5209/windows)

The uploader accepts MP3, unprotected AAC in M4A, ALAC in M4A or `.alac`, WAV, and AIFF (`.aif` or `.aiff`). It sends these files as-is.

If the uploader is running and the PC goes to sleep, it’ll pick up queued songs after the PC wakes. The original stays in iCloud Drive.

The uploader checks the local Music folder and import queue for exact copies, including renamed files. Cloud-only tracks and files elsewhere are outside this check.

If you want it to catch copies with edited tags or artwork, add **FFmpeg** in **Settings**. Download and extract a Windows build, then browse to `ffmpeg.exe` in its `bin` folder. Setup can also find it on PATH. The first audio check can take a few minutes for a large library. Later checks reuse fingerprints for unchanged files. [FFmpeg downloads](https://ffmpeg.org/download.html)

## Is it running?

Open **Auto Apple Music Uploader** from the Windows Start menu, or click the music note by the clock. If the note is hidden, check under the **^** arrow. The status window shows **Last checked** and **Last sent to Apple Music**.

Use **Settings** to change folders or turn off **Start when I sign in**. Closing the status window leaves the uploader in the tray. To stop it now, right-click the music note and choose **Quit until next sign-in**.

To update an existing install, quit from the tray, then run the new `Setup.cmd`. Your saved folders will be filled in.

## If you get stuck

- **Windows blocks the script:** Right-click the downloaded ZIP, open **Properties**, and select **Unblock** if you see it. Extract it again and run `Setup.cmd`.
- **The song never reaches your PC:** Check iCloud Drive in File Explorer. Save the audio file directly in the folder you picked. The script skips subfolders.
- **The uploader says Waiting for Apple Music:** The songs are in the auto-add folder. Open Apple Music on the PC or check **Open Apple Music when songs are waiting** in **Settings**. The activity log uses **Sent to Apple Music** for files that reach the auto-add folder. Check **Recently Added** in Apple Music to confirm the import.
- **The log says a file is unreadable:** Check that the file plays and is unprotected. The uploader skips it and continues with the other songs.
- **It plays on Windows but the phone is missing it:** Check that Sync Library is on and both devices use the same Apple Music account.
