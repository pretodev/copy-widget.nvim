--- Core widget selection algorithm.
-- Pure Lua module with zero Neovim dependencies.
-- All offsets are 1-based (standard Lua string indexing).
local M = {}

--- Check if a character is an open bracket.
--- Only parentheses are considered (Flutter widget constructors).
---@param char string single character
---@return boolean
function M.is_open_bracket(char)
  return char == "("
end

--- Check if a character is a close bracket.
---@param char string single character
---@return boolean
function M.is_close_bracket(char)
  return char == ")"
end

--- Check if an open and close bracket form a matching pair.
---@param open string single character
---@param close string single character
---@return boolean
function M.is_match(open, close)
  return open == "(" and close == ")"
end

--- Check if a character is valid inside a Dart identifier.
--- Matches letters, digits, underscores, and dots (for named constructors
--- like `Text.rich` or prefixed access like `material.Scaffold`).
---@param char string single character
---@return boolean
function M.is_identifier_char(char)
  return char:match("[%a%d_.]") ~= nil
end

--- Search backward from `index` for an unmatched open bracket.
--- When the unmatched `(` is found, continues backward to locate the widget
--- name that precedes it (skipping generic type parameters inside `<>`).
---
---@param text string  full buffer text
---@param index number  1-based position to start searching (inclusive)
---@return {name_start: number, bracket_pos: number}|nil
function M.find_backward(text, index)
  local stack = {}
  for i = index, 1, -1 do
    local char = text:sub(i, i)
    if M.is_open_bracket(char) then
      if #stack == 0 then
        -- Found unmatched '('. Now find the widget name before it.
        local inside_angle = false
        for j = i - 1, 1, -1 do
          local c = text:sub(j, j)
          if c == ">" then
            inside_angle = true
          elseif c == "<" then
            inside_angle = false
          elseif not inside_angle and not M.is_identifier_char(c) then
            return { name_start = j + 1, bracket_pos = i }
          end
        end
        -- Reached the very beginning of the text
        return { name_start = 1, bracket_pos = i }
      else
        local top = table.remove(stack)
        if not M.is_match(char, top) then
          return nil -- unmatched bracket pair
        end
      end
    elseif M.is_close_bracket(char) then
      stack[#stack + 1] = char
    end
  end
  return nil
end

--- Search forward from `index` for the matching close bracket.
---
---@param text string  full buffer text
---@param index number  1-based position to start searching (inclusive)
---@return {bracket_pos: number}|nil
function M.find_forward(text, index)
  local stack = {}
  for i = index, #text do
    local char = text:sub(i, i)
    if M.is_close_bracket(char) then
      if #stack == 0 then
        return { bracket_pos = i }
      else
        local top = table.remove(stack)
        if not M.is_match(top, char) then
          return nil -- unmatched bracket pair
        end
      end
    elseif M.is_open_bracket(char) then
      stack[#stack + 1] = char
    end
  end
  return nil
end

--- Try to expand the identifier around `offset`.
--- Returns the start and end positions of the identifier, or nil if the
--- character at `offset` is not an identifier character.
---
---@param text string
---@param offset number 1-based
---@return number|nil start  1-based start of identifier
---@return number|nil finish 1-based end of identifier
local function expand_identifier(text, offset)
  if offset < 1 or offset > #text then
    return nil, nil
  end
  local char = text:sub(offset, offset)
  if not M.is_identifier_char(char) then
    return nil, nil
  end

  local id_start = offset
  while id_start > 1 and M.is_identifier_char(text:sub(id_start - 1, id_start - 1)) do
    id_start = id_start - 1
  end

  local id_end = offset
  while id_end < #text and M.is_identifier_char(text:sub(id_end + 1, id_end + 1)) do
    id_end = id_end + 1
  end

  return id_start, id_end
end

--- Skip whitespace forward from `pos` and return the position of the first
--- non-whitespace character, or nil if end of text is reached.
---
---@param text string
---@param pos number 1-based
---@return number|nil
local function skip_whitespace(text, pos)
  for i = pos, #text do
    if not text:sub(i, i):match("%s") then
      return i
    end
  end
  return nil
end

--- Skip a balanced angle-bracket block `<...>` starting at `pos`.
--- If the character at `pos` is `<`, returns the position after the matching `>`.
--- Otherwise returns `pos` unchanged.
---
---@param text string
---@param pos number 1-based
---@return number  position after `>` if skipped, or `pos` unchanged
local function skip_angle_brackets(text, pos)
  if pos > #text or text:sub(pos, pos) ~= "<" then
    return pos
  end
  local depth = 0
  for i = pos, #text do
    local c = text:sub(i, i)
    if c == "<" then
      depth = depth + 1
    elseif c == ">" then
      depth = depth - 1
      if depth == 0 then
        return i + 1 -- position after '>'
      end
    end
  end
  return pos -- unmatched, return original
end

--- Find the range of the Flutter widget at or around the given offset.
---
--- Strategy:
--- 1. If the cursor is on an identifier followed by `(`, treat it as a widget
---    constructor name. Find the matching `)` and return the full range.
--- 2. Otherwise fall back to bracket matching: search backward for an
---    unmatched `(`, find the widget name before it, and the matching `)`
---    forward.
---
---@param text string   full buffer text (lines joined by "\n")
---@param offset number  1-based cursor position in `text`
---@return {start_offset: number, end_offset: number}|nil
function M.find_widget_range(text, offset)
  if #text == 0 or offset < 1 or offset > #text then
    return nil
  end

  -- Strategy 1: cursor is on a widget name (identifier followed by '(')
  -- Handles optional generic type parameters: WidgetName<Type>(...)
  local id_start, id_end = expand_identifier(text, offset)
  if id_start then
    local after_id = skip_whitespace(text, id_end + 1)
    if after_id then
      -- Skip generic angle brackets if present: ListView<String>(...)
      local after_generics = skip_angle_brackets(text, after_id)
      local paren_pos = skip_whitespace(text, after_generics)
      if paren_pos and text:sub(paren_pos, paren_pos) == "(" then
        local closing = M.find_forward(text, paren_pos + 1)
        if closing then
          return { start_offset = id_start, end_offset = closing.bracket_pos }
        end
      end
    end
  end

  -- Strategy 2: bracket matching (cursor is inside a widget's body)
  local backward_start = offset
  -- If cursor is on whitespace or a non-bracket char, start searching from
  -- the current position.
  local backward = M.find_backward(text, backward_start)
  if not backward then
    return nil
  end

  local forward = M.find_forward(text, backward.bracket_pos + 1)
  if not forward then
    return nil
  end

  return { start_offset = backward.name_start, end_offset = forward.bracket_pos }
end

return M
