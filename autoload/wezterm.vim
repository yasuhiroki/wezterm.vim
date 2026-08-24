" autoload/wezterm.vim - Core implementation of wezterm.vim
" Maintainer: yasuhiroki
" Description: Buffer-based WezTerm pane explorer, output viewer, and send-text manager for Vim.

if exists('g:autoloaded_wezterm')
  finish
endif
let g:autoloaded_wezterm = 1

" ==============================================================================
" Configuration Defaults
" ==============================================================================
let g:wezterm_executable         = get(g:, 'wezterm_executable', 'wezterm')
let g:wezterm_target_pane        = get(g:, 'wezterm_target_pane', '')
let g:wezterm_auto_enter         = get(g:, 'wezterm_auto_enter', 1)
let g:wezterm_no_paste           = get(g:, 'wezterm_no_paste', 1)
let g:wezterm_focus_on_send      = get(g:, 'wezterm_focus_on_send', 0)
let g:wezterm_panes_opener       = get(g:, 'wezterm_panes_opener', 'botright 12new')
let g:wezterm_output_opener      = get(g:, 'wezterm_output_opener', 'botright new')
" Enter key character: ASCII 13 (\r, CR) is standard for terminal Enter key submission (works for raw mode TUIs like agy and standard shells)
let g:wezterm_enter_char         = get(g:, 'wezterm_enter_char', nr2char(13))

" ==============================================================================
" Utility & Execution Helpers
" ==============================================================================

function! s:to_str(val) abort
  return '' . a:val
endfunction

" Pad string with spaces or truncate based on visual display width (for multi-byte character support)
function! s:pad_width(str, width) abort
  let l:s = s:to_str(a:str)
  let l:w = strdisplaywidth(l:s)

  if l:w > a:width
    if a:width <= 3
      let l:s = strcharpart(l:s, 0, a:width)
    else
      let l:chars = split(l:s, '\zs')
      let l:acc = ''
      let l:cur_w = 0
      for l:c in l:chars
        let l:cw = strdisplaywidth(l:c)
        if l:cur_w + l:cw > a:width - 3
          break
        endif
        let l:acc .= l:c
        let l:cur_w += l:cw
      endfor
      let l:s = l:acc . '...'
    endif
    let l:w = strdisplaywidth(l:s)
  endif

  let l:pad = repeat(' ', max([0, a:width - l:w]))
  return l:s . l:pad
endfunction

" Pad/truncate path from the left (e.g. .../path/to/dir) based on visual display width
function! s:pad_path(str, width) abort
  let l:s = s:to_str(a:str)
  let l:w = strdisplaywidth(l:s)

  if l:w > a:width
    if a:width <= 3
      let l:s = strcharpart(l:s, 0, a:width)
    else
      let l:chars = split(l:s, '\zs')
      let l:acc = ''
      let l:cur_w = 0
      for l:c in reverse(l:chars)
        let l:cw = strdisplaywidth(l:c)
        if l:cur_w + l:cw > a:width - 3
          break
        endif
        let l:acc = l:c . l:acc
        let l:cur_w += l:cw
      endfor
      let l:s = '...' . l:acc
    endif
    let l:w = strdisplaywidth(l:s)
  endif

  let l:pad = repeat(' ', max([0, a:width - l:w]))
  return l:s . l:pad
endfunction

