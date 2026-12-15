# My Neovim plugin config!

			                                                                     
			       ████ ██████           █████      ██                     
			      ███████████             █████                             
			      █████████ ███████████████████ ███   ███████████   
			     █████████  ███    █████████████ █████ ██████████████   
			    █████████ ██████████ █████████ █████ █████ ████ █████   
			  ███████████ ███    ███ █████████ █████ █████ ████ █████  
			 ██████  █████████████████████ ████ █████ █████ ████ ██████ 
			                                                                       
			                                                                       
			                                                                       
			 								    	duner kebab	         			 

## How to setup
```bash
rm ~/.config/nvim
ln -s my-vim-env/nvim ~/.config/nvim
```

## C/C++ debugger

Both the daily and school profiles use nvim-dap with `lldb-dap` on PATH. On DGX,
`~/.local/bin/lldb-dap` points to the installed LLVM 23 adapter. The local school
Docker candidate supplies LLVM 18. No debugger service or listening port is used.

| Key | Action |
| --- | --- |
| Space db | Toggle breakpoint on the current line |
| Space dc | Select a launch configuration, or continue a paused program |
| Space do | Step over |
| Space di | Step into |
| Space dO | Step out |
| Space dv | Toggle local variables sidebar; Enter expands arrays/structs |
| Space ds | Toggle call stack |
| Space dh | Inspect expression under cursor |
| Space dr | Toggle debugger REPL |
| Space dq | Stop debugging |

Choose **Build and debug current file** for a standalone C/C++ file. It saves the
buffer and builds a unique temporary executable with GCC/G++, `-g -O0` and frame
pointers. Neovim removes it on exit; existing project files and symlinks are never
used as build outputs. Failed compilation aborts. Set a breakpoint before
starting. Arguments come from `// args = "two words" 123`; quotes group arguments,
but shell expansion and redirection are not performed. The terminal split accepts
`scanf`/stdin and displays program output.

For multi-file/Make/CMake projects, build with `-g -O0` yourself and choose
**Debug existing executable**, which prompts for its path and arguments and uses
Neovim's working directory. Alt-C remains the separate compile-and-run action.

Test the actual loaded configuration:

```bash
nvim --headless '+luafile /home/xaj/my-vim-env/nvim/tests/debug_c.lua'
```

The test covers C/C++, breakpoints, locals rendering, expressions, stepping,
stack traces, quoted paths/arguments, stdin/stdout, exit, termination, failed
builds and preservation of existing files/symlinks with same-stem C/C++ sources.
It must complete without scheduled Lua errors. Mac debugging has not been
verified.
