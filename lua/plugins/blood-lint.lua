local function root(path)
  -- Cached packages are resolved by the project that installed them.
  path = path == 0 and vim.api.nvim_buf_get_name(0) or path
  path = path:match("^(.-)/%.blood/pkgs/") or path
  return vim.fs.root(path, "workspace.blood") or vim.fs.root(path, "package.blood")
end

-- Whole-definition findings (e.g. large_copy_struct) have a symbol but no span.
local function definition(lines, symbol)
  local name = vim.pesc(symbol:match("[^.]+$"))
  for i, line in ipairs(lines) do
    for _, kind in ipairs({ "struct", "enum", "fn", "trait", "service", "const" }) do
      local col = line:match("%f[%w_]" .. kind .. "%s+()" .. name .. "%f[^%w_]")
      if col then
        return i, col
      end
    end
  end
  return 1, 1
end

local function diagnostics(report, buf, cwd, files)
  local result = {}
  local current = buf and vim.api.nvim_buf_get_name(buf)
  for _, d in ipairs(report.diagnostics) do
    if d.stage == "lint" then
      local span = d.span ~= vim.NIL and d.span
      local file = span and span.file or (files and files[d.symbol])
      local path = file and vim.fs.abspath(vim.fs.joinpath(cwd, file)) or current
      if not current or path == current then
        local line, col = 1, 1
        if span then
          line, col = span.line, span.col
        elseif path then
          local lines = buf and vim.api.nvim_buf_get_lines(buf, 0, -1, false)
            or (vim.fn.filereadable(path) == 1 and vim.fn.readfile(path) or {})
          line, col = definition(lines, d.symbol)
        end
        local message = d.message
        if type(d.fix) == "string" and d.fix ~= "" then
          message = message .. "\n" .. d.fix
        end
        table.insert(result, {
          filename = path,
          lnum = line - 1,
          col = col - 1,
          source = "blood lint",
          severity = d.severity == "Error" and vim.diagnostic.severity.ERROR or vim.diagnostic.severity.WARN,
          code = d.code,
          message = message,
        })
      end
    end
  end
  return result
end

-- Share the per-file linter's namespace so opening a dependency replaces its
-- project diagnostics instead of adding a second copy.
local projects = {}
local function project(cwd, interactive)
  if not cwd then
    return vim.notify("No Blood package found", vim.log.levels.WARN)
  end
  local previous = projects[cwd] or {}
  local buffers = {}
  projects[cwd] = buffers
  local function run(args, done)
    vim.system(
      args,
      { cwd = cwd, text = true },
      vim.schedule_wrap(function(res)
        if projects[cwd] ~= buffers then
          return
        end
        local ok, data = pcall(vim.json.decode, res.stdout)
        if not ok or data.ok == false then
          projects[cwd] = previous
          if not interactive then
            return
          end
          return vim.notify(res.stderr ~= "" and res.stderr or res.stdout, vim.log.levels.ERROR)
        end
        done(data)
      end)
    )
  end
  run({ "blood", "lint", "--json" }, function(report)
    if not report.diagnostics then
      return vim.notify("Blood lint returned no diagnostics report", vim.log.levels.ERROR)
    end
    local function show(files)
      local items = {}
      local ns = require("lint").get_namespace("blood")
      local grouped = {}
      for _, d in ipairs(diagnostics(report, nil, cwd, files)) do
        if d.filename then
          local buf = vim.fn.bufadd(d.filename)
          grouped[buf] = grouped[buf] or {}
          table.insert(grouped[buf], d)
        end
        table.insert(items, {
          filename = d.filename,
          lnum = d.lnum + 1,
          col = d.col + 1,
          type = d.severity == vim.diagnostic.severity.ERROR and "E" or "W",
          text = "[" .. d.code .. "] " .. d.message,
        })
      end
      for buf in pairs(previous) do
        if not grouped[buf] and vim.api.nvim_buf_is_valid(buf) then
          vim.diagnostic.reset(ns, buf)
        end
      end
      for buf, entries in pairs(grouped) do
        buffers[buf] = true
        if not vim.bo[buf].modified then
          vim.diagnostic.set(ns, buf, entries)
        end
      end
      if not interactive then
        return
      end
      vim.fn.setqflist({}, " ", { title = "Blood lint", items = items })
      if #items == 0 then
        vim.notify("Blood lint: no findings")
      else
        require("trouble").open({ mode = "diagnostics", filter = {} })
      end
    end
    for _, d in ipairs(report.diagnostics or {}) do
      if d.span == vim.NIL then
        return run({ "blood", "map", "--all", "--names", "--json" }, function(symbols)
          local files = {}
          for _, symbol in ipairs(symbols) do
            files[symbol.name] = symbol.file
          end
          show(files)
        end)
      end
    end
    show({})
  end)
end

return {
  "mfussenegger/nvim-lint",
  init = function()
    vim.api.nvim_create_user_command("BloodLint", function()
      project(root(0) or root(vim.fn.getcwd()), true)
    end, { desc = "List Blood lint findings including dependencies" })
    vim.api.nvim_create_autocmd("BufReadPost", {
      pattern = "*.blood",
      group = vim.api.nvim_create_augroup("BloodProjectLint", { clear = true }),
      callback = function(ev)
        local cwd = root(ev.file)
        if cwd and not projects[cwd] and vim.fn.executable("blood") == 1 then
          project(cwd, false)
        end
      end,
    })
  end,
  opts = function(_, opts)
    opts.linters_by_ft.blood = { "blood" }
    opts.linters.blood = {
      cmd = "blood",
      args = { "lint", "--json" },
      stdin = false,
      ignore_exitcode = true,
      condition = function(ctx)
        if vim.bo.modified or vim.fn.executable("blood") == 0 then
          return false
        end
        local cwd = root(ctx.filename)
        if not cwd then
          return false
        end
        require("lint").linters.blood.cwd = cwd
        return true
      end,
      parser = function(output, buf, cwd)
        local ok, report = pcall(vim.json.decode, output)
        return ok and report.diagnostics and diagnostics(report, buf, cwd) or {}
      end,
    }
  end,
}
