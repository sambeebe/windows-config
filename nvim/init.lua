vim.g.mapleader = " "

vim.g.maplocalleader = " "
vim.g.have_nerd_font = false

-- Feature toggles (all disabled by default)
vim.g.lsp_enabled = false
vim.g.format_on_save_enabled = false

-- Use system clipboard as default register
vim.opt.clipboard = "unnamedplus"

-- Over SSH, yank to the local machine's clipboard with OSC 52 (the terminal
-- does the copy). Copy only: Windows Terminal ignores OSC 52 read requests, so
-- "+p pastes the last yank instead. Paste local text with the terminal's paste.
if vim.env.SSH_TTY or vim.env.SSH_CONNECTION then
	local osc52 = require("vim.ui.clipboard.osc52")
	local last = { lines = {}, regtype = "v" }
	local function copy(reg)
		local send = osc52.copy(reg)
		return function(lines, regtype)
			last = { lines = lines, regtype = regtype }
			send(lines, regtype)
		end
	end
	local function paste()
		return { last.lines, last.regtype }
	end
	vim.g.clipboard = {
		name = "OSC 52 (copy only)",
		copy = { ["+"] = copy("+"), ["*"] = copy("*") },
		paste = { ["+"] = paste, ["*"] = paste },
	}
end

local function set_terminal_folder_title()
	local cwd = vim.fn.getcwd()
	local title = vim.fn.fnamemodify(cwd, ":t")

	if title == "" then
		title = cwd
	end

	vim.o.title = true
	vim.o.titlestring = title
end

set_terminal_folder_title()
vim.api.nvim_create_autocmd({ "VimEnter", "DirChanged", "BufEnter" }, {
	group = vim.api.nvim_create_augroup("terminal-folder-title", { clear = true }),
	callback = set_terminal_folder_title,
})

vim.o.number = true
vim.o.mouse = "a"
vim.o.showmode = false

vim.o.breakindent = true
vim.o.undofile = true
vim.o.ignorecase = true
vim.o.smartcase = true
vim.o.signcolumn = "yes"
vim.o.updatetime = 250
vim.o.timeoutlen = 300
vim.o.splitright = true
vim.o.splitbelow = true
vim.o.list = true
vim.opt.listchars = { tab = "» ", trail = "·", nbsp = "␣" }
vim.o.inccommand = "split"
vim.o.cursorline = true
vim.o.scrolloff = 10
vim.o.confirm = true
vim.keymap.set("n", "<Esc>", "<cmd>nohlsearch<CR>")
vim.keymap.set("n", "<leader>q", vim.diagnostic.setloclist, { desc = "Open diagnostic [Q]uickfix list" })

-- Remove the default 's' binding to free it up for mini.surround
vim.keymap.set("n", "s", "<Nop>", { noremap = true })
-- Remap the built-in 's' command to 'cl' which does the same thing
vim.keymap.set("n", "cl", "s", { desc = "Substitute character (remapped from 's')" })
vim.api.nvim_create_autocmd("TextYankPost", {
	desc = "Highlight when yanking (copying) text",
	group = vim.api.nvim_create_augroup("kickstart-highlight-yank", { clear = true }),
	callback = function()
		vim.hl.on_yank()
	end,
})

