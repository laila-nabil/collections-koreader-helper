# Collections Helper for KOReader

Collections Helper adds a **Collections matrix** to KOReader's main menu. It shows books as rows and collections as columns, so you can review and change membership in one place.

## Install

Copy `collectionshelper.koplugin/` into KOReader's `plugins/` directory, restart KOReader, and enable **Collections Helper** in Plugin management. On a Kobo, the path is `/mnt/onboard/.adds/koreader/plugins/` (`.adds` is inside the Kobo's `mnt/onboard` storage).

### Install a ZIP on the Kobo

On recent KOReader versions, place the plugin ZIP in `/mnt/onboard/.adds/koreader/plugins/`. In the File Browser, long-press the ZIP, choose **Open with… → Archive viewer**, then open the Archive Viewer menu and choose **Extract all files**. The ZIP should contain a top-level `collectionshelper.koplugin/` folder. Confirm that `main.lua` is at `/mnt/onboard/.adds/koreader/plugins/collectionshelper.koplugin/main.lua`.

If **Extract all files** is not available, unzip the archive on a computer and copy the `collectionshelper.koplugin/` folder into the Kobo's plugin directory.

## How to use

Open **Collections matrix** from KOReader's main menu. When the scan finishes, supported book documents appear as rows and collections as columns. Image files, scripts, and Kobo/KOReader dictionary files such as `dicthtml-*` are excluded. Rows use the readable book title from metadata when available; if metadata has no title, the filename is shown without its extension. `!` marks a book that belongs to no collection. Duplicate titles include the filename and folder path to tell them apart.

- Tap a checkbox cell to stage that book's membership in that collection. The matrix reflects changes immediately, but they are not written until you tap **Save**.
- Use the left/right arrow buttons to move across collection columns and the up/down arrows to move through book rows. The book name column stays visible as you change collection pages. Hold a collection header to see its full name if it is shortened to fit.
- Tap **+ Collection** to add a collection column. The new collection is staged with your other changes and is created when you save.
- Tap **Save** to apply all staged changes to KOReader collections, or **Cancel** to discard them.

The scan covers supported book files in Kobo internal storage and the SD card when KOReader reports one. On large libraries, the view reports scan progress before opening the matrix. It reports folders it could not read after the scan.

## Crash logs

Open **Collections Helper diagnostics** from KOReader's main menu to see the log paths. Lua errors caught by the plugin are appended to `settings/collectionshelper-crash.log`. KOReader also creates its own `crash.log` when the app crashes; on Kobo it is normally at `/mnt/onboard/.adds/koreader/crash.log`. After reproducing a failure, connect the Kobo over USB and copy the available log file(s) to your computer. The plugin log can help with callback or scan errors; for a full app crash, include KOReader's `crash.log` too.
