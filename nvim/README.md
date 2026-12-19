# Minimal Neovim 0.13 Config (`mini.nvim` + Native LSP/Completion + OpenCode)

A lean, modular Neovim **0.13+** configuration using native `vim.pack`, native `vim.lsp.config` / `vim.lsp.completion`, `mini.nvim`, `neogit` + `diffview.nvim` for Git work, and `sidekick.nvim` tailored for **OpenCode**.

## Plugins (9 total)

1. `nvim-mini/mini.nvim` (UI, `MiniPick`, `MiniFiles`, `MiniDiff`, `MiniGit`, `MiniClue`, `MiniIcons`, `MiniStatusline`, `MiniTabline`, `MiniKeymap`, `MiniAi`, `MiniSurround`, `MiniPairs`)
2. `nvim-treesitter/nvim-treesitter` (parser install/management; runtime highlighting via native `vim.treesitter.start`)
3. `mason-org/mason.nvim`
4. `stevearc/conform.nvim`
5. `sindrets/diffview.nvim` (Git diff review and file history)
6. `NeogitOrg/neogit` (Magit-style Git operations; uses MiniPick + Diffview)
7. `folke/sidekick.nvim` (configured for `opencode`)
8. `scottmckendry/cyberdream.nvim` (`muted` variant, default)
9. `rebelot/kanagawa.nvim` (backup colorscheme)

## Requirements

- **Neovim >= 0.13**
- `git`, `ripgrep`, a Nerd Font
- Optional CLI tools: [`opencode`](https://opencode.ai), `lsof` (lets Sidekick attach to external `opencode` sessions too)

## Setup on Your Personal PC

```bash
# 1. Copy this folder to ~/.config/nvim (or test side-by-side via NVIM_APPNAME=nvim-home)
cp -r nvim-home ~/.config/nvim

# 2. Launch Neovim — vim.pack automatically installs all 9 plugins on first start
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
| `<leader>ap` / `<leader>af` / `<leader>at` | `n`/`x` | Prompt picker / send file / send `@file :L..` to OpenCode |
| `<leader>aq` / `<leader>aQ` | `n` | Send current / all Quickfix items to OpenCode |
| `gf` | `n` (in OpenCode) | Jump to `@file:line` under cursor in the main editor window |

In Diffview, make a visual selection and use `<leader>ap` → `review_hunk` / `fix_hunk`; those prompts expand Sidekick's built-in `{selection}`.

### Git (`neogit` + `diffview.nvim`)
| Key | Action |
|---|---|
| `<leader>gg` | Neogit status (stage, commit, branch, stash, log, remotes) |
| `<leader>gd` / `<leader>gD` | Diffview working changes / current branch vs upstream or remote base |
| `<leader>gc` / `<leader>gl` / `<leader>gr` | Neogit commit / log / branch popups |
| `<leader>gf` | Diffview current-file history (visual selection traces selected lines) |
| `<leader>gq` / `<leader>gv` / `<leader>gx` | Toggle Diffview file panel / view last commit / close Diffview |
| `<C-/>` | Floating shell terminal |

Inside Diffview: `<Tab>` / `<S-Tab>` cycle files, `[c` / `]c` jump hunks, `<leader>b` / `<leader>e` toggle/focus the file panel, `g<C-x>` cycles layouts.

`mini.diff` still provides lightweight inline hunk signs in ordinary buffers, and `mini.git` keeps `:Git` / show-at-cursor available.

### Native Completion & Toggles
- LSP completion auto-triggers on server trigger characters and debounced keyword typing (`<C-Space>` manual trigger, `<C-s>` Insert signature help, `<Tab>`/`<S-Tab>`/`<CR>` menu nav).
- Option toggles: `\I` inlay hints, `\g` diff overlay, `\z` zoom window, `\k` colorcolumn, `\D` diagnostic virtual lines, `\f` autoformat on save.
