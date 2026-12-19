# Minimal Neovim 0.13 Config (`mini.nvim` + `fzf-lua` + Native LSP + Diffview + OpenCode)

A lean, modular Neovim **0.13+** configuration using native `vim.pack`, native `vim.lsp.config` / `vim.lsp.completion`, real-time `'autoread'`, `mini.nvim`, `fzf-lua` (always-on live preview + `vim.ui.select`), `diffview.nvim` + LazyGit, and `sidekick.nvim` tailored for **OpenCode**.

## Plugins (11 total)

1. `nvim-mini/mini.nvim` (30 modules: `MiniFiles`, `MiniDiff`, `MiniGit`, `MiniClue`, `MiniIcons`, `MiniStatusline`, `MiniTabline`, `MiniKeymap`, `MiniAi`, `MiniSurround`, `MiniPairs`, `MiniAlign`, `MiniCmdline`, `MiniCursorword`, `MiniIndentscope`, `MiniJump`, `MiniJump2d`, `MiniMove`, `MiniSessions`, `MiniSplitjoin`, `MiniTrailspace`, `MiniVisits`, ...)
2. `ibhagwan/fzf-lua` (always-on live preview, `vim.ui.select`, native `sidekick.nvim` picker)
3. `nvim-treesitter/nvim-treesitter` (`diff` parser bundled natively in Neovim 0.13)
4. `neovim/nvim-lspconfig`
5. `mason-org/mason.nvim`
6. `stevearc/conform.nvim`
7. `MeanderingProgrammer/render-markdown.nvim` (in-buffer headings, callouts, round tables, code blocks; toggle with `\m`)
8. `sindrets/diffview.nvim` (bottom list file panel, 2-pane diff, file & repo history)
9. `folke/sidekick.nvim` (configured for `opencode`, `winpinned = true`, `picker = "fzf-lua"`)
10. `scottmckendry/cyberdream.nvim` (`muted` variant, default)
11. `rebelot/kanagawa.nvim` (backup colorscheme)

## Requirements

