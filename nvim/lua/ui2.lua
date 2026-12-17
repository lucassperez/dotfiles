-------------------------------------------------
-------------------------------------------------
-------------------------------------------------
--      Don't syntax highlight cmdline         --
--              It is hideous                  --
-------------------------------------------------
-------------------------------------------------
-------------------------------------------------

--[[
Neovim 0.13.0 introduced a really weird looking thing. When you get an error
message, the [+x] indicator that it has more lines is simply hardcoded to
MoreMsg, which honestly looks like a horrendous shit. Error message is all
red, and then a jarring big fucking bold green [+3] appears. What the fuck.
You can check the implementation at:
{runtime}/lua/vim/_core/ui2/messages.lua
On lines like 374, 680, 682, 808 and 811, 'more_msg' variable is passed to put
the color on the "spill" indicator, which happens to be the [+x].
We could use debug.getupvalue and debug.setupvalue to nilify this variable,
but that feels even worse than the old monkeypatching we used to do. It is
like monkeypatching a variable.
A local variable.
Ridiculous.
I hate it even more.
So instead, I'm monkeypatching the function used, nvim_get_hl_id_by_name.
I still hate it.
But it is what it is.

But!
The dangling : seems to be solved on 0.13.0, so we can just not do anything
about it and be happy.
]]

-- outra opção é vim.fn.has('nvim-0.13')
local v = vim.version()
if v.major == 0 and v.minor >= 13 then
  local og_get_hl_by_name = vim.api.nvim_get_hl_id_by_name
  vim.api.nvim_get_hl_id_by_name = function(name)
    if name == 'MoreMsg' then
      return nil
    else
      return og_get_hl_by_name(name)
    end
  end

  local ok, result = pcall(require('vim._core.ui2').enable, {})
  if not ok then
    error(result)
  end
  vim.api.nvim_get_hl_id_by_name = og_get_hl_by_name

  local augroup = vim.api.nvim_create_augroup('ui2-cmd-não-bosta', {})

  vim.api.nvim_create_autocmd('FileType', {
    -- pattern = 'cmd',
    pattern = { 'cmd', 'msg' },
    group = augroup,
    callback = function()
      local highlight_types = { 'vim', 'lua' }
      local groups = {}

      for _, ft in ipairs(highlight_types) do
        for _, capture in ipairs(vim.treesitter.query.get(ft, 'highlights').captures) do
          groups[#groups + 1] = string.format('@%s.%s:MsgArea', capture, ft)
        end
      end

      if #groups > 0 then
        vim.wo.winhighlight = vim.wo.winhighlight .. ',' .. table.concat(groups, ',')
        vim.cmd('hi clear MsgArea')
      end
    end
  })

  return
end

require('vim._core.ui2').enable({})

-- When typing : and then backspace, the old UI ui leave
-- the command line empty and go back to normal mode,
-- but with UI2, it leaves a dangling : back there.
-- So this fixes it by printing nothing.
-- I kinda hate this workaround, though.
vim.api.nvim_create_autocmd('CmdlineLeavePre', {
  callback = function ()
    if vim.fn.getcmdline() == '' then
      vim.api.nvim_echo({ { '', '' } }, false, { id = 'ui2-clear-cmdline' })
    end
  end
})

-- Don't syntax highlight cmdline
-- It is hideous
---@diagnostic disable: duplicate-set-field
do
  local cmdline = require('vim._core.ui2.cmdline')
  local original_cmdline_show = cmdline.cmdline_show
  cmdline.cmdline_show = function(...)
    local original_parser = vim.treesitter.get_string_parser

    -- UI2 highlights ':' cmdline input with a temporary Tree-sitter string parser.
    -- Disable only that parser so we keep the pager buffer without cmdline colors.
    -- The following file has more implementation details:
    -- {runtime}/lua/vim/_core/ui2/cmdline.lua
    -- Function M.cmdline_show, line 94, eventually calls the helper set_text.
    -- This helper has the following elsif:
    -- elseif lines[1]:sub(1, 1) == ':' then
    --   local parser = vim.treesitter.get_string_parser(lines[1], 'vim')
    -- So we're highjacking the get_string_parser just during the cmdline_show,
    -- and then placing back the original vim.treesitter.get_string_parser.
    vim.treesitter.get_string_parser = function()
      return {
        parse = function() end,
        for_each_tree = function() end,
      }
    end
    local ok, result = pcall(original_cmdline_show, ...)
    vim.treesitter.get_string_parser = original_parser

    if not ok then
      error(result)
    end

    return result
  end
end