-- Initialize vim-plug
vim.cmd([[
  call plug#begin('~/AppData/Local/nvim/plugged')

  " Core plugins
  Plug 'NMAC427/guess-indent.nvim'
  Plug 'lewis6991/gitsigns.nvim'
  Plug 'folke/which-key.nvim'

  " Telescope and dependencies
  Plug 'nvim-telescope/telescope.nvim'
  Plug 'nvim-lua/plenary.nvim'
  Plug 'nvim-telescope/telescope-fzf-native.nvim', { 'do': 'make' }
  Plug 'nvim-telescope/telescope-ui-select.nvim'
  Plug 'nvim-tree/nvim-web-devicons'

  " LSP and completion
  Plug 'neovim/nvim-lspconfig'
  Plug 'williamboman/mason.nvim'
  Plug 'williamboman/mason-lspconfig.nvim'
  Plug 'WhoIsSethDaniel/mason-tool-installer.nvim'
  Plug 'j-hui/fidget.nvim'
  Plug 'saghen/blink.cmp'
  Plug 'folke/lazydev.nvim'

  " Snippets
  Plug 'L3MON4D3/LuaSnip', { 'tag': 'v2.*', 'do': 'make install_jsregexp' }

  " Formatting
  Plug 'stevearc/conform.nvim'

  " UI and colorscheme
  Plug 'folke/tokyonight.nvim'
  Plug 'folke/todo-comments.nvim'
  Plug 'echasnovski/mini.nvim'
  Plug 'https://github.com/nvim-lualine/lualine.nvim'
  " Treesitter
  Plug 'nvim-treesitter/nvim-treesitter', { 'do': ':TSUpdate' }
  Plug 'https://github.com/chentoast/marks.nvim'
  Plug 'https://github.com/svermeulen/vim-cutlass'
  Plug 'https://github.com/smoka7/hop.nvim'
  Plug 'https://github.com/sisoe24/nuketools.nvim'
  Plug 'nvim-lua/plenary.nvim'
  Plug 'https://github.com/eldritch-theme/eldritch.nvim'
  Plug 'greggh/claude-code.nvim'

  " Diff viewers
  Plug 'sindrets/diffview.nvim'
  call plug#end()
]])

-- Guess indent setup
require("guess-indent").setup()

-- Gitsigns setup
require("gitsigns").setup({
	signs = {
		add = { text = "+" },
		change = { text = "~" },
		delete = { text = "_" },
		topdelete = { text = "‾" },
		changedelete = { text = "~" },
	},
})

-- Which-key setup
require("which-key").setup({
	delay = 0,
	icons = {
		mappings = vim.g.have_nerd_font,
		keys = vim.g.have_nerd_font and {} or {
			Up = "<Up> ",
			Down = "<Down> ",
			Left = "<Left> ",
			Right = "<Right> ",
			C = "<C-…> ",
			M = "<M-…> ",
			D = "<D-…> ",
			S = "<S-…> ",
			CR = "<CR> ",
			Esc = "<Esc> ",
			ScrollWheelDown = "<ScrollWheelDown> ",
			ScrollWheelUp = "<ScrollWheelUp> ",
			NL = "<NL> ",
			BS = "<BS> ",
			Space = "<Space> ",
			Tab = "<Tab> ",
			F1 = "<F1>",
			F2 = "<F2>",
			F3 = "<F3>",
			F4 = "<F4>",
			F5 = "<F5>",
			F6 = "<F6>",
			F7 = "<F7>",
			F8 = "<F8>",
			F9 = "<F9>",
			F10 = "<F10>",
			F11 = "<F11>",
			F12 = "<F12>",
		},
	},
	spec = {
		{ "<leader>s", group = "[S]earch" },
		{ "<leader>t", group = "[T]oggle" },
		{ "<leader>h", group = "Git [H]unk", mode = { "n", "v" } },
		{ "<leader>d", group = "[D]iff" },
	},
})

-- Telescope setup
require("telescope").setup({
	extensions = {
		["ui-select"] = {
			require("telescope.themes").get_dropdown(),
		},
	},

	defaults = {
		layout_strategy = "vertical",
		previewer = true,
		layout_config = {
			height = 0.95,
			width = 0.95,

			-- split the space: preview ~40%, results fill remaining space, prompt at bottom
			preview_height = 0.4, -- middle section
			prompt_position = "bottom",
		},
	},

	pickers = {
		find_files = {
			layout_strategy = "vertical",
			previewer = true,
			layout_config = {
				height = 0.95,
				width = 0.95,

				-- split the space: preview ~40%, results fill remaining space, prompt at bottom
				preview_height = 0.4, -- middle section
				prompt_position = "bottom",
			},
		},
	},
})

pcall(require("telescope").load_extension, "fzf")
pcall(require("telescope").load_extension, "ui-select")

local builtin = require("telescope.builtin")
local function telescope_buffer_dir()
	local file = vim.api.nvim_buf_get_name(0)
	if file == "" then
		return vim.fn.getcwd()
	end

	return vim.fn.fnamemodify(file, ":p:h")