function! s:find_buf_exact(name) abort
  return bufnr('^' . escape(a:name, '[]~*?\') . '$')
endfunction

function! s:echo_msg(msg) abort
  echohl Directory
  echomsg '[wezterm.vim] ' . a:msg
  echohl None
endfunction

function! s:echo_warn(msg) abort
  echohl WarningMsg
  echomsg '[wezterm.vim] ' . a:msg
  echohl None
endfunction

function! s:echo_err(msg) abort
  echohl ErrorMsg
  echomsg '[wezterm.vim] ' . a:msg
  echohl None
endfunction

function! wezterm#get_executable() abort
  return get(g:, 'wezterm_executable', 'wezterm')
endfunction

function! wezterm#current_pane_id() abort
  return exists('$WEZTERM_PANE') ? s:to_str($WEZTERM_PANE) : ''
endfunction

" Execute `wezterm cli <subcommand> ...`
" args: list of arguments (e.g. ['cli', 'list', '--format', 'json'])
" stdin_str: optional string passed to stdin
function! wezterm#exec(args, ...) abort
  let l:exe = wezterm#get_executable()
  let l:cmd_list = [l:exe] + a:args
  let l:cmd = join(map(l:cmd_list, 'shellescape(s:to_str(v:val))'), ' ')

  let l:stdin_data = a:0 > 0 ? a:1 : ''

  if !empty(l:stdin_data)
    let l:output = system(l:cmd, l:stdin_data)
  else
    let l:output = system(l:cmd)
  endif

  let l:status = v:shell_error
  return {'status': l:status, 'output': substitute(l:output, '\_s\+$', '', ''), 'raw': l:output}
endfunction

" ==============================================================================
" Pane Data Retrieval & Target Resolution
" ==============================================================================

" Return parsed list of panes from `wezterm cli list --format json`
function! wezterm#list_panes() abort
  let l:res = wezterm#exec(['cli', 'list', '--format', 'json'])
  if l:res.status != 0
    call s:echo_err('Failed to list panes: ' . l:res.output)
    return []
  endif

  if empty(l:res.output)
    return []
  endif

  try
    let l:panes = json_decode(l:res.output)
    return type(l:panes) == type([]) ? l:panes : []
  catch
    call s:echo_err('Failed to parse pane JSON list: ' . v:exception)
    return []
  endtry
endfunction

" Resolve target pane ID
function! wezterm#get_target_pane(...) abort
  let l:allow_open_panes = a:0 > 0 ? a:1 : 1

  " 1. Current buffer's associated pane ID (e.g. inside an output buffer)
  if exists('b:wezterm_pane_id') && !empty(b:wezterm_pane_id)
    return s:to_str(b:wezterm_pane_id)
  endif

  " 2. Buffer-local target
  if exists('b:wezterm_target_pane') && !empty(b:wezterm_target_pane)
    return s:to_str(b:wezterm_target_pane)
  endif

  let l:curr_pane = wezterm#current_pane_id()
  let l:panes = wezterm#list_panes()

  if empty(l:panes)
    if l:allow_open_panes
      call s:echo_warn('No WezTerm panes found or not running inside WezTerm.')
    endif
    return ''
  endif

  let l:existing_pids = map(copy(l:panes), 's:to_str(get(v:val, "pane_id", ""))')

  " 3. Global target (if explicitly set and still exists)
  if exists('g:wezterm_target_pane') && !empty(g:wezterm_target_pane)
    let l:g_target = s:to_str(g:wezterm_target_pane)
    if index(l:existing_pids, l:g_target) != -1
      return l:g_target
    endif
    " Target pane no longer exists, reset it
    let g:wezterm_target_pane = ''
  endif

  " 4. Auto-detection: find another pane in the same tab/window
  let l:curr_tab_id = -1
  for l:p in l:panes
    if s:to_str(get(l:p, 'pane_id', '')) ==# l:curr_pane
      let l:curr_tab_id = get(l:p, 'tab_id', -1)
      break
    endif
  endfor

  let l:same_tab_other = []
  let l:other_panes = []
  for l:p in l:panes
    let l:pid = s:to_str(get(l:p, 'pane_id', ''))
    if l:pid !=# l:curr_pane
      call add(l:other_panes, l:p)
      if l:curr_tab_id != -1 && get(l:p, 'tab_id', -2) == l:curr_tab_id
        call add(l:same_tab_other, l:p)
      endif
    endif
  endfor

  if len(l:same_tab_other) > 0
    let l:target = s:to_str(l:same_tab_other[0].pane_id)
    let g:wezterm_target_pane = l:target
    return l:target
  elseif len(l:other_panes) > 0
    let l:target = s:to_str(l:other_panes[0].pane_id)
    let g:wezterm_target_pane = l:target
    return l:target
  endif

  if l:allow_open_panes
    call wezterm#open_panes()
  endif
  return ''
endfunction

function! wezterm#set_target_pane(pane_id, ...) abort
  let l:is_local = a:0 > 0 ? a:1 : 0
  if l:is_local
    let b:wezterm_target_pane = s:to_str(a:pane_id)
    call s:echo_msg('Buffer target pane set to: ' . b:wezterm_target_pane)
  else
    let g:wezterm_target_pane = s:to_str(a:pane_id)
    call s:echo_msg('Target pane set to: ' . g:wezterm_target_pane)
  endif
endfunction

" ==============================================================================
" Pane Explorer Buffer ([WezTerm Panes])
" ==============================================================================

let s:panes_bufname = '[WezTerm Panes]'

" Open or focus the Pane Explorer buffer
function! wezterm#open_panes() abort
  let l:bufnr = s:find_buf_exact(s:panes_bufname)

  if l:bufnr != -1 && bufwinnr(l:bufnr) != -1
    " Window already visible, move cursor to it
    execute bufwinnr(l:bufnr) . 'wincmd w'
  else
    " Open new window according to opener setting
    let l:opener = get(g:, 'wezterm_panes_opener', 'botright 12new')
    execute l:opener
    if l:bufnr != -1 && bufexists(l:bufnr)
      execute 'silent buffer' l:bufnr
    else
      silent file `=s:panes_bufname`
    endif
    setlocal buftype=nofile bufhidden=wipe noswapfile nobuflisted
    setlocal filetype=wezterm-panes
    setlocal cursorline nowrap nonumber norelativenumber
  endif

  call wezterm#refresh_panes()
  call s:setup_panes_keymaps()
endfunction

" Render pane entries into the explorer buffer
function! wezterm#refresh_panes() abort
  if bufname('%') !=# s:panes_bufname
    return
  endif

  let l:panes = wezterm#list_panes()
  let l:curr_pane = wezterm#current_pane_id()
  let l:target_pane = get(g:, 'wezterm_target_pane', '')

  let l:lines = [
        \ '" WezTerm Panes (t: Set Target, <CR>: Output, s: Send, a: Activate, x/D: Kill, r: Refresh, q: Close)',
        \ printf('  %s  %s  %s  %s  %s  %s  %s',
        \   s:pad_width('ID', 5),
        \   s:pad_width('TARGET', 8),
        \   s:pad_width('ACTIVE', 6),
        \   s:pad_width('TITLE', 20),
        \   s:pad_width('CWD', 25),
        \   s:pad_width('WORKSPACE', 12),
        \   'LOCATION'),
        \ repeat('-', 98)
        \ ]

  let b:wezterm_panes_map = {}
  let l:row_idx = 4

  for l:p in l:panes
    let l:pid = s:to_str(get(l:p, 'pane_id', ''))
    let l:is_act = get(l:p, 'is_active', 0)
    let l:title = get(l:p, 'title', '')
    if empty(l:title)
      let l:title = '(untitled)'
    endif

    let l:cwd = get(l:p, 'cwd', '')
    let l:cwd = substitute(l:cwd, '^file://[^/]*', '', '')
    let l:home = expand('$HOME')
    if !empty(l:home) && l:cwd =~# '^' . l:home
      let l:cwd = '~' . l:cwd[len(l:home):]
    endif

    let l:workspace = get(l:p, 'workspace', '')
    if empty(l:workspace)
      let l:workspace = '-'
    endif

    let l:tab_id = get(l:p, 'tab_id', 0)
    let l:win_id = get(l:p, 'window_id', 0)
    let l:loc_str = printf('Tab:%d Win:%d', l:tab_id, l:win_id)

    let l:marker = (l:pid ==# l:curr_pane) ? '*' : ' '
    let l:tgt_str = (l:pid ==# l:target_pane) ? '[TARGET]' : ''
    let l:act_str = l:is_act ? 'yes' : 'no'

    let l:line = printf('%s %s  %s  %s  %s  %s  %s  %s',
          \ l:marker,
          \ s:pad_width(l:pid, 5),
          \ s:pad_width(l:tgt_str, 8),
          \ s:pad_width(l:act_str, 6),
          \ s:pad_width(l:title, 20),
          \ s:pad_path(l:cwd, 25),
          \ s:pad_width(l:workspace, 12),
          \ l:loc_str
          \ )
    call add(l:lines, l:line)

    let b:wezterm_panes_map[l:row_idx] = l:pid
    let l:row_idx += 1
  endfor

  if empty(l:panes)
    call add(l:lines, '  (No WezTerm panes detected)')
  endif

  let l:cur_pos = getcurpos()
  setlocal modifiable
  silent %delete _
  call setline(1, l:lines)
  setlocal nomodifiable
  setlocal nomodified

  if l:cur_pos[1] >= 4 && l:cur_pos[1] < l:row_idx
    call cursor(l:cur_pos[1], l:cur_pos[2])
  else
    call cursor(4, 1)
  endif
endfunction

" Get the Pane ID on the current cursor line in [WezTerm Panes]
function! wezterm#get_cursor_pane_id() abort
  if exists('b:wezterm_panes_map') && has_key(b:wezterm_panes_map, line('.'))
    return b:wezterm_panes_map[line('.')]
  endif
  let l:line = getline('.')
  let l:m = matchlist(l:line, '^[ *]\s*\(\d\+\)')
  if !empty(l:m) && !empty(l:m[1])
    return l:m[1]
  endif
  return ''
endfunction

function! s:setup_panes_keymaps() abort
  nnoremap <buffer> <silent> <CR> :<C-u>call <SID>panes_action_output()<CR>
  nnoremap <buffer> <silent> t    :<C-u>call <SID>panes_action_set_target()<CR>
  nnoremap <buffer> <silent> s    :<C-u>call <SID>panes_action_send()<CR>
  nnoremap <buffer> <silent> a    :<C-u>call <SID>panes_action_activate()<CR>
  nnoremap <buffer> <silent> x    :<C-u>call <SID>panes_action_kill()<CR>
  nnoremap <buffer> <silent> D    :<C-u>call <SID>panes_action_kill()<CR>
  nnoremap <buffer> <silent> r    :<C-u>call wezterm#refresh_panes()<CR>
  nnoremap <buffer> <silent> q    :<C-u>close<CR>
endfunction

function! s:panes_action_output() abort
  let l:pid = wezterm#get_cursor_pane_id()
  if empty(l:pid)
    call s:echo_warn('No pane on cursor line.')
    return
  endif
  call wezterm#open_output(l:pid)
endfunction

function! s:panes_action_set_target() abort
  let l:pid = wezterm#get_cursor_pane_id()
  if empty(l:pid)
    call s:echo_warn('No pane on cursor line.')
    return
  endif
  call wezterm#set_target_pane(l:pid)
  call wezterm#refresh_panes()
endfunction

function! s:panes_action_send() abort
  let l:pid = wezterm#get_cursor_pane_id()
  if empty(l:pid)
    call s:echo_warn('No pane on cursor line.')
    return
  endif
  call wezterm#prompt_send(l:pid)
endfunction

function! s:panes_action_activate() abort
  let l:pid = wezterm#get_cursor_pane_id()
  if empty(l:pid)
    return
  endif
  call wezterm#activate_pane(l:pid)
endfunction

function! s:panes_action_kill() abort
  let l:pid = wezterm#get_cursor_pane_id()
  if empty(l:pid)
    return
  endif
  call wezterm#kill_pane(l:pid)
  call wezterm#refresh_panes()
endfunction

" ==============================================================================
" Pane Output Buffer ([WezTerm Output: Pane <ID>])
" ==============================================================================

" Open or refresh terminal output buffer for a pane
function! wezterm#open_output(...) abort
  let l:pane_id = a:0 > 0 && !empty(a:1) ? s:to_str(a:1) : wezterm#get_target_pane(1)
  if empty(l:pane_id)
    return
  endif

  let l:bufname = '[WezTerm Output: Pane ' . l:pane_id . ']'
  let l:bufnr = s:find_buf_exact(l:bufname)

  if l:bufnr != -1 && bufwinnr(l:bufnr) != -1
    execute bufwinnr(l:bufnr) . 'wincmd w'
  else
    let l:opener = get(g:, 'wezterm_output_opener', 'botright new')
    execute l:opener
    if l:bufnr != -1 && bufexists(l:bufnr)
      execute 'silent buffer' l:bufnr
    else
      silent file `=l:bufname`
    endif
    setlocal buftype=nofile bufhidden=wipe noswapfile nobuflisted
    setlocal filetype=wezterm-output
    setlocal wrap
  endif

  let b:wezterm_pane_id = l:pane_id

  call wezterm#refresh_output()
  call s:setup_output_keymaps()
endfunction

" Refresh the content of the output buffer
function! wezterm#refresh_output() abort
  if !exists('b:wezterm_pane_id') || empty(b:wezterm_pane_id)
    return
  endif

  let l:pane_id = b:wezterm_pane_id
  let l:text = wezterm#get_text(l:pane_id)

  let l:lines = split(l:text, '\n', 1)
  if empty(l:lines)
    let l:lines = ['(Empty output from Pane ' . l:pane_id . ')']
  endif

  setlocal modifiable
  silent %delete _
  call setline(1, l:lines)
  setlocal nomodifiable
  silent normal! G
  call s:echo_msg('Output refreshed for Pane ' . l:pane_id)
endfunction

function! s:setup_output_keymaps() abort
  nnoremap <buffer> <silent> s    :<C-u>call <SID>output_action_send()<CR>
  nnoremap <buffer> <silent> <CR> :<C-u>call wezterm#send_enter(b:wezterm_pane_id)<Bar>call wezterm#refresh_output()<CR>
  nnoremap <buffer> <silent> r    :<C-u>call wezterm#refresh_output()<CR>
  nnoremap <buffer> <silent> p    :<C-u>call wezterm#open_panes()<CR>
  nnoremap <buffer> <silent> q    :<C-u>close<CR>
endfunction

function! s:output_action_send() abort
  if !exists('b:wezterm_pane_id') || empty(b:wezterm_pane_id)
    return
  endif
  let l:pid = b:wezterm_pane_id
  call wezterm#prompt_send(l:pid)
  " Refresh output after sending
  call wezterm#refresh_output()
endfunction

" ==============================================================================
" Text Sending
" ==============================================================================

" Prompt user for text and send to pane
function! wezterm#prompt_send(...) abort
  let l:pane_id = a:0 > 0 && !empty(a:1) ? s:to_str(a:1) : wezterm#get_target_pane(1)
  if empty(l:pane_id)
    call s:echo_err('No target pane specified.')
    return
  endif

  let l:prompt_label = 'Send to WezTerm Pane ' . l:pane_id . ' > '
  let l:text = input(l:prompt_label)
  if empty(l:text)
    return
  endif

  call wezterm#send(l:text, {'pane_id': l:pane_id})
endfunction

" Send Enter key (Carriage Return) directly to pane
function! wezterm#send_enter(...) abort
  let l:pane_id = a:0 > 0 && !empty(a:1) ? s:to_str(a:1) : wezterm#get_target_pane(1)
  if empty(l:pane_id)
    call s:echo_err('No target pane specified.')
    return -1
  endif

  let l:enter_char = get(g:, 'wezterm_enter_char', nr2char(13))
  let l:args = ['cli', 'send-text', '--pane-id', s:to_str(l:pane_id)]
  if get(g:, 'wezterm_no_paste', 1)
    call add(l:args, '--no-paste')
  endif

  let l:res = wezterm#exec(l:args, l:enter_char)
  if l:res.status != 0
    call s:echo_err('Failed to send Enter to pane ' . l:pane_id . ': ' . l:res.output)
    return l:res.status
  endif
  return 0
endfunction

" Send arbitrary text to target pane
" opts: dict with keys:
"   - pane_id: target pane ID
"   - enter: boolean (1 to append enter character, default g:wezterm_auto_enter)
"   - no_paste: boolean (1 for --no-paste, default g:wezterm_no_paste)
"   - focus: boolean (1 to activate pane after sending, default g:wezterm_focus_on_send)
"   - enter_char: character to append as enter (default g:wezterm_enter_char / \r)
function! wezterm#send(text, ...) abort
  let l:opts = a:0 > 0 ? a:1 : {}
  let l:pane_id = get(l:opts, 'pane_id', '')

  if empty(l:pane_id)
    let l:pane_id = wezterm#get_target_pane(1)
  endif

  if empty(l:pane_id)
    call s:echo_err('No target pane specified or found.')
    return -1
  endif

  let l:auto_enter  = get(l:opts, 'enter', g:wezterm_auto_enter)
  let l:no_paste    = get(l:opts, 'no_paste', g:wezterm_no_paste)
  let l:focus       = get(l:opts, 'focus', g:wezterm_focus_on_send)
  let l:enter_char  = get(l:opts, 'enter_char', get(g:, 'wezterm_enter_char', nr2char(13)))

  let l:send_data = a:text

  if l:auto_enter
    let l:send_data = substitute(l:send_data, '[\r\n]\+$', '', '') . l:enter_char
  endif

  let l:args = ['cli', 'send-text', '--pane-id', s:to_str(l:pane_id)]
  if l:no_paste
    call add(l:args, '--no-paste')
  endif

  let l:res = wezterm#exec(l:args, l:send_data)
  if l:res.status != 0
    call s:echo_err('Failed to send text to pane ' . l:pane_id . ': ' . l:res.output)
    return l:res.status
  endif

  if l:focus
    call wezterm#activate_pane(l:pane_id)
  endif

  return 0
endfunction

" Send a range of lines from the current buffer
function! wezterm#send_lines(line1, line2, ...) abort
  let l:opts = a:0 > 0 ? a:1 : {}
  let l:lines = getline(a:line1, a:line2)
  let l:enter_char = get(g:, 'wezterm_enter_char', nr2char(13))
  let l:text = join(l:lines, l:enter_char)
  return wezterm#send(l:text, l:opts)
endfunction

" Send the entire buffer content
function! wezterm#send_buffer(...) abort
  let l:opts = a:0 > 0 ? a:1 : {}
  return wezterm#send_lines(1, line('$'), l:opts)
endfunction

" Send Visual selection text
function! wezterm#send_selection(...) abort
  let l:opts = a:0 > 0 ? a:1 : {}

  let l:save_reg = getreg('"')
  let l:save_regtype = getregtype('"')

  try
    silent normal! gv""y
    let l:text = getreg('"')
  finally
    call setreg('"', l:save_reg, l:save_regtype)
  endtry

  if empty(l:text)
    call s:echo_warn('No text selected.')
    return -1
  endif

  return wezterm#send(l:text, l:opts)
endfunction

" Operator function for motions (e.g. `g@ip`)
function! wezterm#operator(type) abort
  let l:save_reg = getreg('"')
  let l:save_regtype = getregtype('"')

  try
    if a:type ==# 'line'
      silent exe "normal! '[V']\"\"y"
    elseif a:type ==# 'block'
      silent exe "normal! `[\<C-v>`]\"\"y"
    else
      silent exe "normal! `[v`]\"\"y"
    endif
    let l:text = getreg('"')
  finally
    call setreg('"', l:save_reg, l:save_regtype)
  endtry

  call wezterm#send(l:text)
endfunction

" ==============================================================================
" Pane Operations (Focus, Kill, Get Output)
" ==============================================================================

function! wezterm#activate_pane(...) abort
  let l:pane_id = a:0 > 0 && !empty(a:1) ? s:to_str(a:1) : wezterm#get_target_pane(1)
  if empty(l:pane_id)
    call s:echo_err('No pane specified to activate.')
    return -1
  endif

  let l:res = wezterm#exec(['cli', 'activate-pane', '--pane-id', s:to_str(l:pane_id)])
  if l:res.status != 0
    call s:echo_err('Failed to activate pane ' . l:pane_id . ': ' . l:res.output)
    return l:res.status
  endif
  return 0
endfunction


function! wezterm#kill_pane(...) abort
  let l:pane_id = a:0 > 0 && !empty(a:1) ? s:to_str(a:1) : wezterm#get_target_pane(1)
  if empty(l:pane_id)
    return -1
  endif

  let l:confirm = input('Kill WezTerm Pane ' . l:pane_id . '? [y/N]: ')
  if l:confirm !~? '^y'
    call s:echo_msg('Cancelled.')
    return 0
  endif

  let l:res = wezterm#exec(['cli', 'kill-pane', '--pane-id', s:to_str(l:pane_id)])
  if l:res.status == 0
    call s:echo_msg('Pane ' . l:pane_id . ' killed.')
    if g:wezterm_target_pane ==# s:to_str(l:pane_id)
      let g:wezterm_target_pane = ''
    endif
  else
    call s:echo_err('Failed to kill pane: ' . l:res.output)
  endif
  return l:res.status
endfunction

function! wezterm#get_text(...) abort
  let l:pane_id = a:0 > 0 && !empty(a:1) ? s:to_str(a:1) : wezterm#get_target_pane(1)
  if empty(l:pane_id)
    return ''
  endif

  let l:args = ['cli', 'get-text', '--pane-id', s:to_str(l:pane_id)]
  let l:res = wezterm#exec(l:args)
  if l:res.status != 0
    call s:echo_err('Failed to get text from pane ' . l:pane_id . ': ' . l:res.output)
    return ''
  endif
  return l:res.output
endfunction
