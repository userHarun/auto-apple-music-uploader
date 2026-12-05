# Auto Apple Music Uploader

I wanted to save a song on my iPhone and play it in Apple Music without importing every file by hand. I save it to iCloud Drive, and this script copies it into the auto-add folder on my PC.

## Set it up once

1. On your PC, install **iCloud for Windows** and **Apple Music**. Turn on iCloud Drive so it shows up in File Explorer. Install **FFmpeg** and make sure `ffmpeg.exe` is on PATH so the bridge can compare audio. For the songs to show up on your phone, you'll need an Apple Music subscription or iTunes Match, with **Sync Library** turned on for the same Apple account on both devices.
2. Pick a folder in iCloud Drive for your audio files. I call mine `Music Inbox`, but any name works. You can also use a folder you already have. Wait until you can see it on your PC.
3. On this GitHub page, click **Code → Download ZIP**. On your PC, right-click the ZIP and choose **Extract All**. Open the extracted folder and double-click `Setup.cmd`.
4. In setup, paste the path to the folder where you save songs, then the path to the auto-add folder Apple Music already uses. On my PC it's called `Automatically Add to Apple Music`. If a suggested path matches yours, just press **Enter**.

## Try one song

Open Apple Music on your PC. From your iPhone, save a new song directly in the folder you picked. Once it shows up in File Explorer, give the uploader about a minute. Look in **Recently Added** on your PC, then on your phone after Apple Music syncs.

The uploader checks for MP3, M4A, WAV, AAC, AIFF (AIF, AIFF, and AIFC), ALAC, FLAC, Ogg, Opus, and WMA files. It copies them as-is. Apple Music decides which files it can import, convert, and sync.

After setup, the bridge starts whenever you sign in to Windows. If your PC is asleep when you add a song, it'll pick it up after it wakes. The original stays in iCloud Drive.

Before sending a file, the bridge compares its decoded audio with tracks in the local Music folder next to the auto-add folder and with files already queued. Matching audio is skipped even if the filename or tags differ. The first check can take a few minutes for a large collection. Later checks reuse audio fingerprints for unchanged files. Cloud-only tracks and files stored outside the checked folders are outside this comparison.

## Is it running?

Look for the music note by the Windows clock. If you don't see it, click the **^** arrow to check the hidden icons. You can drag the note next to the clock to keep it in view.

Right-click the note to see when the uploader last checked for songs and what it last sent to Apple Music. Use **Scan now** to check right away. **Quit until next sign-in** closes it for the rest of your Windows session.

To update, quit from the tray icon, then run the new `Setup.cmd` and press **Enter** to keep each saved folder. If you're still using the version without a tray icon, run setup and then sign out of Windows and back in.

## If you get stuck

- **Windows blocks the script:** Right-click the downloaded ZIP, open **Properties**, and select **Unblock** if you see it. Extract it again and run `Setup.cmd`.
- **The song never reaches your PC:** Check iCloud Drive in File Explorer. Save the audio file directly in the folder you picked. The script skips subfolders.
- **The file is there, but Apple Music is empty:** Open Apple Music on the PC. Right-click the music note and choose **Open activity log**. "Sent to Apple Music" means the copy reached the auto-add folder.
- **It plays on Windows but the phone is missing it:** Check that Sync Library is on and both devices use the same Apple Music account.

To stop the uploader from starting at sign-in, press **Win + R**, type `shell:startup`, and remove the **Music Inbox Bridge** shortcut.