end

local function find_files_in_buffer_dir()
	builtin.find_files({
		cwd = telescope_buffer_dir(),
		prompt_title = "Find Files (Buffer Dir)",
	})
end

local function live_grep_in_buffer_dir()
	builtin.live_grep({
		cwd = telescope_buffer_dir(),
		prompt_title = "Live Grep (Buffer Dir)",
	})
end

vim.keymap.set("n", "<leader>sh", builtin.help_tags, { desc = "[S]earch [H]elp" })
vim.keymap.set("n", "<leader>sk", builtin.keymaps, { desc = "[S]earch [K]eymaps" })
vim.keymap.set("n", "<leader>sf", builtin.find_files, { desc = "[S]earch [F]iles" })
vim.keymap.set("n", "<leader>sF", find_files_in_buffer_dir, { desc = "[S]earch Files in Buffer Dir" })
vim.keymap.set("n", "<leader>ss", builtin.builtin, { desc = "[S]earch [S]elect Telescope" })
vim.keymap.set("n", "<leader>sw", builtin.grep_string, { desc = "[S]earch current [W]ord" })
vim.keymap.set("n", "<leader>sg", builtin.live_grep, { desc = "[S]earch by [G]rep" })
vim.keymap.set("n", "<leader>sG", live_grep_in_buffer_dir, { desc = "[S]earch by [G]rep in Buffer Dir" })
vim.keymap.set("n", "<leader>sd", builtin.diagnostics, { desc = "[S]earch [D]iagnostics" })
vim.keymap.set("n", "<leader>sr", builtin.resume, { desc = "[S]earch [R]esume" })
vim.keymap.set("n", "<leader>s.", builtin.oldfiles, { desc = '[S]earch Recent Files ("." for repeat)' })
vim.keymap.set("n", "<leader>ff", builtin.buffers, { desc = "[ ] Find existing buffers" })
vim.keymap.set("n", "<leader>/", function()
	builtin.current_buffer_fuzzy_find(require("telescope.themes").get_dropdown({
		winblend = 10,
		previewer = false,
	}))
end, { desc = "[/] Fuzzily search in current buffer" })
vim.keymap.set("n", "<leader>s/", function()
	builtin.live_grep({
		grep_open_files = true,
		prompt_title = "Live Grep in Open Files",
	})
end, { desc = "[S]earch [/] in Open Files" })
vim.keymap.set("n", "<leader>sn", function()
	builtin.find_files({ cwd = vim.fn.stdpath("config") })
end, { desc = "[S]earch [N]eovim files" })

vim.api.nvim_create_user_command("Latest", function()
	local cwd = vim.fn.getcwd()
	local entries = vim.fn.readdir(cwd)
	local newest, newest_time = nil, -1
	for _, name in ipairs(entries) do
		local full = cwd .. "/" .. name
		local st = vim.uv.fs_stat(full)
		if st and st.type == "file" then
			local t = st.mtime.sec
			if t > newest_time then
				newest_time = t
				newest = full
			end
		end
	end
	if newest then
		vim.cmd.edit(vim.fn.fnameescape(newest))
	else
		vim.notify("No files in " .. cwd, vim.log.levels.WARN)
	end
end, { desc = "Edit newest file in cwd" })

-- Lazydev setup
require("lazydev").setup({
	library = {
		{ path = "${3rd}/luv/library", words = { "vim%.uv" } },
	},
})

-- Mason setup (disabled by default - uncomment to enable)
-- require("mason").setup()

-- Fidget setup
require("fidget").setup()

