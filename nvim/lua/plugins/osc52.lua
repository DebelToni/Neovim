return {
  "ojroques/nvim-osc52",
  keys = {
    {
      "<leader>y",
      function() require("osc52").copy_visual() end,
      mode = "v",
      desc = "OSC52: copy selection",
    },
    {
      "<leader>y",
      function() return require("osc52").copy_operator() end,
      mode = "n",
      expr = true,
      desc = "OSC52: copy with motion",
    },
    {
      "<leader>yy",
      function() return require("osc52").copy_operator() .. "_" end,
      mode = "n",
      expr = true,
      desc = "OSC52: copy line",
    },
  },
  opts = {
    max_length = 0,
    silent = true,
    trim = false,
  },
  config = function(_, opts)
    require("osc52").setup(opts)
  end,
}

