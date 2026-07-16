-- If node[1] is present, it means we are at a leaf.
-- Note that nodes usually are tables with keys. Only the last leaf will
-- have a positional argument.
local function is_leaf(node)
  -- return not not node[1]
  return type(node[1]) == 'number'
end

-- Returns the key of the only child of a node.
-- If the node has more than one child, it returns nil.
local function key_if_only_child(node)
  local first_key_found
  for k in pairs(node) do
    if type(k) == 'string' then
      if first_key_found then
        return nil
      end
      first_key_found = k
    end
  end
  return first_key_found
end

-- This function returns nil if the chain is not a single path until the leaf.
-- There is a possible edge case where two buffers actually have the same
-- exact path. This can happen when both are unnamed.
-- In this case, the leaf/last node will have many bufnrs.
-- This is why we return the leaf, and not the bufnr at node[1].
-- We would be ignoring other bufnrs in this edge case.
local function get_leaf_if_linear_path(node)
  if is_leaf(node) then return node end

  local only_child_key = key_if_only_child(node)

  if not only_child_key then
    return nil
  end

  return get_leaf_if_linear_path(node[only_child_key])
end

--[[
This function gets a buf_tree and produces something like this:
{
  { "init.lua", "plugins", 2 },
  { "init.lua", "nvim", 1 },
}
It traverses buf_tree accumulating path segments until the remaining subtree is
an unbranching chain to a leaf. At this point, the path collected can be used to
uniquely identify a buffer name.
]]
local function collect_uniquely_identifiable_paths(node, path, result)
  local leaf = get_leaf_if_linear_path(node)

  if leaf then
    for _, bufnr in ipairs(leaf) do
      -- The unpack pattern makes a shallow copy, but path is a list/array without
      -- nested tables/lists/arrays, so I guess we're good not using vim.deepcopy?
      local copy = { unpack(path) }
      table.insert(copy, bufnr)
      table.insert(result, copy)
    end
    return
  end

  for child in pairs(node) do
    path[#path + 1] = child
    collect_uniquely_identifiable_paths(node[child], path, result)
    path[#path] = nil
  end
end

--[[
se os buffers são isso:

bufnr_1, { 'nvim', 'lua', 'plugins', 'init.lua' }
bufnr_2, { 'nvim', 'init.lua }

a buf_tree é isso:

{
  ['init.lua'] = {
    plugins = {
      lua = {
        nvim = { <bufnr_1> }
      }
    },
    nvim = { <bufnr_2> }
  }
}
]]
local function calculate_buf_tree(buffers, directory_separator)
  local buf_tree = {}

  for _, buf in ipairs(buffers) do
    local splitted

    if string.match(buf.path, '^[a-zA-Z]+://') then
      -- Edge case: arquivos tipo health://
      -- As barras estavam dando problema com o directory_separator na hora do split
      splitted = { buf.path }
    else
      splitted = vim.split(buf.path, directory_separator, { plain = true })
    end

    local bufnr = buf.bufnr

    local current = buf_tree

    for i = #splitted, 1, -1 do
      -- key vai ser 'nvim', depois 'lua', depois 'plugins' etc.
      local key = splitted[i]

      if current[key] == nil then
        current[key] = {}
      end

      current = current[key]
    end

    -- Weird edge case: The last node, the leaf, can potentially be
    -- reached by two different buffers if they have the exact same path.
    -- This can happen when both are unnamed buffers.
    -- So instead of simply setting current[1] = bufnr, we are
    -- adding bufnr to the last node. Later, we iterate over them during
    -- the flatten buf_tree phase.
    current[#current + 1] = bufnr
  end

  return buf_tree
end

local function flatten_buf_tree_into_list(buf_tree)
  --[[
  Com buffers em

  1 nvim/init.lua
  2 nvim/lua/plugins.init.lua

  result vai ser uma lista de coisas assim:
  {
    { "init.lua", "plugins", 2 },
    { "init.lua", "nvim", 1 },
  }

  Importante notar:
  - Sempre terá 2 elementos pelo menos
  - Primeiro elemento é o arquivo
  - Último elemento é o bufnr
  - O miolo são os diretórios para identificar de maneira única, quando necessários
  ]]
  local result = {}
  for k, v in pairs(buf_tree) do
    collect_uniquely_identifiable_paths(v, { k }, result)
  end
  local buf_tree_flattened = {}
  for _, list in ipairs(result) do
    local bufnr = list[#list]
    list[#list] = nil
    -- list is reversed, so we reverse now
    local l = {}
    for j = #list, 1, -1 do
      table.insert(l, list[j])
    end
    buf_tree_flattened[bufnr] = l
  end
  --[[
  o state.buf_tree_flattened é assim:
  {
    [1] = { 'plugins', 'init.lua', },
    [2] = { 'nvim', 'init.lua', },
    [36] = { ... }
  }
  Os índices são os BUFNRs!
  ]]
  return buf_tree_flattened
end

return {
  calculate_paths = function(buffers, directory_separator)
    local buf_tree = calculate_buf_tree(buffers, directory_separator)
    return flatten_buf_tree_into_list(buf_tree)
  end,
}