-- LSP configuration
vim.api.nvim_create_autocmd("LspAttach", {
	group = vim.api.nvim_create_augroup("kickstart-lsp-attach", { clear = true }),
	callback = function(event)
		local map = function(keys, func, desc, mode)
			mode = mode or "n"
			vim.keymap.set(mode, keys, func, { buffer = event.buf, desc = "LSP: " .. desc })
		end
		map("grn", vim.lsp.buf.rename, "[R]e[n]ame")
		map("gra", vim.lsp.buf.code_action, "[G]oto Code [A]ction", { "n", "x" })
		map("grr", require("telescope.builtin").lsp_references, "[G]oto [R]eferences")
		map("gri", require("telescope.builtin").lsp_implementations, "[G]oto [I]mplementation")
		map("grd", require("telescope.builtin").lsp_definitions, "[G]oto [D]efinition")
		map("grD", vim.lsp.buf.declaration, "[G]oto [D]eclaration")
		map("gO", require("telescope.builtin").lsp_document_symbols, "Open Document Symbols")
		map("gW", require("telescope.builtin").lsp_dynamic_workspace_symbols, "Open Workspace Symbols")
		map("grt", require("telescope.builtin").lsp_type_definitions, "[G]oto [T]ype Definition")

		local function client_supports_method(client, method, bufnr)
			if vim.fn.has("nvim-0.11") == 1 then
				return client:supports_method(method, bufnr)
			else
				return client.supports_method(method, { bufnr = bufnr })
			end
		end

		local client = vim.lsp.get_client_by_id(event.data.client_id)
		if
			client
			and client_supports_method(client, vim.lsp.protocol.Methods.textDocument_documentHighlight, event.buf)
		then
			local highlight_augroup = vim.api.nvim_create_augroup("kickstart-lsp-highlight", { clear = false })
			vim.api.nvim_create_autocmd({ "CursorHold", "CursorHoldI" }, {
				buffer = event.buf,
				group = highlight_augroup,
				callback = vim.lsp.buf.document_highlight,
			})
			vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
				buffer = event.buf,
				group = highlight_augroup,
				callback = vim.lsp.buf.clear_references,
			})
			vim.api.nvim_create_autocmd("LspDetach", {
				group = vim.api.nvim_create_augroup("kickstart-lsp-detach", { clear = true }),
				callback = function(event2)
					vim.lsp.buf.clear_references()
					vim.api.nvim_clear_autocmds({ group = "kickstart-lsp-highlight", buffer = event2.buf })
				end,
			})
		end

		if client and client_supports_method(client, vim.lsp.protocol.Methods.textDocument_inlayHint, event.buf) then
			map("<leader>th", function()
				vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = event.buf }))
			end, "[T]oggle Inlay [H]ints")
		end
	end,
})

vim.diagnostic.config({
	severity_sort = true,
	float = { border = "rounded", source = "if_many" },
	underline = { severity = vim.diagnostic.severity.ERROR },
	signs = false,
	virtual_text = {
		source = "if_many",
		spacing = 2,
		format = function(diagnostic)
			local diagnostic_message = {
				[vim.diagnostic.severity.ERROR] = diagnostic.message,
				[vim.diagnostic.severity.WARN] = diagnostic.message,
				[vim.diagnostic.severity.INFO] = diagnostic.message,
				[vim.diagnostic.severity.HINT] = diagnostic.message,
			}
			return diagnostic_message[diagnostic.severity]
		end,
	},
})

-- Disable diagnostics by default (since LSP starts disabled)
-- vim.diagnostic.disable()

-- Blink.cmp setup
-- local capabilities = require("blink.cmp").get_lsp_capabilities()
--
-- require("blink.cmp").setup({
-- keymap = {
-- preset = "default",
-- },
-- appearance = {
-- nerd_font_variant = "mono",
-- },
-- completion = {
-- documentation = { auto_show = false, auto_show_delay_ms = 500 },
-- },
-- sources = {
-- default = { "lsp", "path", "snippets", "lazydev" },
-- providers = {
-- lazydev = { module = "lazydev.integrations.blink", score_offset = 100 },
-- },
-- },
-- snippets = { preset = "luasnip" },
-- fuzzy = { implementation = "lua" },
-- signature = { enabled = true },
-- })

-- LuaSnip setup
require("luasnip").setup()

-- Mason-lspconfig setup
local servers = {
	lua_ls = {
		settings = {
			Lua = {
				completion = {
					callSnippet = "Replace",
				},
			},
		},
	},
}

local ensure_installed = vim.tbl_keys(servers or {})
vim.list_extend(ensure_installed, {
	"stylua", -- Used to format Lua code
})

