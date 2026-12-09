-- ┌─────────────────────────┐
-- │ Markdown filetype config │
-- └─────────────────────────┘

-- Enable spelling and soft wrapping for prose.
vim.cmd('setlocal spell wrap linebreak breakindent')

-- Fold with tree-sitter
vim.cmd('setlocal foldmethod=expr foldexpr=v:lua.vim.treesitter.foldexpr()')

-- Disable built-in `gO` mapping in favor of 'mini.basics'.
if vim.fn.maparg('gO', 'n', false, true) ~= '' then
  pcall(vim.keymap.del, 'n', 'gO', { buffer = 0 })
end

-- Set markdown-specific surrounding in 'mini.surround'
vim.b.minisurround_config = {
  custom_surroundings = {
    -- Markdown link. Common usage:
    -- `saiwL` + [type/paste link] + <CR> - add link
    -- `sdL` - delete link
    -- `srLL` + [type/paste link] + <CR> - replace link
    L = {
      input = { '%[().-()%]%(.-%)' },
      output = function()
        local link = require('mini.surround').user_input('Link: ')
        return { left = '[', right = '](' .. link .. ')' }
      end,
    },
  },
}

-- Rendered preview in a split while editing (powered by render-markdown.nvim).
-- Opens when entering insert mode via `o` and closes on InsertLeave for markdown buffers.
local src_buf = vim.api.nvim_get_current_buf()
if vim.b[src_buf].md_split_preview_setup then
  return
end
vim.b[src_buf].md_split_preview_setup = true

local state = vim.b[src_buf].md_split_preview_state or { win = nil, buf = nil }
vim.b[src_buf].md_split_preview_state = state
local aug = vim.api.nvim_create_augroup('md-split-preview-' .. src_buf, { clear = true })
local ns = vim.api.nvim_create_namespace('md-split-preview-cursor-' .. src_buf)
local open_via_o = false
local sync_preview, sync_cursor

local function valid_win(win)
  return win and vim.api.nvim_win_is_valid(win)
end
local function valid_buf(buf)
  return buf and vim.api.nvim_buf_is_valid(buf)
end

local function source_edit_win()
  for _, win in ipairs(vim.fn.win_findbuf(src_buf)) do
    if vim.api.nvim_win_is_valid(win) then
      local cfg = vim.api.nvim_win_get_config(win)
      if cfg.relative == '' then return win end
    end
  end
  local cur = vim.api.nvim_get_current_win()
  if vim.api.nvim_win_is_valid(cur) and vim.api.nvim_win_get_buf(cur) == src_buf then
    return cur
  end
  return nil
end

local function set_source_rendering(enabled)
  pcall(function()
    require('render-markdown.core.manager').set_buf(src_buf, enabled)
  end)
end

local function close_preview()
  open_via_o = false
  if valid_win(state.win) then
    pcall(vim.api.nvim_win_close, state.win, true)
  end
  if valid_buf(state.buf) then
    pcall(vim.api.nvim_buf_clear_namespace, state.buf, ns, 0, -1)
    pcall(vim.api.nvim_buf_delete, state.buf, { force = true })
  end
  set_source_rendering(true)
  state.win, state.buf = nil, nil
  vim.b[src_buf].md_split_preview_state = state
end

