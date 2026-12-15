local languages = {
  -- Bundled with Neovim
  'lua',
  'vimdoc',
  'markdown',
  'markdown_inline',
  'query',
  'wgsl',
  -- Personal language set: TS/JS, Rust, Assembly, shell/fish, configs
  'typescript',
  'tsx',
  'javascript',
  'bash',
  'fish',
  'rust',
  'asm',
  'json',
  'toml',
  'yaml',
  'gray',
  'css',
  'html',
  'python',
  'erlang',
  'elixir',
  'heex',
  'nix',
  'git_config',
  'gitignore',
  'diff',
  'regex',
}

-- Grayscale parser registration
--
-- 'tree-sitter-gray' is not part of nvim-treesitter's parser registry, so it
-- has to be added to `require('nvim-treesitter.parsers')`. nvim-treesitter
-- reloads that table and fires `User TSUpdate` before every install/update, so
-- the registration must happen both now and on that event. Register eagerly (at
-- spec import time) so :TSInstall/:TSUpdate know about the parser even before
-- this plugin lazy-loads on a file event.
local gray_install = {
  url = 'https://github.com/prjctimg/tree-sitter-gray',
  queries = 'queries',
}
local function register_gray()
  local ok, parsers = pcall(require, 'nvim-treesitter.parsers')
  if ok then parsers.gray = { install_info = gray_install } end
end
register_gray()
vim.api.nvim_create_autocmd('User', {
  pattern = 'TSUpdate',
  callback = register_gray,
  desc = 'Register the Grayscale tree-sitter parser',
})

return {
  {
    'nvim-treesitter/nvim-treesitter',
    event = { 'BufReadPre', 'BufNewFile' },
    config = function()

      -- Define languages which will have parsers installed and auto enabled.
      local isnt_installed = function(lang)
        return #vim.api.nvim_get_runtime_file('parser/' .. lang .. '.*', false) == 0
      end
      local to_install = vim.tbl_filter(isnt_installed, languages)
      if #to_install > 0 then
        vim.api.nvim_create_autocmd('VimEnter', {
          once = true,
          callback = function()
            require('nvim-treesitter').install(to_install)
          end,
          desc = 'Install missing tree-sitter parsers',
        })
      end

      -- Parse 'mdx' files (Markdown + JSX) with the built-in 'markdown' parser so
      -- highlighting and render-markdown work there.
      vim.treesitter.language.register('markdown', 'mdx')
      -- `.gray` and `.grayscale` both use the 'gray' filetype (see 'init.lua'),
      -- so the parser name and the filetype already match. Registering it is
      -- explicit and also covers `:setfiletype grayscale`-style overrides.
      vim.treesitter.language.register('gray', { 'gray', 'grayscale' })

      -- Enable tree-sitter after opening a file for a target language
      local filetypes = {}
      for _, lang in ipairs(languages) do
        for _, ft in ipairs(vim.treesitter.language.get_filetypes(lang)) do
          table.insert(filetypes, ft)
        end
      end
      Config.new_autocmd('FileType', filetypes, function(ev)
        vim.treesitter.start(ev.buf)
      end, 'Start tree-sitter')
    end,
  },
  {
    'nvim-treesitter/nvim-treesitter-textobjects',
    event = { 'BufReadPre', 'BufNewFile' },
  },
}
