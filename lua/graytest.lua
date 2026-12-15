-- Run `gray test` for the current Grayscale buffer and show pass/fail marks in
-- the sign column at each test definition.
local M = {}

local ns = vim.api.nvim_create_namespace('graytest')
local group = vim.api.nvim_create_augroup('graytest', { clear = false })

local function ensure_hl()
  -- Define once; users/colorschemes can override later.
  vim.api.nvim_set_hl(0, 'GrayTestPass', { default = true, link = 'DiagnosticOk' })
  vim.api.nvim_set_hl(0, 'GrayTestFail', { default = true, link = 'DiagnosticError' })
end

local function clear(bufnr)
  vim.api.nvim_buf_clear_namespace(bufnr, ns, 0, -1)
end

local function collect_test_lines(bufnr)
  -- Map test name -> line (1-based) of its definition.
  -- Supports:
  --   #test
  --   fn name() { ... }
  -- and:
  --   #test fn name() { ... }
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local map = {}
  local pending_test = false
  for i, line in ipairs(lines) do
    if line:match('^%s*#test%b[]') or line:match('^%s*#test%s*$') or line:match('^%s*#test%s+') then
      -- Inline form: #test fn name(
      local inline = line:match('^%s*#test[^%S\n]*fn%s+([%a_][%w_]*)%s*%(')
      if inline then
        map[inline] = i
        pending_test = false
      else
        pending_test = true
      end
    end
    local fn_name = line:match('^%s*fn%s+([%a_][%w_]*)%s*%(')
    if fn_name then
      if pending_test then
        map[fn_name] = i
        pending_test = false
      elseif map[fn_name] == nil then
        -- Could be an inline #test fn parsed above; ignore plain fns.
      end
    elseif pending_test and not line:match('^%s*$') and not line:match('^%s*#') then
      -- Attribute attached to something unexpected; reset to avoid mis-mapping.
      pending_test = false
    end
  end
  return map
end

local function place(bufnr, line, ok, message)
  if not (bufnr and vim.api.nvim_buf_is_valid(bufnr) and line) then
    return
  end
  local text = ok and '✓' or '✗'
  local hl = ok and 'GrayTestPass' or 'GrayTestFail'
  pcall(vim.api.nvim_buf_set_extmark, bufnr, ns, line - 1, 0, {
    sign_text = text,
    sign_hl_group = hl,
    priority = 20,
    right_gravity = false,
  })
  if message and message ~= '' then
    pcall(vim.api.nvim_buf_set_extmark, bufnr, ns, line - 1, 0, {
      virt_text = { { ' ' .. message, ok and 'GrayTestPass' or 'GrayTestFail' } },
      virt_text_pos = 'eol',
      hl_mode = 'combine',
      priority = 20,
    })
  end
end

local function parse_results(output)
  -- Returns map[name] = { ok=bool, message=string|nil }
  local results = {}
  local current_fail = nil
  for _, line in ipairs(vim.split(output, '\n', { plain = true })) do
    -- Strip ANSI escape codes
    local clean = line:gsub('\27%[[%d;]*m', '')
    local pass_name = clean:match('^%s*✓%s+([%w_]+)%s*$')
    if pass_name then
      results[pass_name] = { ok = true }
      current_fail = nil
    else
      local fail_name = clean:match('^%s*✗%s+([%w_]+)%s*$')
      if fail_name then
        results[fail_name] = { ok = false }
        current_fail = fail_name
      else
        local fail_header = clean:match('^%s*FAIL%s+.*:([%w_]+)%s*$')
        if fail_header then
          current_fail = fail_header
          results[current_fail] = results[current_fail] or { ok = false }
        elseif current_fail then
          local msg = clean:match('^%s+([%a].*)$')
          if msg and not clean:match('^%s*FAIL%s') and not clean:match('^%s*Results:') then
            -- Keep the first meaningful message line (e.g. "assertion failed")
            if not results[current_fail].message then
              results[current_fail].message = vim.trim(msg)
            end
          end
        end
      end
    end
  end
  return results
end

function M.run(opts)
  opts = opts or {}
  local bufnr = vim.api.nvim_get_current_buf()
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == '' then
    vim.notify('gray test: buffer has no file name', vim.log.levels.WARN)
    return
  end
  if vim.bo[bufnr].filetype ~= 'gray' then
    vim.notify('gray test: not a Grayscale file', vim.log.levels.WARN)
    return
  end
  if vim.fn.executable('gray') ~= 1 then
    vim.notify('gray test: `gray` not found on PATH', vim.log.levels.ERROR)
    return
  end

  -- Save if modified so tests run against current contents.
  if vim.bo[bufnr].modified then
    vim.cmd('silent write')
  end

  ensure_hl()
  clear(bufnr)

  local test_lines = collect_test_lines(bufnr)
  local target = vim.fn.fnamemodify(name, ':p')
  local cmd = { 'gray', 'test', '--no-color', target }

  vim.notify('gray test: running…')
  vim.system(cmd, { text = true }, function(res)
    vim.schedule(function()
      if not vim.api.nvim_buf_is_valid(bufnr) then
        return
      end
      clear(bufnr)
      local output = ((res.stdout or '') .. '\n' .. (res.stderr or ''))
      local results = parse_results(output)

      local passed, failed, placed = 0, 0, 0
      for tname, r in pairs(results) do
        local lnum = test_lines[tname]
        if lnum then
          place(bufnr, lnum, r.ok, r.ok and nil or r.message)
          placed = placed + 1
        end
        if r.ok then
          passed = passed + 1
        else
          failed = failed + 1
        end
      end

      -- If we couldn't parse any per-test result but the command failed, show a notice.
      if placed == 0 then
        local combined = vim.trim(output)
        if combined ~= '' then
          -- Likely a compile error / no tests. Show as diagnostic-style notification.
          local level = (res.code == 0) and vim.log.levels.INFO or vim.log.levels.ERROR
          vim.notify('gray test:\n' .. combined, level)
          return
        end
      end

      local summary = string.format('gray test: %d passed, %d failed', passed, failed)
      local level = (failed > 0) and vim.log.levels.WARN or vim.log.levels.INFO
      vim.notify(summary, level)
    end)
  end)
end

return M
