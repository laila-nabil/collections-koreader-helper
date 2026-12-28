# Repository Guidelines

## Project Structure

The plugin lives in `collectionshelper.koplugin/`. KOReader loads the plugin from `main.lua`; `_meta.lua` supplies its display name and description. The plugin uses KOReader's existing `readcollection` data and UI widgets rather than maintaining a separate collection database. Its matrix scans supported books on Kobo internal storage and the SD card when available. There is no test suite yet.

## Development and Verification

Install or symlink `collectionshelper.koplugin/` into KOReader's `plugins/` directory, restart KOReader, and enable **Collections Helper** in Plugin management. Open **Collections matrix** from the main menu. Verify row and column arrows, membership checkboxes, `!` for books in no collections, staged edits, creating a column, Save persistence, and Cancel discard on a Kobo with books in internal and SD folders. Confirm PNGs, scripts, and dictionary files such as `dicthtml-*` are excluded, and unreadable folders do not stop the scan. Confirm caught plugin errors appear in `settings/collectionshelper-crash.log` and KOReader crashes remain available in `crash.log`.

This repository does not currently include KOReader's Lua runtime or build scripts. Test inside a KOReader installation. If available, run `luac -p collectionshelper.koplugin/main.lua collectionshelper.koplugin/_meta.lua` for a syntax check.

## Lua Style

Use four spaces for indentation, `local` for module dependencies and temporary values, and KOReader's established widget and collection APIs. Name modules and plugin directories in lowercase; use descriptive `camelCase` function and local names. Keep user-facing strings wrapped with `gettext`'s `_()` for translation.

## Changes and Pull Requests

The Git history currently has only the initial `first commit`, so no commit convention is established. Use short imperative commit subjects, such as `Add batch collection assignment`. Pull requests should explain the user-visible behavior, list KOReader versions/devices checked, and include screenshots when they clarify the e-ink UI.

## Collection Safety

Persist collection edits through `ReadCollection:write()` after changing membership. Do not write directly to KOReader's `collection.lua`; use `ReadCollection` methods so existing ordering and settings remain intact.
