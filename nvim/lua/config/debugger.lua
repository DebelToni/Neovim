local M = {}

function M.setup()
	local dap = require("dap")
	local widgets = require("dap.ui.widgets")
	dap.adapters.lldb = {
		type = "executable",
		command = vim.fn.exepath("lldb-dap"),
		name = "LLDB",
	}

	local function build_current_file()
		local path = vim.api.nvim_buf_get_name(0)
		if path == "" or (vim.bo.filetype ~= "c" and vim.bo.filetype ~= "cpp") then
			vim.notify("Debugging needs a named C/C++ file.", vim.log.levels.ERROR)
			return dap.ABORT
		end
		if vim.fn.executable("lldb-dap") ~= 1 then
			vim.notify("Install lldb-dap and put it on PATH.", vim.log.levels.ERROR)
			return dap.ABORT
		end
		vim.cmd("write")
		-- Neovim owns this private temporary directory and removes it on exit.
		local binary = vim.fn.tempname() .. ".debug"
		local compiler = vim.bo.filetype == "cpp" and "g++" or "gcc"
		local result = vim.system({ compiler, "-g", "-O0", "-fno-omit-frame-pointer", path, "-o", binary }, {
			cwd = vim.fn.fnamemodify(path, ":h"), text = true,
		}):wait()
		if result.code ~= 0 then
			vim.notify(result.stderr, vim.log.levels.ERROR)
			return dap.ABORT
		end
		return binary
	end

	local function file_args()
		for _, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
			local args = line:match("^%s*//%s*args%s*=%s*(.*)")
			if args then return require("dap.utils").splitstr(args) end
		end
		return {}
	end

	local configurations = {
		{
			name = "Build and debug current file",
			type = "lldb", request = "launch",
			program = build_current_file,
			cwd = "${fileDirname}",
			args = file_args,
			stopOnEntry = false,
			runInTerminal = true,
			-- Docker's default seccomp profile forbids disabling ASLR.
			initCommands = { "settings set target.disable-aslr false" },
		},
		{
			name = "Debug existing executable (build with -g -O0)",
			type = "lldb", request = "launch",
			program = function()
				local path = vim.fn.input("Executable: ", vim.fn.getcwd() .. "/", "file")
				return path ~= "" and vim.fn.fnamemodify(path, ":p") or dap.ABORT
			end,
			cwd = "${workspaceFolder}",
			args = function()
				return require("dap.utils").splitstr(vim.fn.input("Arguments: "))
			end,
			stopOnEntry = false,
			runInTerminal = true,
			initCommands = { "settings set target.disable-aslr false" },
		},
	}
	dap.configurations.c = configurations
	dap.configurations.cpp = configurations

	local scopes = widgets.sidebar(widgets.scopes, { width = 40 }, "vsplit")
	local frames = widgets.sidebar(widgets.frames, { height = 10 }, "belowright split")
	for lhs, mapping in pairs({
		["<leader>dc"] = { dap.continue, "Debug: start / continue" },
		["<leader>db"] = { dap.toggle_breakpoint, "Debug: toggle breakpoint" },
		["<leader>do"] = { dap.step_over, "Debug: step over" },
		["<leader>di"] = { dap.step_into, "Debug: step into" },
		["<leader>dO"] = { dap.step_out, "Debug: step out" },
		["<leader>dq"] = { dap.terminate, "Debug: stop" },
		["<leader>dv"] = { scopes.toggle, "Debug: variables" },
		["<leader>ds"] = { frames.toggle, "Debug: stack" },
		["<leader>dh"] = { widgets.hover, "Debug: inspect expression" },
		["<leader>dr"] = { dap.repl.toggle, "Debug: REPL" },
	}) do
		vim.keymap.set("n", lhs, mapping[1], { desc = mapping[2] })
	end
end

return M
