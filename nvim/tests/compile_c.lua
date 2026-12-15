-- Run from the repository root: nvim --headless -u NONE -l nvim/tests/compile_c.lua
vim.opt.rtp:prepend(vim.fn.getcwd() .. "/nvim")
vim.o.shell = "/bin/sh"
vim.env.PS1 = ""
vim.o.hidden = true
local root = assert(vim.uv.fs_mkdtemp(vim.env.HOME .. "/tmp/nvim-compile-XXXXXX"))
local notices = {}
vim.notify = function(message) notices[#notices + 1] = message end
require("config.myscripts.floating_terminal")
local compile = vim.fn.maparg("<M-c>", "n", false, true).callback

local function open(name, source, ft)
	if vim.bo.buftype == "terminal" then vim.cmd("Floaterminal") end
	vim.cmd("enew!")
	vim.cmd("file " .. vim.fn.fnameescape(root .. "/" .. name))
	vim.bo.swapfile = false
	vim.bo.filetype = ft or "c"
	vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(source, "\n", { plain = true }))
	return vim.api.nvim_get_current_buf()
end

local function output(expected)
	assert(vim.bo.buftype == "terminal", "compile must open the terminal")
	local term = vim.api.nvim_get_current_buf()
	assert(vim.wait(10000, function()
		for _, line in ipairs(vim.api.nvim_buf_get_lines(term, 0, -1, false)) do
			if line:gsub("\r", "") == expected then return true end
		end
	end, 20), "missing terminal output: " .. expected .. "\n" .. table.concat(vim.api.nvim_buf_get_lines(term, 0, -1, false), "\n"))
end

local function test()
	local buf = open("no args.c", '#include <stdio.h>\nint main() { puts("no-args-ok"); }')
	compile()
	output("no-args-ok")
	assert(vim.fn.filereadable(root .. "/no args.c") == 1, "must save before compiling")
	assert(vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == "#include <stdio.h>")

	open("void.c", '#include <stdio.h>\n// int main(int argc, char **argv) {}\nint main(/* comment */ void) { puts("void-ok"); }')
	compile()
	output("void-ok")

	buf = open("args.c", '#include <stdio.h>\nint main(\n int argc,\n char **argv\n) { printf("arg:%s\\n", argv[1]); }')
	compile()
	assert(vim.bo.buftype ~= "terminal", "missing args must not run")
	assert(vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == "// args = ")
	assert(notices[#notices]:find("Fill in", 1, true))
	assert(vim.api.nvim_win_get_cursor(0)[1] == 1)
	local count = vim.api.nvim_buf_line_count(buf)
	compile()
	assert(vim.api.nvim_buf_line_count(buf) == count, "must not duplicate the placeholder")
	vim.api.nvim_buf_set_lines(buf, 0, 1, false, { '// args = "two words"' })
	compile()
	output("arg:two words")

	open("cpp.cpp", '#include <iostream>\nint main() { std::cout << "cpp-ok" << std::endl; }', "cpp")
	compile()
	output("cpp-ok")

	open("make.c", '// make\n// args = hi\n#include <stdio.h>\nint main(int argc, char **argv) { printf("make:%s\\n", argv[1]); }')
	vim.fn.writefile({ "all:", "\tgcc make.c -o make" }, root .. "/Makefile")
	compile()
	output("make:hi")

	open("fail.c", '// make\n#include <stdio.h>\nint main(void) { puts("MUST-NOT-RUN"); }')
	vim.fn.writefile({ "#!/bin/sh", "echo MUST-NOT-RUN" }, root .. "/fail")
	vim.fn.setfperm(root .. "/fail", "rwx------")
	vim.fn.writefile({ "all:", "\tfalse" }, root .. "/Makefile")
	compile()
	vim.fn.chansend(vim.bo.channel, "printf 'failure-check-done\\n'\n")
	output("failure-check-done")
	for _, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
		assert(line ~= "MUST-NOT-RUN", "failed build must not run a stale binary")
	end

	-- The school profile must keep the same fixed binding.
	if vim.bo.buftype == "terminal" then vim.cmd("Floaterminal") end
	require("school").setup()
	assert(vim.fn.maparg("<M-c>", "n", false, true).callback == compile)
	print("PASS: no args, void, multiline main, argument prompt/retry, quoted paths/args, C++, make, failed build, school binding")
end

local ok, err = xpcall(test, debug.traceback)
vim.fn.delete(root, "rf")
if not ok then error(err) end
