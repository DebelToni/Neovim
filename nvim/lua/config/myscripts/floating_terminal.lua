local state = {
	floating = {
		buf = -1,
		win = -1,
	},
}

local function create_floating_window(opts)
	opts = opts or {}
	local width = opts.width or math.floor(vim.o.columns * 0.8)
	local height = opts.height or math.floor(vim.o.lines * 0.8)

	-- Calculate the position to center the window
	local col = math.floor((vim.o.columns - width) / 2)
	local row = math.floor((vim.o.lines - height) / 2)

	-- Create a buffer
	local buf = nil
	if vim.api.nvim_buf_is_valid(opts.buf) then
		buf = opts.buf
	else
		buf = vim.api.nvim_create_buf(false, true) -- No file
	end

	-- Define window configuration
	local win_config = {
		relative = "editor",
		width = width,
		height = height,
		col = col,
		row = row,
		style = "minimal", -- No borders or extra UI elements
		border = "rounded",
	}

	-- Create the floating window
	local win = vim.api.nvim_open_win(buf, true, win_config)

	return { buf = buf, win = win }
end

local toggle_terminal = function()
	if not vim.api.nvim_win_is_valid(state.floating.win) then
		state.floating = create_floating_window({ buf = state.floating.buf })
		if vim.bo[state.floating.buf].buftype ~= "terminal" then
			vim.cmd.terminal()
		end
		vim.api.nvim_feedkeys("i", "n", false)
	else
		vim.api.nvim_win_hide(state.floating.win)
	end
end

vim.api.nvim_create_user_command("Floaterminal", toggle_terminal, {})
vim.api.nvim_set_keymap(
	"t",
	-- "<M-t>",
	"<M-q>",
	":Floaterminal<CR>",
	{ noremap = true, silent = true, desc = "Open a floating terminal" }
)
-- vim.api.nvim_set_keymap(
-- 	"t",
-- 	-- "<M-t>",
-- 	"<a-q>",
-- 	":Floaterminal<CR>",
-- 	{ noremap = true, silent = true, desc = "Open a floating terminal" }
-- )
vim.api.nvim_set_keymap(
	"n",
	-- "<M-t>",
	"<M-q>",
	":Floaterminal<CR>",
	{ noremap = true, silent = true, desc = "Open a floating terminal" }
)
vim.api.nvim_set_keymap(
	"t",
	-- "<M-t>",
	"<M-q>",
	"<C-\\><C-n>:Floaterminal<CR>",
	{ noremap = true, silent = true, desc = "Exit the floating terminal" }
)

-- compile java project
vim.api.nvim_set_keymap(
	"n",
	"<M-m>",
	":wa<CR>:Floaterminal<CR>i<CR>mvn clean compile && mvn clean test<CR>",
	{ noremap = true, silent = true, desc = "Compile maven in floating terminal" }
)

-- compile c file
local function compile_c()
	local bufnr = vim.api.nvim_get_current_buf()
	local path = vim.api.nvim_buf_get_name(bufnr)
	if path == "" or (vim.bo.filetype ~= "c" and vim.bo.filetype ~= "cpp") then
		vim.notify("Alt-C needs a named C/C++ file.", vim.log.levels.WARN)
		return
	end

	local arguments, args_line, use_make
	for index, line in ipairs(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)) do
		local value = line:match("^%s*//%s*args%s*=%s*(.*)")
		if value ~= nil and not args_line then
			arguments, args_line = value, index
		end
		if line:match("^%s*//%s*make%s*$") then use_make = true end
	end

	local parser = vim.treesitter.get_parser(bufnr, vim.bo.filetype)
	local tree = parser:parse()[1]
	local query = vim.treesitter.query.parse(vim.bo.filetype, [[
		(function_definition
		  declarator: (function_declarator
		    declarator: (identifier) @name
		    parameters: (parameter_list) @params)
		  (#eq? @name "main"))
	]])
	local needs_args = false
	for id, node in query:iter_captures(tree:root(), bufnr) do
		if query.captures[id] == "params" then
			local params = vim.treesitter.get_node_text(node, bufnr)
				:gsub("/%*.-%*/", ""):gsub("//[^\n]*", ""):gsub("%s", "")
			needs_args = params ~= "()" and params ~= "(void)"
		end
	end
	if needs_args and (not arguments or arguments:match("^%s*$")) then
		if not args_line then
			vim.api.nvim_buf_set_lines(bufnr, 0, 0, false, { "// args = " })
			args_line = 1
		end
		local line = vim.api.nvim_buf_get_lines(bufnr, args_line - 1, args_line, false)[1]
		vim.api.nvim_win_set_cursor(0, { args_line, #line })
		vim.notify("Fill in // args = with command-line arguments, then press Alt-C again.")
		return
	end

	vim.cmd("write")
	local binary = vim.fn.fnamemodify(path, ":r")
	local compiler = vim.bo.filetype == "cpp" and "g++" or "gcc"
	local build = use_make and "make"
		or (compiler .. " " .. vim.fn.shellescape(path) .. " -o " .. vim.fn.shellescape(binary))
	local command = "cd " .. vim.fn.shellescape(vim.fn.fnamemodify(path, ":h"))
		.. " && " .. build .. " && " .. vim.fn.shellescape(binary) .. " " .. (arguments or "")
	if vim.api.nvim_win_is_valid(state.floating.win) then
		vim.api.nvim_set_current_win(state.floating.win)
	else
		toggle_terminal()
	end
	vim.fn.chansend(vim.bo.channel, command .. "\n")
end

vim.keymap.set("n", "<M-c>", compile_c, {
	desc = "Compile and run current C/C++ file in floating terminal",
})

local function run_python()
	local filename = vim.fn.expand("%:t") -- with extension
	local cmd = "c\n" .. "python " .. filename .. "\n"

	vim.cmd("Floaterminal")
	-- vim.cmd("startinsert")
	vim.api.nvim_feedkeys(cmd, "n", false)
end

vim.api.nvim_set_keymap("n", "<M-p>", ":wa<CR>", {
	noremap = true,
	silent = true,
	callback = run_python,
	desc = "Run current Python file in floating terminal",
})
