-- Minimal Neovim configuration for running plenary tests.
-- Usage: nvim --headless -u tests/minimal_init.lua -c "PlenaryBustedDirectory tests/ {minimal_init = 'tests/minimal_init.lua'}"

local plenary_path = os.getenv("PLENARY_PATH")

if not plenary_path then
  -- Try common locations
  local candidates = {
    vim.fn.stdpath("data") .. "/lazy/plenary.nvim",
    vim.fn.stdpath("data") .. "/site/pack/packer/start/plenary.nvim",
    vim.fn.stdpath("data") .. "/site/pack/vendor/start/plenary.nvim",
    vim.fn.expand("~/.local/share/nvim/lazy/plenary.nvim"),
    vim.fn.expand("~/.local/share/nvim/site/pack/packer/start/plenary.nvim"),
  }
  for _, path in ipairs(candidates) do
    if vim.fn.isdirectory(path) == 1 then
      plenary_path = path
      break
    end
  end
end

if not plenary_path or vim.fn.isdirectory(plenary_path) == 0 then
  print("ERROR: plenary.nvim not found. Set PLENARY_PATH or install plenary.nvim.")
  print("       e.g.: git clone https://github.com/nvim-lua/plenary.nvim /tmp/plenary.nvim")
  print("             PLENARY_PATH=/tmp/plenary.nvim make test")
  vim.cmd("cquit 1")
  return
end

vim.opt.runtimepath:prepend(plenary_path)

-- Add the plugin itself to the runtime path
local plugin_root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.runtimepath:prepend(plugin_root)
