vim.keymap.set('n', '<leader>b', ':BlameToggle<CR>')

require('blame').setup({
  merge_consecutive = true,
  date_format = '%d/%m/%Y',
  virtual_style = 'float',
  commit_detail_view = 'current',
  format = function(blame)
    -- hash = 'e101b2ed9cdd29a37de596b95a6ec27f1c3f82ae',
    -- author = 'FabijanZulj',
    -- ['author-mail'] = '<38249221+FabijanZulj@users.noreply.github.com>',
    -- ['author-time'] = 1692005070,
    -- ['author-tz'] = '+0200',
    -- committer = 'GitHub',
    -- ['committer-mail'] = '<noreply@github.com>',
    -- ['committer-time'] = 1692005070,
    -- date = '2024-31-03 03:25',
    -- ['committer-tz'] = '+0200',
    -- summary = 'Create README.md',
    -- filename = 'README.md',
    local hash = blame.hash:sub(1, 7)
    -- -- Try to get only the first name of the author.
    -- -- The pattern matches from start everything that is not a space and
    -- -- removes everything from the space onward.
    -- local author = blame.author:gsub('^([^%s]*).*', '%1')
    -- local summary = blame.summary:sub(1, 30)
    return string.format('%s %s (%s) %s', hash, blame.author, blame.date, blame.summary)
  end,
})

-- The strategy is basically this:
-- When Blame is opened, create the refresh autocmd,
-- and when it is closed, we remove the autocmd.
-- But in order to do so, we have to be able to "refresh" the blame view.
-- So I made this refresh_blame() function that is basically a copy of
-- what the plugin does when opening it.
-- The catch that actually makes this work is that when a blame window is already
-- opened, the plugin is smart to just update its contents in place:
-- https://github.com/FabijanZulj/blame.nvim/blob/179da7aaacce7c52874af636255ede72dd6fe796/lua/blame/views/window_view.lua#L108-L109

local function refresh_blame()
  -- Basically reimplementing (copypasting) the plugin's .open() function.
  -- This function is defined at the plugin's blame.nvim/lua/blame.lua file,
  -- starting on line 65.
  -- The original is a private function, so that is why I pretty much copy-pasted it.

  -- At the time this was written, I was at this commit locally: 179da7aaacce7c52874af636255ede72dd6fe796
  -- Which was the latest at that time.
  -- This is the open's imeplementation:
  -- https://github.com/FabijanZulj/blame.nvim/blob/179da7aaacce7c52874af636255ede72dd6fe796/lua/blame.lua#L65-L77
  -- The catch that actually makes this work is that when a blame window is already
  -- opened, the plugin is smart to just update its contents in place, as we can
  -- see here, in the window_view.lua file:
  -- https://github.com/FabijanZulj/blame.nvim/blob/179da7aaacce7c52874af636255ede72dd6fe796/lua/blame/views/window_view.lua#L108-L109


  -----------------------------------------------------
  -- These are defined at the top of the blame.lua file
  -----------------------------------------------------

  local git = require('blame.git')
  local porcelain_parser = require('blame.porcelain_parser')

  ---------------------------------------------------------------------------------
  -- These are the arguments that the .open() function receives: (blame_view, opts)
  ---------------------------------------------------------------------------------

  local blame_view = require('blame').last_opened_view
  -- I actually have no idea what to use as "opts", but apparently, nil
  -- means to use the user's default. Which is probably good enough. This
  -- will be wrong if I had opened the Blame window/buffer with special
  -- options. In this case, these will be lost when the refresh fires.
  local opts = nil

  ---------------------------------------------------------
  -- This is a top level, private variable in blame.lua
  -- Fortunately, it assigns it to the view's config field.
  ---------------------------------------------------------

  local config = blame_view.config

  --------------------------------------------------------------------------------
  -- The copy-paste of the implementation starts here,
  -- the difference is that isntead of using 0 as the "current buffer",
  -- we need the buffer that triggered the Blame window. Luckly, the view's
  -- got it under the original_window field.
  -- This makes sense because inside the blame.lua, the buffer 0 is before the
  -- blame window is opened, so the buffer 0 is in fact what it needs. But here,
  -- the current buffer is the Blame buffer itself. So we needed the buffer that
  -- originaly opened the Blame buffer. Lucky us to have it under original_window!
  --------------------------------------------------------------------------------

  local filename = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(blame_view.original_window))
  local cwd = blame_view.cwd
  local g = git:new(config)
  g:blame(filename, cwd, nil, opts, function(data)
    vim.schedule(function()
      local parsed_blames = porcelain_parser.parse_porcelain(data)
      blame_view:open(parsed_blames)
    end)
  end, function(err)
    vim.notify(err, vim.log.levels.INFO)
  end)
end

vim.api.nvim_create_autocmd('User', {
  pattern = 'BlameViewOpened',
  callback = function()
    vim.api.nvim_create_autocmd('FocusGained', {
      group = vim.api.nvim_create_augroup('BlameRefresh', { clear = true }),
      callback = refresh_blame,
    })
  end,
})

vim.api.nvim_create_autocmd('User', {
  pattern = 'BlameViewClosed',
  callback = function()
    vim.api.nvim_del_augroup_by_name('BlameRefresh')
  end,
})
