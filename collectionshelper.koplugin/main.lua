local ButtonDialog = require("ui/widget/buttondialog")
local DataStorage = require("datastorage")
local Device = require("device")
local DocumentRegistry = require("document/documentregistry")
local ffiUtil = require("ffi/util")
local InfoMessage = require("ui/widget/infomessage")
local InputDialog = require("ui/widget/inputdialog")
local lfs = require("libs/libkoreader-lfs")
local LuaSettings = require("luasettings")
local logger = require("logger")
local PathChooser = require("ui/widget/pathchooser")
local ProgressbarDialog = require("ui/widget/progressbardialog")
local ReadCollection = require("readcollection")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local util = require("util")
local _ = require("gettext")
local T = ffiUtil.template
local unpack = unpack or table.unpack

local CollectionsHelper = WidgetContainer:extend{
    name = "collectionshelper",
    scan_batch_size = 120,
    rows_per_page = 9,
    settings_file = DataStorage:getSettingsDir() .. "/collectionshelper.lua",
}

local function isDictionaryPath(path)
    local normalized = "/" .. path:lower():gsub("\\", "/") .. "/"
    return normalized:find("/.kobo/dict/", 1, true)
        or normalized:find("/.kobo/custom-dict/", 1, true)
        or normalized:find("/.adds/koreader/data/dict/", 1, true)
        or normalized:find("/.adds/koreader/data/dictionaries/", 1, true)
end

local function isDictionaryFile(filename)
    return filename:lower():match("^dicthtml[%-%._]") ~= nil
end

function CollectionsHelper:init()
    self.settings = LuaSettings:open(self.settings_file)
    self.diagnostic_log_path = DataStorage:getSettingsDir() .. "/collectionshelper-crash.log"
    self.koreader_crash_log_path = DataStorage:getDataDir() .. "/crash.log"
    self:writeDiagnostic("INFO", "plugin initialized")
    self:logBattery("plugin initialized")
    self.ui.menu:registerToMainMenu(self)
end

function CollectionsHelper:logBattery(context)
    if not Device:hasBattery() then
        return
    end
    local ok, capacity, charging = pcall(function()
        local power_device = Device:getPowerDevice()
        return power_device:getCapacity(), power_device:isCharging()
    end)
    if ok then
        self:writeDiagnostic("BATTERY", context .. ": " .. tostring(capacity)
            .. "%, charging=" .. tostring(charging))
    else
        self:writeDiagnostic("BATTERY", context .. ": unavailable (" .. tostring(capacity) .. ")")
    end
end

function CollectionsHelper:addToMainMenu(menu_items)
    menu_items.collections_helper = {
        text = _("Collection Manager"),
        callback = self:guard("open Collection Manager", function()
            self:showHome()
        end),
    }
end

function CollectionsHelper:getScanFolders()
    return self.settings:readSetting("scan_folders", {})
end

function CollectionsHelper:saveScanFolders(folders)
    self.settings:saveSetting("scan_folders", folders)
    self.settings:flush()
end

function CollectionsHelper:saveBookCache(books)
    local cache = {}
    for _, book in ipairs(books) do
        table.insert(cache, {
            file = book.file,
            text = book.text,
            filename = book.filename,
            directory = book.directory,
        })
    end
    self.settings:saveSetting("book_cache", cache)
    self.settings:flush()
end

function CollectionsHelper:showMatrixOpenOptions()
    local cache = self.settings:readSetting("book_cache", {})
    if #cache == 0 then
        self:openMatrix()
        return
    end
    local dialog
    dialog = ButtonDialog:new{
        title = _("Open book list"),
        buttons = {
            {{ text = _("Open cached list"), callback = self:guard("open cached book list", function()
                UIManager:close(dialog)
                self:openCachedMatrix(cache)
            end) }},
            {{ text = _("Refresh folder scan"), callback = self:guard("refresh book scan", function()
                UIManager:close(dialog)
                self:openMatrix()
            end) }},
            {{ text = _("Cancel"), id = "close", callback = function() UIManager:close(dialog) end }},
        },
        width = Device.screen:getWidth() - Device.screen:scaleBySize(24),
        dismissable = true,
    }
    UIManager:show(dialog)
