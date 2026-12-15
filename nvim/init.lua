vim.g.mapleader = " "
vim.g.school_profile = vim.env.SCHOOL_SHELL == "1"
-- vim.g.maplocalleader = "\\"

vim.opt.wrap = true
vim.opt.relativenumber = true
vim.opt.number = true

-- Security: never conceal source text. Markdown/HTML comments may contain
-- prompt injections or other instructions that must remain visible.
vim.opt.conceallevel = 0
vim.opt.concealcursor = ""

--Todo: make file for require
require("config.lazy")
require("config.bulgarian")
require("config.myscripts.code_hide")
require("config.myscripts.removecomments")
require("config.align").setup()
-- require("config.code_hints").setup()
-- require("config.dynamic_yank").start()
require("config.myscripts.floating_terminal")
if not vim.g.school_profile then require("config.myscripts.pi_explain").setup() end
require("config.myscripts.reload_diff_highlight").setup()
-- require("config.myscripts.move_upORdown_better_in_markdown")
require("config.myscripts.narrow_buffer").setup()
-- require("config.myscripts.prompt_search").setup { model = "llama3.2:1b",       endpoint = "http://localhost:11434/api/generate", max_context_lines = 400,  }
require("LSP_config")
require("mini.bufremove").setup()
require("mini.pick").setup()

require("config.keybinds")
if not vim.g.school_profile then require("config.typst_compile_keybind") end
-- require("AI")
-- require("opencode_copilot")
-- require("opencode_copilot_chat").setup({ server_url = "http://127.0.0.1:4096", provider_id = "cerebras", model_id = "gpt-oss-120b", auto_start_server = false, })
vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.wrap = true

local tabs = 4

vim.opt.tabstop = tabs
vim.o.tabstop = tabs

vim.o.tabstop = tabs     -- A TAB character looks like tabs spaces
-- vim.o.expandtab = true -- Pressing the TAB key will insert spaces instead of a TAB character
vim.o.softtabstop = tabs -- Number of spaces inserted instead of a TAB character
vim.o.shiftwidth = tabs  -- Number of spaces inserted when indenting

vim.api.nvim_create_autocmd("FileType", {
	group = vim.api.nvim_create_augroup("c-family-indent", { clear = true }),
	pattern = { "c", "cpp", "objc", "objcpp", "cuda" },
	callback = function()
		vim.opt_local.tabstop = 2
		vim.opt_local.softtabstop = 2
		vim.opt_local.shiftwidth = 2
		vim.opt_local.expandtab = true
	end,
})




-- ~/.config/nvim/init.lua

-- 1) Load built-in defaults (cursor restore, shada, etc.)
vim.cmd('runtime defaults.vim')
vim.opt.foldenable = false

vim.opt.ignorecase = true
vim.opt.smartcase = true

-- 2) Optional: center the cursor on restore
vim.api.nvim_create_autocmd('BufReadPost', {
	pattern = '*',
	callback = function()
		local mark = vim.api.nvim_buf_get_mark(0, '"')
		if mark[1] > 1 and mark[1] <= vim.api.nvim_buf_line_count(0) then
			vim.cmd('normal! g`"')
			vim.cmd('normal! zz')
		end
	end,
})

-- 3) Remember cursor and scroll position, but never restore hidden folds.
vim.opt.viewoptions:remove("folds")

--    On window leave…
vim.api.nvim_create_autocmd('BufWinLeave', {
	pattern = '*',
	command = 'silent! mkview'
})

--    …and restore it on window enter
vim.api.nvim_create_autocmd('BufWinEnter', {
	pattern = '*',
	command = 'silent! loadview'
})




if vim.g.school_profile then
	require("school").setup()
else
	vim.keymap.set("i", "<C-l>", "copilot#Suggest()", { expr = true, silent = false })
end