-- Mason tool installer (disabled by default - uncomment to enable)
-- require("mason-tool-installer").setup({ ensure_installed = ensure_installed })

-- Store server configs but don't start them yet
local server_configs = {}

-- Mason LSP config (disabled by default - uncomment to enable)
-- require("mason-lspconfig").setup({
-- 	ensure_installed = {},
-- 	automatic_installation = false,
-- 	handlers = {
-- 		function(server_name)
-- 			local server = servers[server_name] or {}
-- 			server.capabilities = vim.tbl_deep_extend("force", {}, server.capabilities or {})
-- 			-- Store config but only start server if LSP is enabled
-- 			server_configs[server_name] = server
-- 			if vim.g.lsp_enabled then
-- 				require("lspconfig")[server_name].setup(server)
-- 			end
-- 		end,
-- 	},
-- })

-- Conform setup
require("conform").setup({
	notify_on_error = false,
	format_on_save = function(bufnr)
		-- Only format on save if enabled
		if not vim.g.format_on_save_enabled then
			return nil
		end

		local disable_filetypes = { c = true, cpp = true }
		if disable_filetypes[vim.bo[bufnr].filetype] then
			return nil
		else
			return {
				timeout_ms = 500,
				lsp_format = "fallback",
			}
		end
	end,
	formatters_by_ft = {
		lua = { "stylua" },
	},
})

-- Format keymap
vim.keymap.set("", "<leader>f", function()
	require("conform").format({ async = true, lsp_format = "fallback" })
end, { desc = "[F]ormat buffer" })

-- Tokyonight setup
require("tokyonight").setup({
	styles = {
		comments = { italic = false },
	},
})
vim.cmd.colorscheme("tokyonight-night")
--
-- -- Subtle mode-based background color changes
-- local function update_bg_for_mode()
-- 	local mode = vim.api.nvim_get_mode().mode
--
-- 	if mode == "i" then
-- 		-- Insert mode: slightly blue tint
-- 		vim.api.nvim_set_hl(0, "Normal", { bg = "#1a1e2e" })
-- 	elseif mode == "v" or mode == "V" or mode == "" then
-- 		-- Visual mode: slightly purple tint
-- 		vim.api.nvim_set_hl(0, "Normal", { bg = "#1e1a2e" })
-- 	elseif mode == "R" then
-- 		-- Replace mode: slightly red tint
-- 		vim.api.nvim_set_hl(0, "Normal", { bg = "#2e1a1a" })
-- 	else
-- 		-- Normal mode: default tokyonight background
-- 		vim.api.nvim_set_hl(0, "Normal", { bg = "#1a1b26" })
-- 	end
-- end
--
-- -- Trigger on mode change
-- vim.api.nvim_create_autocmd("ModeChanged", {
-- 	pattern = "*",
-- 	callback = update_bg_for_mode,
-- })
--
-- -- Set initial background
-- update_bg_for_mode()

-- Todo-comments setup
require("todo-comments").setup({ signs = false })

-- Mini.nvim setup
require("mini.ai").setup({ n_lines = 500 })

-- Set up mini.surround with simplified keys
require("mini.surround").setup({
	-- Use shorter keys
	-- Module mappings. Use `''` (empty string) to disable one.
	mappings = {
		add = "s", -- Add surrounding in Normal and Visual modes
		delete = "sd", -- Delete surrounding
		find = "sf", -- Find surrounding (to the right)
		find_left = "sF", -- Find "surrounding" ;(to the left)
		highlight = "sh", -- Highlight surrounding
		replace = "sr", -- Replace surrounding
		update_n_lines = "sn", -- Update `n_lines`
		suffix_last = "l", -- Suffix to search with "prev" method
		suffix_next = "n", -- Suffix to  search  with "next" method
	},
})

-- STATUS LINE
local function current_drive()
	local drive = vim.fn.getcwd():match("^([A-Za-z]:)")

	if drive then
		return drive:upper()
	end

	return ""
end