- **Neovim >= 0.13**
- `git`, `fzf`, `ripgrep`, `fd` (recommended), `bat` (optional), a Nerd Font
- Optional CLI tools: [`opencode`](https://opencode.ai), `lazygit`, `lsof` (lets Sidekick attach to external `opencode` sessions too)

## Setup on Your Personal PC

```bash
# 1. Copy this folder to ~/.config/nvim (or test side-by-side via NVIM_APPNAME=nvim-home)
cp -r nvim-home ~/.config/nvim

# 2. Launch Neovim — vim.pack automatically installs all 11 plugins on first start
nvim

# 3. Install whichever LSPs / formatters you use via :Mason
#    e.g. lua-language-server, clangd, ruff, ty, bash-language-server, stylua, shfmt, prettier
```

Update plugins anytime with `:packupdate` (Neovim 0.13 native command).

## Key Workflows

### OpenCode (`sidekick.nvim` + `fzf-lua`)
| Key | Mode | Action |
|---|---|---|
| `<C-.>` / `<leader>aa` | `n` (`<C-.>` also `t`) | Toggle OpenCode right split (1-press hide when open; pinned against `:only`) |
| `:AiContinue` | cmd | Launch `opencode --continue` |
| `<A-f>` / `<A-b>` | `n`/`t` (in OpenCode) | Attach file(s) / buffer(s) via native `fzf-lua` (`<Tab>` multi-select) |
| `<A-a>` | inside any `fzf-lua` file/grep/buffer picker | Send selected/marked file(s) straight to OpenCode |
| `<A-p>` | `t` (in OpenCode) | Insert Sidekick prompt (`<C-p>` stays free for OpenCode's command palette) |
| `<A-w>` / `<A-z>` | `n`/`t` (in OpenCode) | Cycle split width (`35%` / `45%` / `62%`) / toggle floating window |
| `<leader>ap` / `<leader>af` / `<leader>at` | `n`/`x` | Prompt picker / send file / send cursor location or visual selection (`{this}`) |
| `<leader>aq` / `<leader>aQ` | `n` | Send current / all Quickfix items to OpenCode |
| `gf` / `gF` | `n` (in OpenCode) | Jump to `file://` URI or `@file:line` under cursor in the main editor window |

### Git (`diffview.nvim` + LazyGit + `fzf-lua` Glance Pickers + `MiniDiff`)
| Key | Mode | Action |
|---|---|---|
| `<leader>gg` | `n` | Floating LazyGit |
| `<leader>gd` / `<leader>gD` | `n` | Toggle Diffview (working tree) / Diffview vs remote base (`origin/HEAD...HEAD`) |
| `<leader>gf` / `<leader>gF` | `n`/`x` | Diffview file or visual line-range history / full repo commit history |
| `<leader>gx` (or `q` in panel) | `n` | Close Diffview |
| `<leader>gl` / `<leader>gL` | `n` | `fzf-lua`: repo commits / buffer commits (`<C-v>` opens in Diffview) |
| `<leader>gh` / `<leader>gm` | `n` | `fzf-lua`: Git hunks / Git status (staged/modified/untracked) |
| `<leader>gb` / `<leader>gB` | `n` | `fzf-lua`: Git branches / buffer Git blame |
| `<leader>gw` / `<leader>gS` | `n` | `fzf-lua`: Git worktrees / Git stash |
| `<leader>gs` | `n`/`x` | Show Git commit / range info at cursor (`MiniGit.show_at_cursor`) |
| `[h` / `]h` / `gh` / `gH` / `\g` | `n` | Inline `mini.diff` hunk navigation, stage/reset, and inline diff overlay |
| `<C-/>` | `n`/`t` | Persistent floating shell terminal |

### Search & LSP (`fzf-lua`)
- **Meta & Search**: `<leader>sp` all `fzf-lua` pickers (`builtin`), `<leader>sg` global omnibar, `<leader>su` undo tree with diff preview, `<leader>sB` lines across all buffers, `<leader>sT` Treesitter symbols, `<leader>s"` registers, `<leader>sm` marks, `<leader>sj` jumplist, `<leader>sQ` quickfix items, `<leader>sC` commands, `<leader>sM` manpages, `<leader>s/` search history, `<leader>sa` autocmds, `<leader>sH` highlights.
- **LSP**: `gd`/`gD`/`gr`/`gI`/`gy` (jump1), `gR` LSP finder, `<leader>ca` code actions with preview, `<leader>ci`/`<leader>co` incoming/outgoing calls.

### Native 0.13 Features, Editing & Sessions
- **Multicursors**: `Q` / `{Visual}Q`, `zq*` / `zqgn`, `q=` follow mode, `[C`/`]C` jump, `g<C-a>` counters, `<Esc>` clears (`gQ` restores).
- **Editing & Motion**: `ga`/`gA` align, `gS` split/join args, `<M-h/j/k/l>` move lines/selections, multi-line `f`/`F`/`t`/`T`, `gs` 2D screen jump, `ii`/`ai`/`[i`/`]i` indent scope, `<leader>ct` trim trailing whitespace.
- **Frecency & Sessions**: `<leader>fv`/`<leader>fV`/`<leader>fa` (`mini.visits` via `fzf-lua`), `<leader>fs`/`<leader>fS` (`mini.sessions`, global in `stdpath('data')/session`).
- **Cmdline & Autoread**: `mini.cmdline` (debounced fuzzy autocomplete, typo autocorrect, range autopeek) + real-time 0.13 `'autoread'` + native `z=` spelling picker (via `fzf-lua`).
- **LSP Completion & Toggles**: Auto-triggers on `.`/`->`/`::` and debounced typing (`<C-Space>` manual trigger, `<C-s>` Insert signature help, `<Tab>`/`<S-Tab>`/`<CR>` menu nav). Option toggles: `\I` inlay hints, `\m` markdown rendering, `\g` diff overlay, `\z` zoom window, `\k` colorcolumn, `\D` diagnostic virtual lines, `\f` autoformat on save.
