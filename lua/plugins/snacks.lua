return {
  {
    "folke/snacks.nvim",
    keys = {
      { "<leader>e", false },
      { "<leader>E", false },
      { "<leader>n", false },
      {
        "<leader>sN",
        function()
          Snacks.picker.notifications()
        end,
        desc = "Notification History",
      },
    },
    opts = {
      explorer = {
        enabled = false,
      },
      picker = {
        config = function(opts)
          -- Apply after source-specific keys, which may use Ctrl+y for other actions.
          local actions = {
            ["<C-S-j>"] = "list_down",
            ["<C-S-k>"] = "list_up",
            ["<C-n>"] = "list_down",
            ["<C-p>"] = "list_up",
            ["<C-y>"] = "confirm",
            ["<C-S-y>"] = "confirm",
            ["<CR>"] = "<Nop>",
            ["<S-CR>"] = "<Nop>",
          }
          for _, window in ipairs({ "input", "list", "preview" }) do
            for key, action in pairs(actions) do
              opts.win[window].keys[Snacks.util.normkey(key)] = { action, mode = { "n", "i", "x" } }
            end
          end
        end,
      },
    },
  },
}