local function current_folder()
	local cwd = vim.fn.getcwd()
	local trimmed = cwd:gsub("[/\\]+$", "")
	local folder = trimmed:match("[^/\\]+$")

	if folder and folder ~= "" then
		return folder
	end

	return cwd
end

-- Full cwd-relative breadcrumb option, if you want it later:
-- local function current_path_from_cwd()
-- 	local cwd = vim.fn.getcwd()
-- 	local cwd_trimmed = cwd:gsub("[/\\]+$", "")
-- 	local cwd_name = cwd_trimmed:match("[^/\\]+$")
-- 	local file = vim.fn.expand("%:.")
-- 	local parts = {}
--
-- 	if cwd_name and cwd_name ~= "" then
-- 		table.insert(parts, cwd_name)
-- 	end
--
-- 	for part in file:gmatch("[^/\\]+") do
-- 		if part ~= "." and part ~= "" then
-- 			table.insert(parts, part)
-- 		end
-- 	end
--
-- 	return table.concat(parts, " / ")
-- end

require("lualine").setup({
	options = {
		icons_enabled = true,
		theme = "auto",
		component_separators = { left = "", right = "" },
		section_separators = { left = "", right = "" },
		disabled_filetypes = {
			statusline = {},
			winbar = {},
		},
		ignore_focus = {},
		always_divide_middle = true,
		always_show_tabline = true,
		globalstatus = false,
		refresh = {
			statusline = 200,
			tabline = 1000,
			winbar = 1000,
			refresh_time = 16, -- ~60fps
			events = {
				"WinEnter",
				"BufEnter",
				"BufWritePost",
				"SessionLoadPost",
				"FileChangedShellPost",
				"VimResized",
				"Filetype",
				"CursorMoved",
				"CursorMovedI",
				"ModeChanged",
			},
		},
	},
	sections = {
		lualine_a = { "mode" },
		lualine_b = { "branch", "diff", "diagnostics" },
		lualine_c = { current_drive, current_folder, "filename" },
		lualine_x = { "encoding", "fileformat", "filetype" },
		lualine_y = { "progress" },
		lualine_z = { "location" },
	},
	inactive_sections = {
		lualine_a = {},
		lualine_b = {},
		lualine_c = { current_drive, current_folder, "filename" },
		lualine_x = { "location" },
		lualine_y = {},
		lualine_z = {},
	},
	tabline = {},
	winbar = {},
	inactive_winbar = {},
	extensions = {},
})

-- Treesitter setup. nvim-treesitter's `main` branch (a rewrite) dropped the
-- nvim-treesitter.configs module, and a fresh :PlugInstall gets `main`, so only
-- configure it when the module exists (the `master` branch).
local ts_ok, ts_configs = pcall(require, "nvim-treesitter.configs")
if ts_ok then
	ts_configs.setup({
		ensure_installed = {
			"bash",
			"c",
			"diff",
			"html",
			"lua",
			"luadoc",
			"markdown",
			"markdown_inline",
			"query",
			"vim",
			"vimdoc",
		},
		auto_install = false,
		highlight = {
			enable = true,
			additional_vim_regex_highlighting = { "ruby" },
		},
		indent = { enable = true, disable = { "ruby" } },
	})
end

-- Add this to your config
vim.keymap.set("n", "<leader>nk", function()
	local data = vim.fn.json_encode({
		text = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n"),
		file = "",
		formatText = "0",
	})
	local socket = vim.loop.new_tcp()
	socket:connect("127.0.0.1", 54321, function(err)
		if not err then
			socket:write(data, function()
				socket:close()
			end)
		end
	end)
end, { desc = "Send buffer to Nuke" })

