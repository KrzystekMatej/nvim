local bookmark_file = vim.fs.joinpath(vim.fn.stdpath("config"), "mini-files-bookmarks.json")

local function read_global_bookmarks()
  local stat, err, code = vim.uv.fs_stat(bookmark_file)
  if code == "ENOENT" then
    return {}
  end
  assert(stat, err)
  assert(stat.type == "file", "Expected a file at " .. bookmark_file)

  local bookmarks = vim.json.decode(table.concat(vim.fn.readfile(bookmark_file), "\n"))
  assert(type(bookmarks) == "table", "Expected a JSON object in " .. bookmark_file)
  for id, path in pairs(bookmarks) do
    assert(type(id) == "string" and id:match("^[A-Z]$") and type(path) == "string", "Invalid global bookmark")
  end
  return bookmarks
end

local function save_global_bookmark(id, path)
  -- Exclusive creation keeps two Neovim instances from overwriting each other's updates.
  local temp_file = bookmark_file .. ".tmp"
  local fd = assert(vim.uv.fs_open(temp_file, "wx", 384))
  local ok, err = pcall(function()
    assert(vim.uv.fs_close(fd))
    local bookmarks = read_global_bookmarks()
    bookmarks[id] = path
    assert(vim.fn.writefile({ vim.json.encode(bookmarks) }, temp_file, "s") == 0, "Could not write " .. temp_file)
    assert(vim.uv.fs_rename(temp_file, bookmark_file))
  end)
  if not ok then
    vim.uv.fs_unlink(temp_file)
    error(err, 0)
  end
end

local function register_global_bookmark(files, id, path)
  -- Callable bookmarks remain visible even if their directory is temporarily unavailable.
  files.set_bookmark(id, function()
    return path
  end)
end

local function load_global_bookmarks()
  local ok, bookmarks = pcall(read_global_bookmarks)
  if not ok then
    vim.notify("Could not read mini.files global bookmarks: " .. bookmarks, vim.log.levels.ERROR)
    return
  end

  local files = require("mini.files")
  for id, path in pairs(bookmarks) do
    register_global_bookmark(files, id, path)
  end
end

local function set_bookmark()
  local ok, id = pcall(vim.fn.getcharstr)
  if not ok or id == "" or id == "\3" or id == "\27" then
    return
  end

  local files = require("mini.files")
  local state = files.get_explorer_state()
  if not state then
    return
  end
  local path = state.branch[state.depth_focus]
  if id:match("^[A-Z]$") then
    local saved, err = pcall(save_global_bookmark, id, path)
    if not saved then
      vim.notify("Could not save mini.files global bookmark " .. id .. ": " .. err, vim.log.levels.ERROR)
      return
    end
    register_global_bookmark(files, id, path)
    vim.notify("(mini.files) Global bookmark " .. vim.inspect(id) .. " is set", vim.log.levels.INFO)
  else
    files.set_bookmark(id, path)
    vim.notify("(mini.files) Bookmark " .. vim.inspect(id) .. " is set", vim.log.levels.INFO)
  end
end

local function archive_error(message)
  vim.notify("(mini.files) " .. message, vim.log.levels.ERROR)
end

local function run_archive(command, directory, callback)
  local ok, err = pcall(
    vim.system,
    command,
    { cwd = directory, text = true },
    vim.schedule_wrap(function(result)
      if result.code == 0 then
        callback()
      else
        local detail = vim.trim((result.stderr or "") .. "\n" .. (result.stdout or ""))
        callback(detail ~= "" and detail or (command[1] .. " exited with code " .. result.code))
      end
    end)
  )
  if not ok then
    callback(tostring(err))
  end
end

local function archive_done(buf, message)
  -- Synchronize only when it won't apply or discard edits to the listing.
  local function has_pending_edits(other_buf)
    local clean_tick = vim.b[other_buf].mini_files_archive_clean_tick
    return clean_tick ~= nil and clean_tick ~= vim.api.nvim_buf_get_changedtick(other_buf)
  end

  if vim.api.nvim_get_current_buf() == buf and vim.api.nvim_get_mode().mode == "n" then
    if not vim.iter(vim.api.nvim_list_bufs()):any(has_pending_edits) then
      require("mini.files").synchronize()
    else
      message = message .. " (press = to refresh)"
    end
  end
  vim.notify("(mini.files) " .. message)
end

local function extract_zip(buf)
  local entry = require("mini.files").get_fs_entry(buf)
  if not entry or entry.fs_type ~= "file" or not entry.name:lower():match("%.zip$") then
    return archive_error("Put the cursor on a ZIP archive")
  end

  local directory = vim.fs.dirname(entry.path)
  local stem = entry.name:sub(1, -5)
  if stem == "" or stem == "." or stem == ".." then
    stem = entry.name .. "-extracted"
  end
  local destination = vim.fs.joinpath(directory, stem)
  local created, err, code = vim.uv.fs_mkdir(destination, 493)
  local suffix = 2
  while code == "EEXIST" do
    destination = vim.fs.joinpath(directory, ("%s (%d)"):format(stem, suffix))
    created, err, code = vim.uv.fs_mkdir(destination, 493)
    suffix = suffix + 1
  end
  if not created then
    return archive_error("Could not create extraction folder: " .. err)
  end

  -- Info-ZIP expands patterns in the archive argument even without a shell.
  local archive_pattern = "./" .. entry.name:gsub("([%[%*%?])", "[%1]")
  run_archive({ "unzip", "-n", "-q", archive_pattern, "-d", destination }, directory, function(extract_err)
    if extract_err then
      local cleaned = vim.fn.delete(destination, "rf") == 0
      return archive_error("Could not extract ZIP: " .. extract_err .. (cleaned and "" or "\nCheck " .. destination))
    end
    archive_done(buf, "Extracted to " .. vim.fs.basename(destination))
  end)
