local function native_menu_key(keys)
  return function()
    if vim.fn.pumvisible() == 1 or vim.fn.wildmenumode() == 1 then
      -- Queue the keys directly so Blink's command-line mappings can use them too.
      vim.api.nvim_feedkeys(vim.keycode(keys), "in", false)
      return true
    end
  end
end

local completion_keys = {
  ["<C-S-j>"] = { native_menu_key("<C-n>"), "select_next", "fallback" },
  ["<C-S-k>"] = { native_menu_key("<C-p>"), "select_prev", "fallback" },
  ["<C-y>"] = { native_menu_key("<C-y>"), "select_and_accept", "fallback" },
  ["<C-S-y>"] = { native_menu_key("<C-y>"), "select_and_accept", "fallback" },
  ["<CR>"] = { native_menu_key("<C-e><CR>"), "fallback" },
}

return {
  {
    "saghen/blink.cmp",
    opts = {
      keymap = vim.tbl_extend("force", completion_keys, {
        ["<C-n>"] = { native_menu_key("<C-n>"), "select_next", "fallback_to_mappings" },
        ["<C-p>"] = { native_menu_key("<C-p>"), "select_prev", "fallback_to_mappings" },
        ["<C-k>"] = false,
        ["<Tab>"] = { native_menu_key("<C-e><Tab>"), "snippet_forward", "fallback" },
        ["<S-Tab>"] = { native_menu_key("<C-e><S-Tab>"), "snippet_backward", "fallback" },
      }),
      completion = {
        list = { selection = { auto_insert = false } },
      },
      cmdline = {
        keymap = vim.tbl_extend("force", completion_keys, {
          ["<C-n>"] = { native_menu_key("<C-n>"), "select_next", "fallback" },
          ["<C-p>"] = { native_menu_key("<C-p>"), "select_prev", "fallback" },
          ["<Tab>"] = { native_menu_key("<C-n>"), "show", "select_next" },
          ["<S-Tab>"] = { native_menu_key("<C-p>"), "show", "select_prev" },
        }),
        completion = {
          list = { selection = { auto_insert = false } },
        },
      },
    },
  },
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        ["*"] = {
          keys = {
            { "<C-k>", false, mode = "i" },
            { "<C-.>", vim.lsp.buf.code_action, desc = "Code Action", mode = { "n", "i", "x" }, has = "codeAction" },
          },
        },
      },
    },
  },
  {
    "stevearc/overseer.nvim",
    optional = true,
    opts = {
      task_list = {
        keymaps = {
          ["<C-S-j>"] = "keymap.next_task",
          ["<C-S-k>"] = "keymap.prev_task",
          ["<C-n>"] = "keymap.next_task",
          ["<C-p>"] = "keymap.prev_task",
          ["<C-y>"] = "keymap.run_action",
          ["<C-S-y>"] = "keymap.run_action",
          ["<CR>"] = false,
        },
      },
    },
  },
}