end

function CollectionsHelper:showHome()
    self:logBattery("plugin opened")
    if #self:getScanFolders() == 0 then
        self:showSetup()
        return
    end
    local dialog
    dialog = ButtonDialog:new{
        title = _("Collection Manager"),
        buttons = {
            {{ text = _("Manage Books Collection"), callback = self:guard("start matrix", function()
                UIManager:close(dialog)
                local folders = self:getScanFolders()
                if #folders == 0 then
                    self:showSetup()
                    return
                end
                self:showMatrixOpenOptions()
            end) }},
            {{ text = _("Setup Scan Folders"), callback = self:guard("open scan setup", function()
                UIManager:close(dialog)
                self:showSetup()
            end) }},
            {{ text = _("Crash Logs"), callback = self:guard("show diagnostics", function()
                UIManager:close(dialog)
                self:showDiagnostics()
            end) }},
            {{ text = _("Close"), id = "close", callback = function() UIManager:close(dialog) end }},
        },
        width = math.min(Device.screen:getWidth() - Device.screen:scaleBySize(24), Device.screen:scaleBySize(480)),
        dismissable = true,
    }
    UIManager:show(dialog)
end

function CollectionsHelper:showSetup()
    local folders = self:getScanFolders()
    local buttons = {}
    table.insert(buttons, {{ text = _("Add folder…"), callback = self:guard("choose scan folder", function()
        UIManager:show(PathChooser:new{
            path = Device.home_dir,
            select_directory = true,
            select_file = false,
            onConfirm = self:guard("add scan folder", function(path)
                local canonical = ffiUtil.realpath(path) or path
                local current = self:getScanFolders()
                for _, folder in ipairs(current) do
                    if (ffiUtil.realpath(folder) or folder) == canonical then
                        self:showSetup()
                        UIManager:show(InfoMessage:new{ text = _("That folder is already selected.") })
                        return
                    end
                end
                table.insert(current, canonical)
                table.sort(current, function(a, b) return a:lower() < b:lower() end)
                self:saveScanFolders(current)
                self:writeDiagnostic("INFO", "scan folder added " .. canonical)
                self:showSetup()
            end),
        })
    end) }})

    if #folders == 0 then
        table.insert(buttons, {{ text = _("No folders selected"), enabled = false }})
    else
        for index, folder in ipairs(folders) do
            local folder_index = index
            table.insert(buttons, {{ text = T(_("Remove: %1"), folder), callback = self:guard("remove scan folder", function()
                local updated = self:getScanFolders()
                table.remove(updated, folder_index)
                self:saveScanFolders(updated)
                self:writeDiagnostic("INFO", "scan folder removed " .. folder)
                self:showSetup()
            end) }})
        end
    end
    table.insert(buttons, {{ text = _("Done"), id = "close", callback = function()
        UIManager:close(self.setup_dialog)
        self.setup_dialog = nil
        if #self:getScanFolders() > 0 then
            self:openMatrix()
        end
    end }})
    if self.setup_dialog then
        UIManager:close(self.setup_dialog)
    end
    self.setup_dialog = ButtonDialog:new{
        title = _("Folders to scan"),
        buttons = buttons,
        width = Device.screen:getWidth() - Device.screen:scaleBySize(24),
        dismissable = true,
    }
    UIManager:show(self.setup_dialog)
end

function CollectionsHelper:writeDiagnostic(context, message)
    local timestamp = os.date("%Y-%m-%d %H:%M:%S")
    local line = timestamp .. " [" .. context .. "] " .. tostring(message) .. "\n"
    local ok, err = pcall(function()
        local current_size = lfs.attributes(self.diagnostic_log_path, "size") or 0
        if current_size > 65536 then
            os.rename(self.diagnostic_log_path, self.diagnostic_log_path .. ".old")
        end
        local file, open_error = io.open(self.diagnostic_log_path, "a")
        if not file then
            error(open_error or "could not open plugin diagnostic log")
        end
        file:write(line)
        file:close()
    end)
    if not ok then
        logger.err("Collections Helper could not write diagnostics:", err)
    end