vim.keymap.set("n", "<leader>ni", function()
	-- Execute PowerShell with the 'nki' command and wait for completion
	print("Executing PowerShell command 'nki'...")
	local result = vim.fn.system('pwsh.exe -Command "nki"')
	print("PowerShell command 'nki' completed")

	-- After PowerShell completes, send the specific Python file to Nuke
	local python_file_path = vim.fn.expand("~/.nuke/tlmPipeline/__init__.py")

	-- Check if the file exists
	if vim.fn.filereadable(python_file_path) == 1 then
		-- Read the Python file content
		local file_content = vim.fn.readfile(python_file_path)
		local text = table.concat(file_content, "\n")

		-- Send to Nuke using the same method as the nuketools plugin
		local data = vim.fn.json_encode({
			text = text,
			file = python_file_path,
			formatText = "0",
		})

		local socket = vim.loop.new_tcp()
		socket:connect("127.0.0.1", 54321, function(err)
			if not err then
				socket:write(data, function()
					socket:close()
					print("Python file sent to Nuke: " .. python_file_path)
				end)
			else
				print("Error connecting to Nuke: " .. err)
			end
		end)
	else
		print("Python file not found: " .. python_file_path)
	end
end, { desc = "Execute PowerShell nki command and send Python file to Nuke" })

-- Auto open Telescope when Neovim is started in a directory
-- Auto open Telescope when Neovim is started in a directory, but not when opening a file
vim.api.nvim_create_autocmd("VimEnter", {
	pattern = "*",
	callback = function()
		-- Check if Neovim was opened without a file argument
		if vim.fn.argc() == 0 and vim.fn.isdirectory(vim.fn.getcwd()) == 1 then
			-- Open Telescope's find_files when no file is specified and we're in a directory
			vim.cmd("Telescope find_files")
		end
	end,
})

-- Marks

-- require("marks").setup({
-- default_mappings = true,
-- builtin_marks = { ".", "<", ">", "^" },
-- cyclic = true,
-- force_write_shada = false,
-- refresh_interval = 250,
-- sign_priority = { lower = 10, upper = 15, builtin = 8, bookmark = 20 },
-- excluded_filetypes = {},
-- excluded_buftypes = {},
-- bookmark_0 = {
-- sign = "⚑",
-- virt_text = "hello world",
-- annotate = false,
-- },
-- mappings = {
-- next = ">", -- Go to next mark with )
-- prev = "<", -- Go to previous mark with (
-- },
-- })

-- Create custom command to copy file path
vim.api.nvim_create_user_command("C", function()
	local full_path = vim.fn.expand("%:p")
	vim.fn.setreg("+", full_path)
	print("Copied: " .. full_path)
end, {})

-- Create custom command to execute PowerShell's "e" command
vim.api.nvim_create_user_command("F", function()
	-- Execute PowerShell with the 'e' command
	vim.fn.system('powershell.exe -Command "e"')
	-- Print a confirmation message
	print("PowerShell command 'e' executed")
end, {})

-- Define a custom command to reload the Neovim configuration
vim.api.nvim_create_user_command("RC", "source $MYVIMRC", { nargs = 0 })

vim.opt.relativenumber = true
-- Create custom command to toggle between relative and absolute line numbers
vim.api.nvim_create_user_command("T", function()
	-- Check current state of number and relativenumber
	local has_number = vim.opt.number:get()
	local has_relative = vim.opt.relativenumber:get()
	if has_relative then
		-- If currently using relative numbers, switch to absolute
		vim.opt.relativenumber = false
		vim.opt.number = true
		print("Switched to absolute line numbers")
	else
		-- If currently using absolute numbers, switch to relative
		vim.opt.relativenumber = true
		vim.opt.number = true -- Keep number on for hybrid mode
		print("Switched to relative line numbers")
	end
end, {})

-- LSP Toggle Function
function ToggleLSP()
	vim.g.lsp_enabled = not vim.g.lsp_enabled

	if vim.g.lsp_enabled then
		-- Enable LSP
		print("Starting LSP servers...")

		-- Start LSP servers for all open buffers
		for _, buf in ipairs(vim.api.nvim_list_bufs()) do
			if vim.api.nvim_buf_is_loaded(buf) then
				local ft = vim.api.nvim_buf_get_option(buf, "filetype")
				if ft == "lua" then
					-- Start lua_ls for Lua files
					local server = server_configs["lua_ls"]
					if server then
						require("lspconfig").lua_ls.setup(server)
					end
				end
				-- Add more filetypes as needed
			end
		end

		-- Enable diagnostics
		vim.diagnostic.enable()

		vim.notify("LSP enabled! Language servers started.", vim.log.levels.INFO)
	else
		-- Disable LSP
		-- Stop all LSP clients
		local clients = vim.lsp.get_clients()
		for _, client in ipairs(clients) do
			vim.lsp.stop_client(client.id)
		end

		-- Disable diagnostics
		vim.diagnostic.disable()

		vim.notify("LSP disabled! All language servers stopped.", vim.log.levels.INFO)
	end
