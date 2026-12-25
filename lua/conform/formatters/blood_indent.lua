-- Indentation only until anomalyco/blood#1166 lands.
local function format(_, ctx, lines, callback)
  local source = table.concat(lines, "\n") .. "\n"
  local parser = vim.treesitter.get_string_parser(source, "blood", { error = false })
  local tree = parser and parser:parse(true)[1]
  if not tree or tree:root():has_error() then
    return callback(nil, lines)
  end

  local delta, literal = {}, {}
  local function visit(node)
    local kind = node:type()
    local row, col, last = node:range()
    if kind:match("string$") then
      -- Leading spaces inside multiline literals are data.
      for i = row + 2, last + 1 do
        literal[i] = true
      end
    elseif kind == "{" or kind == "(" or kind == "[" then
      delta[row + 2] = (delta[row + 2] or 0) + 1
    elseif kind == "}" or kind == ")" or kind == "]" then
      -- Only dedent this line if the closing delimiter leads it.
      local i = row + (lines[row + 1]:sub(1, col):match("^%s*$") and 1 or 2)
      delta[i] = (delta[i] or 0) - 1
    else
      for child in node:iter_children() do
        visit(child)
      end
    end
  end
  visit(tree:root())

  local out, depth = {}, 0
  for i, line in ipairs(lines) do
    depth = depth + (delta[i] or 0)
    if literal[i] or not line:find("%S") then
      out[i] = line
    else
      out[i] = string.rep(" ", depth * vim.bo[ctx.buf].shiftwidth) .. line:gsub("^%s+", "")
    end
  end
  callback(nil, out)
end

return { format = format }
