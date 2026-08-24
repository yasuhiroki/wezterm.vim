# wezterm.vim

A Vim/Neovim plugin to explore, manage, and interact with **[WezTerm](https://wezfurlong.org/wezterm/)** panes directly from your editor.

## Requirements

- [WezTerm](https://wezfurlong.org/wezterm/) (`wezterm` CLI in `$PATH`)
- Vim 8.0+ or Neovim

## Installation

```vim
" vim-plug
Plug 'yasuhiroki/wezterm.vim'
```

```lua
-- lazy.nvim
{ 'yasuhiroki/wezterm.vim' }
```

## Quick Start

1. **Open Pane Explorer**: Run `:Wezterm` (or press `<leader>wp`).
2. **View Output**: Press `<CR>` on any pane row to inspect its live terminal output.
3. **Send Text**:
   - In Visual mode: `<leader>ws` sends selection.
   - In Normal mode: `<leader>ws` prompts to send text, or press `s` inside the Output buffer.

## Keymaps

### Global Mappings

| Mode | Mapping | Action |
| :--- | :--- | :--- |
| Normal | `<leader>wp` | Open Pane Explorer (`:Wezterm`) |
| Normal | `<leader>wo` | Open Output viewer (`:WeztermOutput`) |
| Visual | `<leader>ws` | Send selection to target pane |
| Normal | `<leader>ws` | Prompt for text to send |
| Normal | `<leader>we` | Send newline (Enter) to target pane |
| Normal | `<leader>wa` | Focus target pane in WezTerm |

### Buffer Keymaps

- **Pane Explorer (`[WezTerm Panes]`)**: `t` set target pane, `<CR>` open output, `s` send text, `a` activate, `x` kill, `r` refresh, `q` close
- **Output Buffer (`[WezTerm Output]`)**: `s` send text & refresh, `<CR>` send enter & refresh, `r` refresh, `p` back to explorer, `q` close

## Commands

| Command | Description |
| :--- | :--- |
| `:Wezterm` / `:WeztermPanes` | Open Pane Explorer |
| `:WeztermSetTarget [id]` | Set target pane (or open explorer if omitted) |
| `:WeztermOutput [id]` | Open terminal output buffer |
| `:WeztermSend [text]` | Send text (or prompt if omitted) |
| `:[range]WeztermSendLines` | Send range of lines |
| `:WeztermSendSelection` | Send visual selection |
| `:WeztermSendBuffer` | Send entire buffer |
| `:WeztermActivate [id]` | Focus pane in WezTerm |
| `:WeztermKill [id]` | Kill pane |

## Configuration

```vim
" Defaults
let g:wezterm_executable = 'wezterm'
let g:wezterm_panes_opener = 'botright 12new'
let g:wezterm_output_opener = 'botright new'
let g:wezterm_auto_enter = 1
let g:wezterm_no_paste = 1
let g:wezterm_focus_on_send = 0
let g:wezterm_default_mappings = 1
```

See `:help wezterm` for complete documentation.

## License

MIT