end

-- Keymap to toggle LSP
vim.keymap.set("n", "<leader>tl", ToggleLSP, { desc = "[T]oggle [L]SP" })

-- Format on Save Toggle Function
function ToggleFormatOnSave()
	vim.g.format_on_save_enabled = not vim.g.format_on_save_enabled

	if vim.g.format_on_save_enabled then
		vim.notify("Format on save enabled!", vim.log.levels.INFO)
	else
		vim.notify("Format on save disabled!", vim.log.levels.INFO)
	end
end

-- Keymap to toggle format on save
vim.keymap.set("n", "<leader>tf", ToggleFormatOnSave, { desc = "[T]oggle [F]ormat on save" })

-- ============================================================
-- DIFF VIEWERS
-- ============================================================
-- Three options, all preserve syntax highlighting:
--   1. diffview.nvim   -> full-tab side-by-side (best for reviewing)
--   2. mini.diff       -> inline overlay against git index
--   3. :DiffSplit      -> built-in vim diff against any file
--
-- Toggle / open with <leader>d* (see keymaps below)
-- ============================================================

-- Diffview.nvim (side-by-side, treesitter highlighted)
local ok_dv, diffview = pcall(require, "diffview")
if ok_dv then
	diffview.setup({
		enhanced_diff_hl = true, -- better intra-line hl
		view = {
			default = { layout = "diff2_horizontal" },
			merge_tool = { layout = "diff3_horizontal" },
		},
	})
end

-- mini.diff (inline overlay)
require("mini.diff").setup({
	view = {
		style = "sign",
		signs = { add = "▎", change = "▎", delete = "" },
	},
})

-- Toggle helpers
local diffview_open = false
local function toggle_diffview()
	if diffview_open then
		vim.cmd("DiffviewClose")
		diffview_open = false
	else
		vim.cmd("DiffviewOpen")
		diffview_open = true
	end
end

-- Keymaps
vim.keymap.set("n", "<leader>dd", toggle_diffview, { desc = "[D]iff toggle [D]iffview (HEAD)" })
vim.keymap.set("n", "<leader>dh", "<cmd>DiffviewFileHistory %<CR>", { desc = "[D]iff [H]istory of current file" })
vim.keymap.set("n", "<leader>dH", "<cmd>DiffviewFileHistory<CR>", { desc = "[D]iff [H]istory of repo" })
vim.keymap.set("n", "<leader>do", function()
	vim.ui.input({ prompt = "Diff against (ref/branch/commit): ", default = "HEAD~1" }, function(ref)
		if ref and ref ~= "" then
			vim.cmd("DiffviewOpen " .. ref)
			diffview_open = true
		end
	end)
end, { desc = "[D]iff [O]pen vs ref" })

vim.keymap.set("n", "<leader>di", function()
	require("mini.diff").toggle_overlay(0)
end, { desc = "[D]iff [I]nline overlay (mini.diff)" })

vim.keymap.set("n", "<leader>dt", function()
	if vim.wo.diff then
		vim.cmd("diffoff")
	else
		vim.cmd("diffthis")
	end
end, { desc = "[D]iff [T]his window (built-in)" })

vim.keymap.set("n", "<leader>ds", function()
	vim.ui.input({ prompt = "Diff split with file: ", completion = "file" }, function(path)
		if path and path ~= "" then
			vim.cmd("vert diffsplit " .. vim.fn.fnameescape(path))
		end
	end)
end, { desc = "[D]iff [S]plit with file" })

-- Make built-in diff readable & keep syntax highlighting
vim.opt.diffopt:append({ "linematch:60", "algorithm:histogram", "indent-heuristic" })

-- Load custom keymaps
require("keymaps")
