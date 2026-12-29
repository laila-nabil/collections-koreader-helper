# Collection Manager for KOReader

Collection Manager adds a small launch menu to KOReader. Use **Setup Scan Folders** to choose which folders to scan, **Manage Books Collection** to open the book-by-collection matrix, and **Crash Logs** to inspect recent plugin and KOReader crash log entries.

## Install

Copy `collectionshelper.koplugin/` into KOReader's `plugins/` directory, restart KOReader, and enable **Collection Manager** in Plugin management. On a Kobo, the path is `/mnt/onboard/.adds/koreader/plugins/` (`.adds` is inside the Kobo's `mnt/onboard` storage).

### Install a ZIP on the Kobo

On recent KOReader versions, place the plugin ZIP in `/mnt/onboard/.adds/koreader/plugins/`. In the File Browser, long-press the ZIP, choose **Open with… → Archive viewer**, then open the Archive Viewer menu and choose **Extract all files**. The ZIP should contain a top-level `collectionshelper.koplugin/` folder. Confirm that `main.lua` is at `/mnt/onboard/.adds/koreader/plugins/collectionshelper.koplugin/main.lua`.

If **Extract all files** is not available, unzip the archive on a computer and copy the `collectionshelper.koplugin/` folder into the Kobo's plugin directory.

## How to use

Open **Collection Manager** from KOReader's main menu. In **Setup Scan Folders**, choose **Add folder…** and select each folder to scan, such as a books folder on internal storage and one on the SD card. Add a parent folder to include its subfolders. Remove folders from Setup when you no longer want them scanned; the list is saved between launches. The first run starts with no folders selected.

Choose **Manage Books Collection** to open the book list. After the first scan, choose **Open cached list** for a quick open or **Refresh folder scan** to discover changes in the selected folders. The cache is updated after a scan and after saving collection changes. Supported book documents appear as rows and collections as columns. Image files, scripts, and Kobo/KOReader dictionary files such as `dicthtml-*` are excluded. Rows use the readable book title from metadata when available; if metadata has no title, the filename is shown without its extension. `!` marks a book that belongs to no collection. Duplicate titles include the filename and folder path to tell them apart.

- Tap a checkbox cell to stage that book's membership in that collection. The matrix reflects changes immediately, but they are not written until you tap **Save**.
- Use the left/right arrow buttons to move across collection columns and the up/down arrows to move through book rows. The book name column stays visible as you change collection pages. Hold a collection header to see its full name if it is shortened to fit.
- Tap **Filter** to show all books, books with no collection memberships, books with fewer than a positive number of memberships, or books in selected collections. The count filter includes books with zero memberships too. The collection filter shows books in any selected collection and hides those collections from the columns. Filters use saved memberships, so staged checkbox changes do not change the filtered list before you save.
- Tap **+ Collection** to add a collection column. The new collection is staged with your other changes and is created when you save.
- Tap **Save** to apply all staged changes to KOReader collections, or **Cancel** to discard them.

On large libraries, the view reports scan progress before opening the matrix. It reports folders it could not read after the scan.

## Crash logs

Choose **Crash Logs** in Collection Manager to view the recent contents and paths of `settings/collectionshelper-crash.log` and KOReader's `crash.log`. The plugin log records caught plugin errors and battery percentage/charging checkpoints at plugin open, scan start/end, and Save/Cancel. KOReader's log is useful for full application crashes. Connect the Kobo over USB to copy either file to a computer.