end

local function create_zip(buf, first, last)
  local files = require("mini.files")
  local entries = {}
  for line = first, last do
    local entry = files.get_fs_entry(buf, line)
    if not entry then
      return archive_error("Select entries that already exist on disk")
    end
    entries[#entries + 1] = entry
  end

  local entry = entries[1]
  local directory = vim.fs.dirname(entry.path)
  local stem = vim.fs.basename(directory)
  if #entries == 1 then
    stem = entry.fs_type == "directory" and entry.name or vim.fn.fnamemodify(entry.name, ":r")
  end
  local default_name = (stem ~= "" and stem or "archive") .. ".zip"

  vim.ui.input({ prompt = "ZIP filename: ", default = default_name }, function(name)
    if not name or name == "" then
      return
    end
    if name:find("[/\\]") or name == "." or name == ".." then
      return archive_error("Enter a ZIP filename without a directory path")
    end
    if not name:lower():match("%.zip$") then
      name = name .. ".zip"
    end

    local destination = vim.fs.joinpath(directory, name)
    local stat, stat_err, stat_code = vim.uv.fs_lstat(destination)
    if stat then
      return archive_error(name .. " already exists")
    elseif stat_code ~= "ENOENT" then
      return archive_error(stat_err)
    end

    local staging_dir, staging_err = vim.uv.fs_mkdtemp(vim.fs.joinpath(directory, ".mini-files-zip-XXXXXX"))
    if not staging_dir then
      return archive_error("Could not stage ZIP: " .. staging_err)
    end

    local staged_zip = vim.fs.joinpath(staging_dir, "archive.zip")
    local command = { "zip", "-r", "-q", "-y", "-MM", "-nw", staged_zip, "--" }
    for _, selected in ipairs(entries) do
      command[#command + 1] = "./" .. selected.name
    end

    run_archive(command, directory, function(zip_err)
      local err = zip_err
      if not err then
        -- Publish the complete ZIP without replacing an archive created while zip was running.
        local linked, link_err = vim.uv.fs_link(staged_zip, destination)
        if not linked then
          err = link_err
        end
      end
      vim.fn.delete(staging_dir, "rf")
      if err then
        return archive_error("Could not create ZIP: " .. err)
      end
      archive_done(buf, "Created " .. name)
    end)
  end)
end

return {
  "nvim-mini/mini.files",
  lazy = false,
  init = function()
    local group = vim.api.nvim_create_augroup("MiniFilesConfig", { clear = true })
    vim.api.nvim_create_autocmd("User", {
      group = group,
      pattern = "MiniFilesExplorerOpen",
      callback = load_global_bookmarks,
    })
    vim.api.nvim_create_autocmd("User", {
      group = group,
      pattern = "MiniFilesBufferUpdate",
      callback = function(event)
        local buf = event.data.buf_id
        vim.b[buf].mini_files_archive_clean_tick = vim.api.nvim_buf_get_changedtick(buf)
      end,
    })
    vim.api.nvim_create_autocmd("User", {
      group = group,
      pattern = "MiniFilesBufferCreate",
      callback = function(event)
        local buf = event.data.buf_id
        vim.keymap.set("n", "gZ", function()
          extract_zip(buf)
        end, { buffer = buf, desc = "Extract ZIP archive" })
        vim.keymap.set("n", "gz", function()
          local line = vim.fn.line(".")
          create_zip(buf, line, line)
        end, { buffer = buf, desc = "Create ZIP archive" })
        vim.keymap.set("x", "gz", function()
          local anchor, cursor = vim.fn.line("v"), vim.fn.line(".")
          vim.cmd.normal({ args = { "\27" }, bang = true })
          create_zip(buf, math.min(anchor, cursor), math.max(anchor, cursor))
        end, { buffer = buf, desc = "Create ZIP archive from selection" })

        vim.keymap.set("n", "m", set_bookmark, {
          buffer = buf,
          desc = "Set bookmark (uppercase is global)",
          nowait = true,
        })

        for _, mapping in ipairs(vim.api.nvim_buf_get_keymap(buf, "n")) do
          if mapping.lhs == "'" and mapping.callback then
            vim.keymap.set("n", "'", function()
              load_global_bookmarks()
              mapping.callback()
            end, { buffer = buf, desc = "Go to bookmark", nowait = true })
            break
          end
        end

        vim.keymap.set("n", "gy", function()
          local entry = require("mini.files").get_fs_entry()
          if entry then
            vim.fn.setreg("+", entry.path, "v")
          end
        end, { buffer = buf, desc = "Copy absolute path" })
      end,
    })
  end,
  keys = {
    {
      "<leader>e",
      function()
        require("mini.files").open(vim.api.nvim_buf_get_name(0), true)
      end,
      desc = "Open mini.files (directory of current file)",
    },
    {
      "<leader>E",
      function()
        require("mini.files").open(vim.uv.cwd(), true)
      end,
      desc = "Open mini.files (cwd)",
    },
    {
      "<leader>fm",
      function()
        require("mini.files").open(LazyVim.root(), true)
      end,
      desc = "Open mini.files (root)",
    },
  },
  opts = {
    options = {
      use_as_default_explorer = true,
    },
  },
}
