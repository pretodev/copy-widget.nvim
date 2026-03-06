--- copy-widget.nvim
--- A Neovim plugin to select Flutter widgets and their subtrees.
local M = {}

--- Set up the plugin and register the user command.
--- No default keymaps are created. Users should bind the command themselves.
---
--- Example Lazy.nvim configuration:
--- ```lua
--- {
---   "pretodev/copy-widget.nvim",
---   ft = "dart",
---   config = true,
---   keys = {
---     { "<A-w>", "<cmd>CopyWidgetSelect<cr>", desc = "Select Flutter widget", ft = "dart" },
---   },
--- }
--- ```
---
---@param opts? table  Reserved for future configuration options.
function M.setup(opts)
  opts = opts or {}

  vim.api.nvim_create_user_command("CopyWidgetSelect", function()
    require("copy-widget.nvim").select_widget()
  end, {
    desc = "Select Flutter widget and its entire subtree",
  })
end

return M
