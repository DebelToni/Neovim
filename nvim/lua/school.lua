local M = {}

function M.lazy_opts()
	local spec = {}
	for _, name in ipairs({
		"catppuccin", "telescope", "mini", "oil", "gitsigns", "which-key",
		"lua-line", "indent-blankline", "neoscroll", "visimatch", "noice-line",
		"nvim-lspconfig", "osc52", "vim-tmux-navigator", "surround", "dap",
	}) do
		spec[#spec + 1] = require("plugins." .. name)
	end
	spec[#spec + 1] = {
		"nvim-treesitter/nvim-treesitter",
		lazy = false,
		config = function()
			require("nvim-treesitter").setup({ install_dir = vim.env.SCHOOL_NVIM_PARSERS })
			vim.api.nvim_create_autocmd("FileType", {
				pattern = { "c", "cpp", "lua", "sh", "bash" },
				callback = function(args)
					vim.treesitter.start(args.buf)
					vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
				end,
			})
		end,
	}
	return {
		spec = spec,
		root = vim.env.SCHOOL_NVIM_PLUGINS,
		lockfile = vim.env.MY_VIM_ENV .. "/school/lazy-lock.json",
		install = { missing = false },
		checker = { enabled = false },
		change_detection = { enabled = false },
	}
end

function M.setup()
	-- These daily-profile actions need tools deliberately omitted at school.
	vim.keymap.del("n", "<M-m>")
	vim.keymap.del("n", "<M-p>")
end

return M
