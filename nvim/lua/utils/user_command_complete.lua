local function filter(list, current)
  local matches = {}
  for _, item in ipairs(list) do
    if item:find('^' .. vim.pesc(current)) then
      table.insert(matches, item)
    end
  end
  return matches
end

local function parse(cmd_line, cursor_pos)
  local before_cursor = cmd_line:sub(1, cursor_pos):gsub('^%s*', '')
  -- If we type :MyCmd <subcmd> <option><Space> (a literal trailing space),
  -- and press enter, then the args (splitted list) will have an
  -- empty string as the last argument. Which is great, because
  -- we define "current" as the last item of the split.
  -- But it keeps leading spaces as well. So that is why we gsubbed
  -- leading whitespaces above when defining before_cursor.
  local args = vim.split(before_cursor, '%s+', { trimempty = false })
  local current = args[#args] or ''

  return args, current
end

local function simple(list)
  return function(_, cmd_line, cursor_pos)
    local _, current = parse(cmd_line, cursor_pos)
    return filter(list, current)
  end
end

local function with_subcommands(subcommands, list)
  return function(_, cmd_line, cursor_pos)
    local args, current = parse(cmd_line, cursor_pos)

    if #args <= 2 then
      return filter(subcommands, current)
    end

    if not vim.tbl_contains(subcommands, args[2]) then
      return {}
    end

    local selected = {}
    for i = 3, #args - 1 do
      selected[args[i]] = true
    end

    return filter(
      vim.tbl_filter(function(item) return not selected[item] end, list),
      current
    )
  end
end

return {
  simple = simple,
  with_subcommands = with_subcommands,
}
