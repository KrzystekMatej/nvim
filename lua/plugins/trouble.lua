return {
  "folke/trouble.nvim",
  opts = {
    keys = {
      ["<C-S-j>"] = "next",
      ["<C-S-k>"] = "prev",
      ["<C-n>"] = "next",
      ["<C-p>"] = "prev",
      ["<C-y>"] = "jump",
      ["<C-S-y>"] = "jump",
      ["<cr>"] = false,
    },
    modes = {
      snacks = {
        follow = false,
      },
    },
  },
}
