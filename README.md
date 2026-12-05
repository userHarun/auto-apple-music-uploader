# Auto Apple Music Uploader

I wanted to save a song on my iPhone and play it in Apple Music without importing every file by hand. I save it to iCloud Drive, and this script copies it into the auto-add folder on my PC.

## Set it up once

1. Open **iCloud for Windows** and turn on iCloud Drive. Check that **iCloud Drive** appears in File Explorer. Open **Apple Music** on the PC at least once.
2. On this GitHub page, choose **Code → Download ZIP**. In File Explorer, right-click the ZIP and choose **Extract All**. In the extracted folder, double-click `Setup.cmd`.
3. In the setup window, check both folders. **Music inbox folder** is where you save songs from your iPhone. Setup can create the suggested `Music Inbox` in iCloud Drive. **Apple Music auto-add folder** is an existing folder named `Automatically Add to Apple Music`. Use **Browse** if either suggestion needs changing. You can find the media folder location under **Apple Music → Settings → Files**. [Apple Music Files settings](https://support.apple.com/guide/music-windows/mus0f5accea/windows)
4. If setup asks for **FFmpeg**, download a Windows build, extract it, and use **Browse** to select `ffmpeg.exe` inside the `bin` folder. Keep that folder somewhere on your PC so the uploader can keep using it. FFmpeg lets the uploader compare audio to spot duplicates. [FFmpeg downloads](https://ffmpeg.org/download.html)
5. Leave **Start when I sign in** checked if you want the uploader to run after a restart. Choose **Save and start**.

## Try one song

1. In the uploader, choose **Open inbox** to see where your songs go. On your iPhone, save a new song to the same folder in **Files → iCloud Drive**.
2. Once the file shows up in the Windows inbox, select **Scan now**. Look for its name under **Last sent to Apple Music**, then check **Recently Added** in Apple Music on your PC. Leave Apple Music open while testing.
3. Check **Recently Added** on your iPhone after it syncs. You’ll need **Sync Library** enabled on both devices using the same Apple Account and an Apple Music or iTunes Match subscription. [Apple’s Sync Library guide](https://support.apple.com/guide/music-windows/access-your-music-library-on-all-your-devices-musa3dd5209/windows)

The uploader accepts MP3, unprotected AAC in M4A, ALAC in M4A or `.alac`, WAV, and AIFF (`.aif` or `.aiff`). It sends these files as-is.

If the uploader is running and the PC goes to sleep, it’ll pick up queued songs after the PC wakes. The original stays in iCloud Drive.

The uploader checks the local Music folder and import queue for matching audio, even when filenames or tags differ. The first check can take a few minutes for a large collection. Later checks reuse fingerprints for unchanged files. Cloud-only tracks and files elsewhere are outside this check.

## Is it running?

Open **Auto Apple Music Uploader** from the Windows Start menu, or click the music note by the clock. If the note is hidden, check under the **^** arrow. The status window shows **Last checked** and **Last sent to Apple Music**.

Use **Settings** to change folders or turn off **Start when I sign in**. Closing the status window leaves the uploader in the tray. To stop it now, right-click the music note and choose **Quit until next sign-in**.

To update an existing install, quit from the tray, then run the new `Setup.cmd`. Your saved folders will be filled in.

## If you get stuck

- **Windows blocks the script:** Right-click the downloaded ZIP, open **Properties**, and select **Unblock** if you see it. Extract it again and run `Setup.cmd`.
- **The song never reaches your PC:** Check iCloud Drive in File Explorer. Save the audio file directly in the folder you picked. The script skips subfolders.
- **The file is there, but Apple Music is empty:** Open Apple Music on the PC. Right-click the music note and choose **Open activity log**. "Sent to Apple Music" means the copy reached the auto-add folder. "Skipped duplicate audio" means the uploader found matching audio in the checked folders or had already queued it.
- **The log says a file is unreadable:** Check that the file plays and is unprotected. The uploader skips it and continues with the other songs.
- **It plays on Windows but the phone is missing it:** Check that Sync Library is on and both devices use the same Apple Music account.
