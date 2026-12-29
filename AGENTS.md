# Repository Guidelines

## Project Structure

The plugin lives in `collectionshelper.koplugin/`. KOReader loads the plugin from `main.lua`; `_meta.lua` supplies its display name and description. The launch menu provides Manage Books Collection, Setup Scan Folders, and Crash Logs. Setup stores selected scan folders in `settings/collectionshelper.lua`; the scanner recursively scans only those folders. A serialized book list cache is stored in the same settings file and refreshed after scans and saves. The matrix uses KOReader's existing `readcollection` data and UI widgets rather than maintaining a separate collection database. There is no test suite yet.

## Development and Verification

Install or symlink `collectionshelper.koplugin/` into KOReader's `plugins/` directory, restart KOReader, and enable **Collection Manager** in Plugin management. In the plugin, verify Setup Scan Folders adds/removes persistent folders and Manage Books Collection scans only those folders. Check matrix arrows, membership checkboxes (tapping a cell should refresh that cell without rebuilding the full matrix), `!` for books in no collections, filters for no memberships, a membership count, and selected collections (which should hide their columns), staged edits, collection creation, Save persistence, and Cancel discard. Confirm PNGs, scripts, and dictionary files such as `dicthtml-*` are excluded, unreadable folders do not stop the scan, and Crash Logs displays available plugin and KOReader crash log entries with battery checkpoints.

This repository does not currently include KOReader's Lua runtime or build scripts. Test inside a KOReader installation. If available, run `luac -p collectionshelper.koplugin/main.lua collectionshelper.koplugin/_meta.lua` for a syntax check.

## Lua Style

Use four spaces for indentation, `local` for module dependencies and temporary values, and KOReader's established widget and collection APIs. Name modules and plugin directories in lowercase; use descriptive `camelCase` function and local names. Keep user-facing strings wrapped with `gettext`'s `_()` for translation.

## Changes and Pull Requests

The Git history currently has only the initial `first commit`, so no commit convention is established. Use short imperative commit subjects, such as `Add batch collection assignment`. Pull requests should explain the user-visible behavior, list KOReader versions/devices checked, and include screenshots when they clarify the e-ink UI.

## Collection Safety

Persist collection edits through `ReadCollection:write()` after changing membership. Do not write directly to KOReader's `collection.lua`; use `ReadCollection` methods so existing ordering and settings remain intact.