end

function CollectionsHelper:recordCrash(context, traceback)
    self:writeDiagnostic("ERROR " .. context, traceback)
    logger.err("Collections Helper failure in", context, traceback)
end

function CollectionsHelper:guard(context, callback)
    return function(...)
        local args = { ... }
        local ok, result = xpcall(function()
            return callback(unpack(args))
        end, function(err)
            return debug.traceback(tostring(err), 2)
        end)
        if not ok then
            self:recordCrash(context, result)
            if self.scan_dialog then
                pcall(function() UIManager:close(self.scan_dialog) end)
                self.scan_dialog = nil
            end
            UIManager:show(InfoMessage:new{
                text = T(_("Collections Helper hit an error. Details were logged to %1"), self.diagnostic_log_path),
            })
            return true
        end
        return result
    end
end

function CollectionsHelper:showDiagnostics()
    local function read_log_tail(path)
        local file = io.open(path, "r")
        if not file then
            return _("(not found)")
        end
        local size = file:seek("end") or 0
        local start = math.max(0, size - 6000)
        file:seek("set", start)
        local content = file:read("*a") or ""
        file:close()
        if start > 0 then
            content = _("… earlier log lines omitted …\n") .. content
        end
        return content == "" and _("(empty)") or content
    end
    local plugin_log = read_log_tail(self.diagnostic_log_path)
    local koreader_log = read_log_tail(self.koreader_crash_log_path)
    UIManager:show(InfoMessage:new{
        text = T(_("Plugin log (%1):\n%2\n\nKOReader crash log (%3):\n%4\n\nConnect the Kobo over USB to copy either file."),
            self.diagnostic_log_path, plugin_log, self.koreader_crash_log_path, koreader_log),
        height = Device.screen:getHeight() - Device.screen:scaleBySize(80),
    })
end

function CollectionsHelper:getStorageRoots()
    local roots = {}
    local seen = {}
    local function add_root(path)
        if type(path) ~= "string" or path == "" then
            return
        end
        local real_path = ffiUtil.realpath(path) or path
        if not seen[real_path] then
            seen[real_path] = true
            table.insert(roots, real_path)
        end
    end

    for _, path in ipairs(self:getScanFolders()) do
        add_root(path)
    end
    return roots
end

