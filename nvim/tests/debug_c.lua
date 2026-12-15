-- Load with the real config: nvim --headless '+luafile /absolute/path/debug_c.lua'
local dap = require("dap")
local root = vim.fn.tempname() .. " debug space"
vim.fn.mkdir(root, "p")
local notices = {}
local notify = vim.notify
vim.notify = function(msg, level, opts)
	notices[#notices + 1] = tostring(msg)
	if level == vim.log.levels.ERROR then io.stderr:write(tostring(msg) .. "\n") end
end
local stops, exits = 0, 0
local stop_reason
local exit_code

dap.listeners.after.event_stopped.debug_test = function(_, event)
	stops = stops + 1
	stop_reason = event.reason
end
dap.listeners.after.event_exited.debug_test = function(_, event)
	exits = exits + 1
	exit_code = event.exitCode
end

local function wait_for(predicate, label)
	assert(vim.wait(20000, predicate, 20), label .. "\n" .. table.concat(notices, "\n"))
end

local function scopes_ready()
	wait_for(function()
		local s = dap.session()
		local scopes = s and s.current_frame and s.current_frame.scopes
		return scopes and vim.iter(scopes):all(function(scope)
			return scope.expensive or scope.variables ~= nil
		end)
	end, "Scopes did not finish loading")
	-- Allow live widgets to consume the same responses before another step.
	vim.wait(100)
end

local function stopped_at(line, before)
	wait_for(function()
		local s = dap.session()
		return stops > before and s and s.current_frame and s.current_frame.line == line
	end, "Did not stop at line " .. line)
	scopes_ready()
end

local function request(command, args)
	local done, result, failure = false
	dap.session():request(command, args, function(err, response)
		failure, result, done = err, response, true
	end)
	wait_for(function() return done end, command .. " timed out")
	assert(not failure, vim.inspect(failure))
	return result
end

local function evaluate(expression)
	local s = dap.session()
	return request("evaluate", { expression = expression, frameId = s.current_frame.id, context = "watch" }).result
end

local function open(name, lines)
	vim.cmd("enew!")
	vim.cmd("file " .. vim.fn.fnameescape(root .. "/" .. name))
	vim.bo.swapfile = false
	vim.bo.filetype = name:match("%.cpp$") and "cpp" or "c"
	vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
end

local function test()
	assert(vim.fn.executable("lldb-dap") == 1)
	assert(vim.fn.maparg("<leader>db", "n", false, true).callback == dap.toggle_breakpoint)
	for key, callback in pairs({ dc = dap.continue, ["do"] = dap.step_over, di = dap.step_into, dO = dap.step_out }) do
		assert(vim.fn.maparg("<leader>" .. key, "n", false, true).callback == callback)
	end
	for _, key in ipairs({ "<F5>", "<F10>", "<F11>", "<F12>" }) do
		assert(vim.fn.maparg(key, "n") == "", "Debugger must not bind function keys")
	end
	-- Existing buffer-delete binding is not stolen by debugging.
	assert(vim.fn.maparg("<leader>dl", "n", false, true).callback)
	open("main file.c", {
		'// args = "two words"',
		'#include <stdio.h>',
		'static int twice(int x) {',
		'  return x * 2;',
		'}',
		'int main(int argc, char **argv) {',
		'  int value = 21;',
		'  int answer = twice(value);',
		'  printf("answer=%d arg=%s\\n", answer, argv[1]);',
		'  int input = 0;',
		'  scanf("%d", &input);',
		'  printf("input=%d\\n", input);',
		'  return 0;',
		'}',
	})
	vim.fn.writefile({ "existing file" }, root .. "/main file.debug")
	vim.api.nvim_win_set_cursor(0, { 8, 0 })
	dap.toggle_breakpoint()
	dap.run(dap.configurations.c[1])
	stopped_at(8, 0)
	assert(stop_reason == "breakpoint")
	local c_binary = dap.session().config.program
	assert(vim.fn.filereadable(c_binary) == 1)
	assert(vim.fn.readfile(root .. "/main file.debug")[1] == "existing file")
	assert(evaluate("value") == "21")
	assert(evaluate("argc") == "2")
	assert(evaluate("argv[1]"):find("two words", 1, true))
	local scopes = request("scopes", { frameId = dap.session().current_frame.id }).scopes
	local locals = request("variables", { variablesReference = scopes[1].variablesReference }).variables
	assert(vim.iter(locals):any(function(v) return v.name == "value" and v.value == "21" end))
	-- Render the actual variable sidebar, not just protocol requests.
	vim.fn.maparg("<leader>dv", "n", false, true).callback()
	wait_for(function()
		for _, buf in ipairs(vim.api.nvim_list_bufs()) do
			if table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n"):find("value", 1, true)
				and vim.bo[buf].buftype == "nofile" then return true end
		end
	end, "Variables sidebar did not render")
	-- Let the widget finish its asynchronous scope requests before stepping.
	vim.wait(300)
	vim.fn.maparg("<leader>dv", "n", false, true).callback()
	local before = stops
	dap.step_into()
	wait_for(function()
		local s = dap.session()
		return stops > before and s and s.current_frame and s.current_frame.name:find("twice", 1, true)
	end, "Step into failed")
	scopes_ready()
	assert(evaluate("x") == "21")
	assert(#request("stackTrace", { threadId = dap.session().stopped_thread_id }).stackFrames >= 2)
	before = stops
	dap.step_out()
	wait_for(function()
		local s = dap.session()
		return stops > before and s and s.current_frame and s.current_frame.name:find("main", 1, true)
	end, "Step out failed")
	scopes_ready()
	-- GCC on ARM64 can stop before the caller stores the return value.
	if dap.session().current_frame.line == 8 then
		before = stops
		dap.step_over()
		stopped_at(9, before)
	end
	assert(dap.session().current_frame.line == 9)
	assert(evaluate("answer") == "42")
	before = stops
	dap.step_over()
	stopped_at(10, before)
	-- scanf must accept terminal input with Docker's default security settings.
	local term = assert(dap.session().term_buf)
	vim.fn.chansend(vim.bo[term].channel, "37\n")
	dap.continue()
	wait_for(function() return exits == 1 and dap.session() == nil end, "C program did not finish")
	assert(exit_code == 0)
	local output = table.concat(vim.api.nvim_buf_get_lines(term, 0, -1, false), "\n")
	assert(output:find("answer=42 arg=two words", 1, true), output)
	assert(output:find("input=37", 1, true), output)
	dap.clear_breakpoints()
	vim.fn.delete(root .. "/main file.debug")
	vim.fn.writefile({ "protected target" }, root .. "/protected")
	assert(vim.uv.fs_symlink(root .. "/protected", root .. "/main file.debug"))
	open("main file.cpp", { "int main() {", "  int value = 5;", "  return value - 5;", "}" })
	vim.api.nvim_win_set_cursor(0, { 3, 0 })
	dap.toggle_breakpoint()
	before = stops
	dap.run(dap.configurations.cpp[1])
	stopped_at(3, before)
	assert(evaluate("value") == "5")
	local cpp_binary = dap.session().config.program
	assert(cpp_binary ~= c_binary, "Same-stem C/C++ sources must not share outputs")
	assert(vim.fn.filereadable(c_binary) == 1)
	assert(vim.uv.fs_lstat(root .. "/main file.debug").type == "link")
	assert(vim.fn.readfile(root .. "/protected")[1] == "protected target")
	dap.terminate()
	wait_for(function() return dap.session() == nil end, "Terminate failed")
	-- Exercise the project launch path with a prebuilt executable.
	local input = vim.fn.input
	vim.fn.input = function(prompt)
		return prompt == "Executable: " and cpp_binary or '"project arg"'
	end
	before = stops
	dap.run(dap.configurations.cpp[2])
	stopped_at(3, before)
	vim.fn.input = input
	assert(dap.session().config.program == cpp_binary)
	assert(dap.session().config.args[1] == "project arg")
	local previous_exits = exits
	dap.continue()
	wait_for(function() return exits > previous_exits and dap.session() == nil end, "Project executable did not finish")
	assert(exit_code == 0)
	dap.clear_breakpoints()
	open("broken.c", { "int main(void) { THIS IS INVALID }" })
	local config = dap.configurations.c[1]
	assert(config.program() == dap.ABORT, "Failed compilation must abort")
	-- A stale binary must not run after a failed recompilation either.
	vim.fn.writefile({ "stale" }, root .. "/broken.debug")
	assert(config.program() == dap.ABORT)
	assert(vim.fn.readfile(root .. "/broken.debug")[1] == "stale")
	assert(dap.session() == nil)
	print("PASS: C breakpoint, quoted paths/args, locals sidebar, evaluation, step into/out/over, stack, scanf/stdout, exit, C++, project executable, terminate, compile failure, existing files/symlinks, same-stem sources")
end

local ok, err = xpcall(test, debug.traceback)
vim.notify = notify
if dap.session() then
	dap.terminate()
	vim.wait(5000, function() return dap.session() == nil end, 20)
end
for _, client in ipairs(vim.lsp.get_clients()) do client:stop(true) end
vim.fn.delete(root, "rf")
if not ok then
	io.stderr:write(err .. "\n")
	vim.cmd("cquit 1")
else
	vim.cmd("qa!")
end
