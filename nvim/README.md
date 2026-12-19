# Minimal Neovim 0.12 Config (`mini.nvim` + Native LSP/Completion + OpenCode)

A lean, modular Neovim **0.12+** configuration using native `vim.pack`, native `vim.lsp.config` / `vim.lsp.completion`, `mini.nvim`, pure `mini.diff` 1-tab Git review, and `sidekick.nvim` tailored for **OpenCode**.

## Plugins (8 total)

1. `nvim-mini/mini.nvim` (UI, `MiniPick`, `MiniFiles`, `MiniDiff`, `MiniGit`, `MiniClue`, `MiniIcons`, `MiniStatusline`, `MiniTabline`, `MiniKeymap`, `MiniAi`, `MiniSurround`, `MiniPairs`)
2. `nvim-treesitter/nvim-treesitter`
3. `neovim/nvim-lspconfig`
4. `mason-org/mason.nvim`
5. `stevearc/conform.nvim`
6. `folke/sidekick.nvim` (configured for `opencode`)
7. `scottmckendry/cyberdream.nvim` (`muted` variant, default)
8. `rebelot/kanagawa.nvim` (backup colorscheme)

## Requirements

- **Neovim >= 0.12**
- `git`, `ripgrep`, a Nerd Font
- Optional CLI tools: [`opencode`](https://opencode.ai), `lazygit`, `lsof` (lets Sidekick attach to external `opencode` sessions too)

## Setup on Your Personal PC

```bash
# 1. Copy this folder to ~/.config/nvim (or test side-by-side via NVIM_APPNAME=nvim-home)
cp -r nvim-home ~/.config/nvim

# 2. Launch Neovim — vim.pack automatically installs all 8 plugins on first start
nvim

# 3. Install whichever LSPs / formatters you use via :Mason
#    e.g. lua-language-server, clangd, ruff, ty, bash-language-server, stylua, shfmt, prettier
```

Update plugins anytime with `:lua vim.pack.update()`.

## Key Workflows

### OpenCode (`sidekick.nvim`)
| Key | Mode | Action |
|---|---|---|
| `<C-.>` / `<leader>aa` | `n` (`<C-.>` also `t`) | Toggle OpenCode right split |
| `:AiContinue` | cmd | Launch `opencode --continue` |
| `<C-g>` | `t` (in OpenCode) / `:AiCompose` | Open 12-line Markdown compose split while keeping OpenCode chat visible (`<C-s>`/`q` paste, `<A-CR>` submit, `<A-f>`/`<A-b>` `@file`, `ZQ` cancel) |
| `<A-f>` / `<A-b>` | `n`/`t` (in OpenCode) | Attach file(s) / buffer(s) via `MiniPick` (`<C-x>` + `<M-CR>` multi-attach) |
| `<A-p>` | `t` (in OpenCode) | Insert Sidekick prompt (`<C-p>` stays free for OpenCode's command palette) |
| `<A-w>` / `<A-z>` | `n`/`t` (in OpenCode) | Cycle split width (`35%` / `45%` / `62%`) / toggle floating window |
| `<leader>ap` / `<leader>af` / `<leader>at` | `n`/`x` | Prompt picker (with `{hunk}` + `gitreview://` support) / send file / send `@file :L..` |
| `<leader>aq` / `<leader>aQ` | `n` | Send current / all Quickfix items to OpenCode (+ auto Git checkpoint) |
| `gf` | `n` (in OpenCode) | Jump to `@file:line` under cursor in the main editor window |

### 1-Tab Pure `mini.diff` Git Review & Draft Notes
| Key | Action |
|---|---|
| `<leader>gd` / `<leader>gD` | 1-tab live inline word-diff (working tree vs `HEAD` / branch vs remote base) |
| `<leader>gc` | 1-tab Commit Stride (`[C`/`]C` commits, `[f`/`]f` files, `[h`/`]h` hunks, `gL` commit msg, `gf` edit file at line) |
| `<leader>ac` / `<leader>aN` / `<leader>aS` | Drop inline PR-style draft note / manage notes (`MiniPick`) / flush grouped batch to OpenCode (+ auto checkpoint) |
| `<leader>gC` / `<leader>gA` | Save invisible `git stash create` checkpoint / diff **only** changes since last AI checkpoint |
| `<leader>gl` / `<leader>gf` / `<leader>gr` | Commit log (`<C-x>` 2 commits + `<M-CR>` range) / file or `-L` line history / branch review |
| `<leader>gq` / `<leader>gv` / `<leader>gx` | Pick changed file / native `:vert diffsplit` tab / exit review mode |
| `<leader>gg` / `<C-/>` | Floating LazyGit / floating shell terminal |

### Native 0.12 Completion & Toggles
- LSP completion auto-triggers on `.`/`->`/`::` and debounced typing (`<C-Space>` manual trigger, `<C-s>` Insert signature help, `<Tab>`/`<S-Tab>`/`<CR>` menu nav).
- Option toggles: `\I` inlay hints, `\g` diff overlay, `\z` zoom window, `\k` colorcolumn, `\D` diagnostic virtual lines, `\f` autoformat on save.
