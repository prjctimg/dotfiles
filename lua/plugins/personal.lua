-- ┌───────────────────────┐
-- │ Personal plugins     │
-- └───────────────────────┘
--
-- Ported from the previous LazyVim setup. Everything that depended on
-- 'snacks.nvim' was dropped; the rest is kept as-is.
--
-- `render-markdown.nvim` decorates the buffer itself, so it loads on the same
-- read trigger as tree-sitter and the language servers -- before the first
-- screen is drawn. The rest are helpers and statusline sections, so they wait
-- for `VeryLazy`.

return {
  -- render-markdown.nvim: rendered Markdown/MDX in the buffer itself
  {
    'MeanderingProgrammer/render-markdown.nvim',
    event = { 'BufReadPre', 'BufNewFile' },
    config = function()
      require('render-markdown').setup({
        enabled = true,
        render_modes = { 'n', 'i', 'c', 't', 'x' },
        debounce = 100,
      })
    end,
  },

  {
    'prjctimg/stoic.nvim',
    event = 'VeryLazy',
    config = function()
      pcall(function()
        require('stoic').setup({})
      end)
    end,
  },
  {
    'prjctimg/p5.nvim',
    event = 'VeryLazy',
  },
  {
    'prjctimg/icons.nvim',
    event = 'VeryLazy',
    config = function()
      require('icons').setup({
        default_mode = 'emoji', -- 'nerd' | 'emoji'
      })
    end,
  },
  {
    'epwalsh/pomo.nvim',
    event = 'VeryLazy',
    config = function()
      require('pomo').setup({
        update_interval = 1000,
        notifiers = {
          { name = 'Default', opts = { sticky = false, title_icon = '󱎫', text_icon = '󰄉' } },
          { name = 'System' },
        },
        timers = { Break = { { name = 'System' } } },
        sessions = {
          pomodoro = {
            { name = 'Work', duration = '25m' },
            { name = 'Short Break', duration = '5m' },
            { name = 'Work', duration = '25m' },
            { name = 'Short Break', duration = '5m' },
            { name = 'Work', duration = '25m' },
            { name = 'Short Break', duration = '5m' },
            { name = 'Work', duration = '25m' },
            { name = 'Long Break', duration = '15m' },
          },
        },
      })
    end,
  },

  -- gtm.nvim (music player UI; talks to the `gtmd` daemon over a Unix socket).
  -- The plugin's own 'plugin/gtm.lua' loader auto-setups with defaults whenever
  -- the plugin is loaded outside an explicit spec. Opt out by setting
  -- `vim.g.loaded_gtm` in `init` (which runs *before* the plugin files are
  -- sourced), so the explicit setup below is the only one. (`gtm.setup` is
  -- idempotent, so even a load-order edge case ends with one registration.)
  {
    'prjctimg/gtm.nvim',
    event = 'VeryLazy',
    init = function()
      vim.g.loaded_gtm = true
    end,
    config = function()
      local ok, gtm = pcall(require, 'gtm')
      if not ok then
        return
      end
      gtm.setup({
        statusline_format = 'compact',
        theme = { reactive = true, intensity = 0.22, scope = 'global' },
      })
    end,
  },

  -- Inline assembly viewer for C, C++, and Rust (uses cc/c++/rustc/cargo).
  -- <leader>a in Normal mode shows assembly for the function under cursor;
  -- in Visual mode or with :'<,'>Asm for the selected lines.
  {
    '0xdeadf1sh/AssemblyForNeovim',
    event = 'VeryLazy',
    config = function()
      require('asm').setup()
    end,
  },
}
