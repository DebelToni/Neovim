return {
	"mfussenegger/nvim-dap",
	commit = "cfa2d58f4537aca6ca83e2de1a0d9f1491121264",
	lazy = false,
	config = function()
		require("config.debugger").setup()
	end,
}
