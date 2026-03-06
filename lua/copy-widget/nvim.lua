--- Neovim integration layer for copy-widget.
--- Bridges the pure selection algorithm with Neovim buffer/cursor/visual APIs.
local select_mod = require("copy-widget.select")

local M = {}

--- Get the full buffer text as a single string (lines joined by "\n").
---@return string text
---@return string[] lines
function M.get_buffer_text()
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  return table.concat(lines, "\n"), lines
end

--- Convert a cursor position {row, col} to a 1-based offset in the flat text.
--- `row` is 1-based, `col` is 0-based (Neovim convention for nvim_win_get_cursor).
---@param row number 1-based line number
---@param col number 0-based column
---@param lines string[] buffer lines
---@return number offset 1-based
function M.cursor_to_offset(row, col, lines)
  local offset = 0
  for i = 1, row - 1 do
    offset = offset + #lines[i] + 1 -- +1 for the "\n"
  end
  return offset + col + 1 -- +1 to convert 0-based col to 1-based offset
end

--- Convert a 1-based text offset to a {row, col} position.
--- Returns row (1-based) and col (0-based).
---@param offset number 1-based
---@param lines string[] buffer lines
---@return number row 1-based
---@return number col 0-based
function M.offset_to_position(offset, lines)
  local remaining = offset
  for i = 1, #lines do
    local line_len = #lines[i] + 1 -- +1 for "\n"
    if remaining <= line_len then
      return i, remaining - 1 -- col is 0-based
    end
    remaining = remaining - line_len
  end
  -- Past end of file, return last position
  return #lines, #lines[#lines]
end

--- Select the Flutter widget under the cursor (visual charwise selection).
--- If no widget is found, displays a warning message.
function M.select_widget()
  local text, lines = M.get_buffer_text()
  local cursor = vim.api.nvim_win_get_cursor(0) -- {row, col}
  local offset = M.cursor_to_offset(cursor[1], cursor[2], lines)

  local range = select_mod.find_widget_range(text, offset)
  if not range then
    vim.notify("copy-widget: no widget found at cursor position", vim.log.levels.WARN)
    return
  end

  local start_row, start_col = M.offset_to_position(range.start_offset, lines)
  local end_row, end_col = M.offset_to_position(range.end_offset, lines)

  -- Exit any current mode to normal mode first
  local esc = vim.api.nvim_replace_termcodes("<Esc>", true, false, true)
  vim.api.nvim_feedkeys(esc, "nx", false)

  -- Set the visual selection marks and enter charwise visual mode
  vim.api.nvim_buf_set_mark(0, "<", start_row, start_col, {})
  vim.api.nvim_buf_set_mark(0, ">", end_row, end_col, {})
  vim.cmd("normal! `<v`>")
end

return M