sync_cursor = function()
  if not (valid_buf(src_buf) and valid_win(state.win) and valid_buf(state.buf)) then
    return
  end
  local ok, pos = pcall(vim.api.nvim_win_get_cursor, 0)
  if not ok or type(pos) ~= 'table' then
    return
  end
  local line_count = vim.api.nvim_buf_line_count(state.buf)
  local line = math.max(1, math.min(pos[1], math.max(1, line_count)))
  local target_line = vim.api.nvim_buf_get_lines(state.buf, line - 1, line, false)[1] or ''
  local col = math.max(0, math.min(pos[2], #target_line))
  pcall(vim.api.nvim_win_set_cursor, state.win, { line, col })
  pcall(vim.api.nvim_buf_clear_namespace, state.buf, ns, 0, -1)
  pcall(vim.api.nvim_buf_set_extmark, state.buf, ns, line - 1, 0, {
    end_row = line,
    hl_group = 'CursorLine',
    hl_eol = true,
    priority = 200,
  })
  pcall(vim.api.nvim_buf_set_extmark, state.buf, ns, line - 1, 0, {
    virt_text = { { '▌ ', 'Special' } },
    virt_text_pos = 'overlay',
    priority = 210,
  })
  pcall(vim.api.nvim_win_call, state.win, function()
    vim.cmd('normal! zz')
  end)
end

sync_preview = function()
  if not (valid_buf(src_buf) and valid_buf(state.buf)) then
    return
  end
  local lines = vim.api.nvim_buf_get_lines(src_buf, 0, -1, false)
  vim.bo[state.buf].modifiable = true
  pcall(vim.api.nvim_buf_set_lines, state.buf, 0, -1, false, lines)
  vim.bo[state.buf].modifiable = false
  if vim.bo[state.buf].filetype ~= vim.bo[src_buf].filetype then
    pcall(function()
      vim.bo[state.buf].filetype = vim.bo[src_buf].filetype
    end)
  end
  pcall(function()
    require('render-markdown').render({ buf = state.buf })
  end)
  sync_cursor()
end

local function open_preview()
  if not valid_buf(src_buf) then
    return
  end
  if vim.bo[src_buf].filetype ~= 'markdown' and vim.bo[src_buf].filetype ~= 'mdx' then
    return
  end
  if valid_win(state.win) and valid_buf(state.buf) then
    set_source_rendering(false)
    sync_preview()
    return
  end

  local src_win = source_edit_win()
  local preview_buf = vim.api.nvim_create_buf(false, true)
  vim.bo[preview_buf].buftype = 'nofile'
  vim.bo[preview_buf].bufhidden = 'wipe'
  vim.bo[preview_buf].swapfile = false
  vim.bo[preview_buf].modifiable = false
  vim.bo[preview_buf].filetype = vim.bo[src_buf].filetype

  local height = math.max(10, math.floor(vim.o.lines * 0.35))
  local win = vim.api.nvim_open_win(preview_buf, false, {
    split = 'below',
    win = src_win or 0,
  })
  pcall(vim.api.nvim_win_set_height, win, height)

  vim.wo[win].wrap = true
  vim.wo[win].conceallevel = 2
  vim.wo[win].concealcursor = 'n'
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].signcolumn = 'no'
  vim.wo[win].cursorline = true
  vim.wo[win].cursorlineopt = 'line'
  vim.wo[win].winhighlight = 'CursorLine:IncSearch'
  vim.wo[win].winfixheight = true

  state.buf, state.win = preview_buf, win
  vim.b[src_buf].md_split_preview_state = state
  set_source_rendering(false)
  sync_preview()

  vim.api.nvim_create_autocmd('BufWipeout', {
    group = aug,
    buffer = preview_buf,
    once = true,
    callback = function()
      if state.buf == preview_buf then
        set_source_rendering(true)
        state.buf, state.win = nil, nil
        vim.b[src_buf].md_split_preview_state = state
      end
    end,
  })
end

vim.keymap.set('n', 'o', function()
  open_via_o = true
  return 'o'
end, { buffer = src_buf, expr = true, silent = true, desc = 'Open line below and show markdown preview' })

vim.api.nvim_create_autocmd('InsertEnter', {
  group = aug,
  buffer = src_buf,
  callback = function()
    if not open_via_o then return end
    open_via_o = false
    vim.schedule(function()
      if valid_buf(src_buf) and vim.api.nvim_get_mode().mode:match('^i') then
        open_preview()
        sync_preview()
      end
    end)
  end,
  desc = 'Open markdown preview split when entering insert mode via o',
})

vim.api.nvim_create_autocmd({ 'InsertLeave', 'BufLeave', 'BufWipeout' }, {
  group = aug,
  buffer = src_buf,
  callback = function(ev)
    if ev.event == 'InsertLeave' or ev.event == 'BufLeave' or ev.event == 'BufWipeout' then
      close_preview()
    end
  end,
  desc = 'Close markdown preview split when leaving edit mode',
})

vim.api.nvim_create_autocmd({ 'TextChangedI', 'TextChangedP' }, {
  group = aug,
  buffer = src_buf,
  callback = function()
    if valid_buf(src_buf) and valid_win(state.win) and valid_buf(state.buf) then
      vim.schedule(sync_preview)
    end
  end,
  desc = 'Sync markdown preview split live',
})

vim.api.nvim_create_autocmd({ 'CursorMovedI', 'CursorMoved' }, {
  group = aug,
  buffer = src_buf,
  callback = function()
    if valid_win(state.win) and valid_buf(state.buf) then
      vim.schedule(sync_cursor)
    end
  end,
  desc = 'Sync markdown preview split cursor position',
})