function CollectionsHelper:scanBooks(on_done)
    local roots = self:getStorageRoots()
    if #roots == 0 then
        on_done({}, 0, 0)
        return
    end

    local books = {}
    local book_by_path = {}
    local visited_dirs = {}
    local skipped_dirs = 0
    local scanned_entries = 0
    self:writeDiagnostic("INFO", "storage scan started")
    self:logBattery("scan started")
    local scan_dialog = ProgressbarDialog:new{
        title = _("Scanning book storage"),
        subtitle = _("Checking internal storage and SD card…"),
        dismissable = false,
    }
    self.scan_dialog = scan_dialog
    scan_dialog:show()

    local last_progress_update = os.time()
    local function update_scan_status()
        local now = os.time()
        if now - last_progress_update < 2 then
            return
        end
        last_progress_update = now
        UIManager:close(scan_dialog)
        scan_dialog = ProgressbarDialog:new{
            title = _("Scanning book storage"),
            subtitle = T(_("Scanned %1 entries; found %2 books."), scanned_entries, #books),
            dismissable = false,
        }
        self.scan_dialog = scan_dialog
        scan_dialog:show()
    end

    local function run_scan()
        local task = coroutine.create(function()
            local function scan_directory(path)
                local canonical = ffiUtil.realpath(path) or path
                if visited_dirs[canonical] then
                    return
                end
                visited_dirs[canonical] = true
                local ok, iterator, directory_state = pcall(lfs.dir, path)
                if not ok or not iterator then
                    skipped_dirs = skipped_dirs + 1
                    return
                end
                for entry in iterator, directory_state do
                    if entry ~= "." and entry ~= ".." then
                        scanned_entries = scanned_entries + 1
                        local child_path = path .. "/" .. entry
                        local attr_ok, attr = pcall(lfs.attributes, child_path)
                        if not attr_ok or not attr then
                            skipped_dirs = skipped_dirs + 1
                        elseif attr.mode == "directory" then
                            if not isDictionaryPath(child_path) then
                                scan_directory(child_path)
                            end
                        elseif attr.mode == "file" and not isDictionaryPath(child_path)
                                and not isDictionaryFile(entry) then
                            local is_image = DocumentRegistry:isImageFile(entry)
                            local providers_ok, providers = pcall(DocumentRegistry.getProviders, DocumentRegistry, entry)
                            if not is_image and providers_ok and providers and #providers > 0
                                    and util.getScriptType(entry) == nil then
                                local real_file = ffiUtil.realpath(child_path) or child_path
                                if not book_by_path[real_file] then
                                    book_by_path[real_file] = true
                                    local display_title
                                    if self.ui.bookinfo then
                                        local title_ok, properties = pcall(
                                            self.ui.bookinfo.getDocProps,
                                            self.ui.bookinfo,
                                            real_file
                                        )
                                        if title_ok and properties then
                                            display_title = properties.display_title or properties.title
                                        end
                                    end
                                    if not display_title or display_title == "" then
                                        display_title = entry:gsub("%.[^%.]+$", "")
                                    end
                                    table.insert(books, {
                                        file = real_file,
                                        text = display_title,
                                        filename = entry,
                                        directory = path,
                                    })
                                end
                            end
                        end
                        if scanned_entries % self.scan_batch_size == 0 then
                            self:writeDiagnostic("INFO", T(_("scan progress: %1 entries, %2 books"), scanned_entries, #books))
                            coroutine.yield()
                        end
                    end
                end
            end

            for _, root in ipairs(roots) do
                self:writeDiagnostic("INFO", "scanning storage root " .. root)
                scan_directory(root)
            end
        end)

        local function resume_scan()
            local ok, err = coroutine.resume(task)
            if not ok then
                skipped_dirs = skipped_dirs + 1
                self:recordCrash("storage scan", debug.traceback(task, tostring(err)))
            end
            if coroutine.status(task) == "suspended" and ok then
                update_scan_status()
                UIManager:nextTick(self:guard("scan resume", resume_scan))
                return
            end

            UIManager:close(scan_dialog)
            self.scan_dialog = nil
            table.sort(books, function(a, b)
                local left = a.text:lower()
                local right = b.text:lower()
                if left == right then
                    return a.directory:lower() < b.directory:lower()
                end
                return left < right
            end)
            self:writeDiagnostic("INFO", T(_("storage scan finished: %1 entries, %2 books, %3 skipped"),
                scanned_entries, #books, skipped_dirs))
            self:logBattery("scan finished")
            self:saveBookCache(books)
            self:guard("finish storage scan", function()
                on_done(books, skipped_dirs, scanned_entries)
            end)()
        end
        UIManager:nextTick(self:guard("scan resume", resume_scan))
    end

    run_scan()
end

function CollectionsHelper:openMatrix()
    self:scanBooks(function(books, skipped_dirs, scanned_entries)
        self:showMatrixWithBooks(books, skipped_dirs, scanned_entries)
    end)
end

function CollectionsHelper:openCachedMatrix(books)
    self:showMatrixWithBooks(books, 0, #books)
end

function CollectionsHelper:showMatrixWithBooks(books, skipped_dirs, scanned_entries)
    self.books = books
    self.skipped_dirs = skipped_dirs
    self.scanned_entries = scanned_entries
    self:prepareMatrixState()
    self.book_offset = 1
    self.collection_offset = 1
    self:showMatrixPage()
    if skipped_dirs > 0 then
        UIManager:show(InfoMessage:new{
            text = T(_("Matrix ready. Skipped %1 inaccessible folders."), skipped_dirs),
        })
    elseif #books == 0 then
        UIManager:show(InfoMessage:new{ text = _("No supported books found in selected folders.") })
    end
end

function CollectionsHelper:prepareMatrixState()
    self.collections = {}
    self.original_membership = {}
    self.staged_membership = {}
    self.new_collections = {}

    for name in pairs(ReadCollection.coll) do
        table.insert(self.collections, name)
    end
    table.sort(self.collections, function(a, b)
        local order_a = ReadCollection.coll_settings[a].order or 0
        local order_b = ReadCollection.coll_settings[b].order or 0
        if order_a == order_b then
            return a:lower() < b:lower()
        end
        return order_a < order_b
    end)

    local name_counts = {}
    for _, book in ipairs(self.books) do
        name_counts[book.text] = (name_counts[book.text] or 0) + 1
    end
    for _, book in ipairs(self.books) do
        book.label = book.text
        if name_counts[book.text] > 1 then
            book.label = book.text .. "\n" .. book.filename .. " — " .. book.directory
        end
        local membership = ReadCollection:getCollectionsWithFile(book.file)
        self.original_membership[book.file] = util.tableDeepCopy(membership)
        self.staged_membership[book.file] = util.tableDeepCopy(membership)
    end
    self.active_filter = { kind = "all" }
    self.hidden_collections = {}
    self:refreshVisibleBooks()
end

function CollectionsHelper:refreshVisibleBooks()
    self.visible_books = {}
    self:refreshVisibleCollections()
    local filter = self.active_filter or { kind = "all" }
    for _, book in ipairs(self.books) do
        local collection_count = 0
        for _ in pairs(self.original_membership[book.file] or {}) do
            collection_count = collection_count + 1
        end
        local include = filter.kind == "all"
        if filter.kind == "none" then
            include = collection_count == 0
        elseif filter.kind == "fewer_than" then
            include = collection_count < filter.count
        elseif filter.kind == "in_collections" then
            include = false
            for collection_name in pairs(filter.collections) do
                if self.original_membership[book.file]
                        and self.original_membership[book.file][collection_name] then
                    include = true
                    break
                end
            end
        end
        if include then
            table.insert(self.visible_books, book)
        end
    end
    self.book_offset = math.min(self.book_offset or 1, math.max(1, #self.visible_books))
end

function CollectionsHelper:refreshVisibleCollections()
    self.visible_collections = {}
    for _, collection_name in ipairs(self.collections) do
        if not self.hidden_collections or not self.hidden_collections[collection_name] then
            table.insert(self.visible_collections, collection_name)
        end
    end
    self.collection_offset = math.min(self.collection_offset or 1, math.max(1, #self.visible_collections))
end

function CollectionsHelper:showFilterDialog()
    local current_filter = self.active_filter or { kind = "all" }
    local filter_name = current_filter.kind == "all" and _("All books")
        or current_filter.kind == "none" and _("Books with no collections")
        or current_filter.kind == "in_collections" and _("Books in selected collections")
        or T(_("Books with fewer than %1 collections"), current_filter.count)
    local dialog
    dialog = ButtonDialog:new{
        title = T(_("Filter books — current: %1"), filter_name),
        buttons = {
            {{ text = _("All books"), callback = function()
                self.active_filter = { kind = "all" }
                self.hidden_collections = {}
                self.book_offset = 1
                self:refreshVisibleBooks()
                UIManager:close(dialog)
                self:showMatrixPage()
            end }},
            {{ text = _("Books with no collections"), callback = function()
                self.active_filter = { kind = "none" }
                self.hidden_collections = {}
                self.book_offset = 1
                self:refreshVisibleBooks()
                UIManager:close(dialog)
                self:showMatrixPage()
            end }},
            {{ text = _("Books in selected collections"), callback = function()
                UIManager:close(dialog)
                self:showCollectionSelectionDialog()
            end }},
            {{ text = _("Books with fewer than…"), callback = function()
                UIManager:close(dialog)
                self:showCollectionCountFilter()
            end }},
            {{ text = _("Back"), id = "close", callback = function() UIManager:close(dialog) end }},
        },
        width = Device.screen:getWidth() - Device.screen:scaleBySize(24),
        dismissable = true,
    }
    UIManager:show(dialog)
end

function CollectionsHelper:showCollectionSelectionDialog()
    local selected = {}
    if self.active_filter and self.active_filter.kind == "in_collections" then
        selected = util.tableDeepCopy(self.active_filter.collections)
    end
    local dialog
    local function rebuild_dialog()
        local buttons = {}
        for collection_index, collection_name in ipairs(self.collections) do
            local name = collection_name
            local shown_name = name == ReadCollection.default_collection_name and _("Favorites") or name
            table.insert(buttons, {{
                text = (selected[name] and "[x] " or "[ ] ") .. shown_name,
                callback = function()
                    selected[name] = not selected[name] or nil
                    rebuild_dialog()
                end,
                hold_callback = function()
                    UIManager:show(InfoMessage:new{ text = name })
                end,
            }})
        end
        if #self.collections == 0 then
            table.insert(buttons, {{ text = _("No collections available"), enabled = false }})
        end
        table.insert(buttons, {
            { text = _("Apply"), callback = function()
                if not next(selected) then
                    UIManager:show(InfoMessage:new{ text = _("Select at least one collection.") })
                    return
                end
                self.active_filter = { kind = "in_collections", collections = util.tableDeepCopy(selected) }
                self.hidden_collections = util.tableDeepCopy(selected)
                self.book_offset = 1
                self.collection_offset = 1
                self:refreshVisibleBooks()
                UIManager:close(dialog)
                self:showMatrixPage()
            end },
            { text = _("Cancel"), id = "close", callback = function() UIManager:close(dialog) end },
        })
        if dialog then
            UIManager:close(dialog)
        end
        dialog = ButtonDialog:new{
            title = _("Choose collections to filter by and hide"),
            buttons = buttons,
            width = Device.screen:getWidth() - Device.screen:scaleBySize(24),
            dismissable = true,
        }
        UIManager:show(dialog)
    end
    rebuild_dialog()
end

function CollectionsHelper:showCollectionCountFilter()
    local dialog
    dialog = InputDialog:new{
        title = _("Show books with fewer than this many collections"),
        input_hint = _("Enter a positive number"),
        buttons = {{
            {
                text = _("Cancel"),
                id = "close",
                callback = function() UIManager:close(dialog) end,
            },
            {
                text = _("Apply"),
                is_enter_default = true,
                callback = self:guard("apply collection count filter", function()
                    local count = tonumber(util.trim(dialog:getInputText()))
                    if not count or count < 1 or count % 1 ~= 0 then
                        UIManager:show(InfoMessage:new{ text = _("Enter a positive whole number.") })
                        return
                    end
                    UIManager:close(dialog)
                    self.active_filter = { kind = "fewer_than", count = count }
                    self.hidden_collections = {}
                    self.book_offset = 1
                    self:refreshVisibleBooks()
                    self:showMatrixPage()
                end),
            },
        }},
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function CollectionsHelper:getVisibleColumnCount()
    local screen_width = Device.screen:getWidth()
    local dialog_width = screen_width - Device.screen:scaleBySize(24)
    local content_width = dialog_width - Device.screen:scaleBySize(44)
    local target_book_width = math.floor(content_width * 0.30)
    local cell_width = Device.screen:scaleBySize(56)
    local spacing = Device.screen:scaleBySize(2)
    local remaining = content_width - target_book_width - spacing * 4
    return math.max(1, math.floor(remaining / (cell_width + spacing))), cell_width, dialog_width
end

function CollectionsHelper:showMatrixPage()
    if self.matrix_dialog then
        UIManager:close(self.matrix_dialog)
        self.matrix_dialog = nil
    end

    local visible_columns, cell_width, dialog_width = self:getVisibleColumnCount()
    local last_book = math.min(#self.visible_books, self.book_offset + self.rows_per_page - 1)
    local last_collection = math.min(#self.visible_collections, self.collection_offset + visible_columns - 1)
    local page_count = math.max(1, math.ceil(#self.visible_books / self.rows_per_page))
    local column_page_count = math.max(1, math.ceil(#self.visible_collections / visible_columns))
    local title = T(_("Collection Manager — books %1/%2, collections %3/%4"),
        math.ceil(self.book_offset / self.rows_per_page), page_count,
        math.ceil(self.collection_offset / visible_columns), column_page_count)
    local buttons = {}
    table.insert(buttons, {
        { text = "≪", font_size = 18, enabled = self.collection_offset > 1,
            callback = self:guard("jump to first collection", function()
                self.collection_offset = 1
                self:showMatrixPage()
            end) },
        { text = "←", font_size = 18, enabled = self.collection_offset > 1,
            callback = self:guard("move to previous collections", function()
                self.collection_offset = math.max(1, self.collection_offset - visible_columns)
                self:showMatrixPage()
            end) },
        { text = "→", font_size = 18, enabled = self.collection_offset + visible_columns <= #self.visible_collections,
            callback = self:guard("move to next collections", function()
                self.collection_offset = self.collection_offset + visible_columns
                self:showMatrixPage()
            end) },
        { text = "≫", font_size = 18, enabled = self.collection_offset + visible_columns <= #self.visible_collections,
            callback = self:guard("jump to last collection", function()
                self.collection_offset = math.floor((#self.visible_collections - 1) / visible_columns) * visible_columns + 1
                self:showMatrixPage()
            end) },
        { text = "↑", font_size = 18, enabled = self.book_offset > 1,
            callback = self:guard("move to previous books", function()
                self.book_offset = math.max(1, self.book_offset - self.rows_per_page)
                self:showMatrixPage()
            end) },
        { text = "↓", font_size = 18, enabled = self.book_offset + self.rows_per_page <= #self.visible_books,
            callback = self:guard("move to next books", function()
                self.book_offset = self.book_offset + self.rows_per_page
                self:showMatrixPage()
            end) },
    })

    table.insert(buttons, {
        { text = _("Filter"), callback = self:guard("open book filters", function() self:showFilterDialog() end) },
        { text = _("+ Collection"), callback = self:guard("open add collection dialog", function() self:showNewCollectionDialog() end) },
        { text = _("Save"), callback = self:guard("save matrix changes", function() self:saveMatrixChanges() end) },
        { text = _("Cancel"), callback = self:guard("cancel matrix changes", function() self:cancelMatrixChanges() end) },
    })

    local header = {{ text = _("Book"), height = Device.screen:scaleBySize(38), align = "left", font_size = 16 }}
    for collection_index = self.collection_offset, last_collection do
        local name = self.visible_collections[collection_index]
        local shown_name = name == ReadCollection.default_collection_name and _("Favorites") or name
        table.insert(header, {
            text = shown_name,
            width = cell_width,
            height = Device.screen:scaleBySize(38),
            font_size = 14,
            callback = function() end,
            hold_callback = self:guard("show full collection name", function()
                UIManager:show(InfoMessage:new{ text = shown_name })
            end),
        })
    end
    table.insert(buttons, header)

    if #self.visible_books == 0 then
        local empty_text = #self.books == 0 and _("No supported books found") or _("No books match this filter")
        table.insert(buttons, {{ text = empty_text,
            height = Device.screen:scaleBySize(52), align = "left", callback = function() end }})
    end

    for book_index = self.book_offset, last_book do
        local book = self.visible_books[book_index]
        local has_membership = next(self.original_membership[book.file]) ~= nil
        local label = (has_membership and "  " or "! ") .. book.label
        local row = {{
            text = label,
            height = Device.screen:scaleBySize(48),
            align = "left",
            font_size = 16,
        }}
        for collection_index = self.collection_offset, last_collection do
            local collection_name = self.visible_collections[collection_index]
            local file = book.file
            local selected_collection = collection_name
            local row_index = book_index
            local column_index = collection_index
            table.insert(row, {
                text = "□",
                checked_func = function()
                    return self.staged_membership[file][selected_collection] == true
                end,
                checkmark = "✓",
                width = cell_width,
                height = Device.screen:scaleBySize(48),
                font_size = 18,
                callback = self:guard("stage collection membership", function()
                    self:writeDiagnostic("INFO", T(_("staging membership at book row %1, collection column %2"), row_index, column_index))
                    self.staged_membership[file][selected_collection] = not self.staged_membership[file][selected_collection] or nil
                end),
            })
        end
        table.insert(buttons, row)
    end

    self.matrix_dialog = ButtonDialog:new{
        title = title,
        title_align = "center",
        buttons = buttons,
        width = dialog_width,
        rows_per_page = self.rows_per_page + 3,
        dismissable = false,
    }
    UIManager:show(self.matrix_dialog)
end

function CollectionsHelper:showNewCollectionDialog()
    local dialog
    dialog = InputDialog:new{
        title = _("Add collection column"),
        input_hint = _("Collection name"),
        buttons = {{
            {
                text = _("Cancel"),
                id = "close",
                callback = self:guard("cancel add collection", function()
                    UIManager:close(dialog)
                end),
            },
            {
                text = _("Add"),
                is_enter_default = true,
                callback = self:guard("create collection column", function()
                    local name = util.trim(dialog:getInputText())
                    if name == "" then
                        UIManager:show(InfoMessage:new{ text = _("Enter a collection name.") })
                        return
                    end
                    for _, existing in ipairs(self.collections) do
                        if existing:lower() == name:lower() then
                            UIManager:show(InfoMessage:new{ text = _("A collection with that name already exists.") })
                            return
                        end
                    end
                    UIManager:close(dialog)
                    table.insert(self.collections, name)
                    self.new_collections[name] = true
                    for _, book in ipairs(self.books) do
                        self.original_membership[book.file][name] = nil
                        self.staged_membership[book.file][name] = nil
                    end
                    local visible_columns = self:getVisibleColumnCount()
                    self:refreshVisibleCollections()
                    self.collection_offset = math.floor((#self.visible_collections - 1) / visible_columns) * visible_columns + 1
                    self:showMatrixPage()
                end),
            },
        }},
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function CollectionsHelper:saveMatrixChanges()
    self:logBattery("save started")
    for name in pairs(self.new_collections) do
        if not ReadCollection.coll[name] then
            ReadCollection:addCollection(name)
        end
    end
    for _, book in ipairs(self.books) do
        ReadCollection:addRemoveItemMultiple(book.file, self.staged_membership[book.file])
    end
    ReadCollection:write()
    self:saveBookCache(self.books)
    self.new_collections = {}
    self.hidden_collections = {}
    self.active_filter = { kind = "all" }
    self.book_offset = 1
    for _, book in ipairs(self.books) do
        local membership = ReadCollection:getCollectionsWithFile(book.file)
        self.original_membership[book.file] = util.tableDeepCopy(membership)
        self.staged_membership[book.file] = util.tableDeepCopy(membership)
    end
    self:refreshVisibleBooks()
    self:showMatrixPage()
    UIManager:show(InfoMessage:new{ text = _("Collection changes saved.") })
    self:logBattery("save finished")
end

function CollectionsHelper:cancelMatrixChanges()
    self:logBattery("changes cancelled")
    if self.matrix_dialog then
        UIManager:close(self.matrix_dialog)
        self.matrix_dialog = nil
    end
    self.books = nil
    self.collections = nil
    self.original_membership = nil
    self.staged_membership = nil
    self.new_collections = nil
end

return CollectionsHelper

