" plugin/wezterm.vim - Plugin entrypoint for wezterm.vim
" Maintainer: yasuhiroki
" Description: Buffer-based WezTerm pane explorer, output viewer, and send-text manager for Vim.

if exists('g:loaded_wezterm')
  finish
endif
let g:loaded_wezterm = 1

" ==============================================================================
" Configuration
" ==============================================================================
let g:wezterm_default_mappings = get(g:, 'wezterm_default_mappings', 1)

" ==============================================================================
" Completion Helpers
" ==============================================================================

function! s:complete_panes(ArgLead, CmdLine, CursorPos) abort
  let l:panes = wezterm#list_panes()
  let l:results = []
  for l:p in l:panes
    let l:pid = '' . get(l:p, 'pane_id', '')
    let l:title = get(l:p, 'title', '')
    if l:pid =~# '^' . a:ArgLead || l:title =~? '^' . a:ArgLead
      call add(l:results, l:pid)
    endif
  endfor
  return l:results
endfunction


" ==============================================================================
" User Commands
" ==============================================================================

" Open Pane Explorer buffer
command! -bar WeztermPanes call wezterm#open_panes()
command! -bar Wezterm call wezterm#open_panes()

" Open Output buffer for a pane
command! -bar -nargs=? -complete=customlist,s:complete_panes WeztermOutput call wezterm#open_output(<q-args>)

" Send text to target pane
command! -nargs=* WeztermSend call s:cmd_send(<q-args>)
function! s:cmd_send(args) abort
  if empty(a:args)
    call wezterm#prompt_send()
  else
    call wezterm#send(a:args)
  endif
endfunction

" Send Enter key (Carriage Return) directly to target pane
command! -bar -nargs=? -complete=customlist,s:complete_panes WeztermSendEnter call wezterm#send_enter(<q-args>)

" Send line range (e.g. :1,10WeztermSendLines or :'<,'>WeztermSendLines)
command! -bar -range WeztermSendLines call wezterm#send_lines(<line1>, <line2>)

" Send current visual selection
command! -bar -range WeztermSendSelection call wezterm#send_selection()

" Send whole buffer
command! -bar WeztermSendBuffer call wezterm#send_buffer()

" Set target pane explicitly
command! -bar -nargs=? -complete=customlist,s:complete_panes WeztermSetTarget call s:cmd_set_target(<q-args>)
function! s:cmd_set_target(args) abort
  if empty(a:args)
    call wezterm#open_panes()
  else
    call wezterm#set_target_pane(a:args)
  endif
endfunction


" Focus / activate pane
command! -bar -nargs=? -complete=customlist,s:complete_panes WeztermActivate call wezterm#activate_pane(<q-args>)
command! -bar -nargs=? -complete=customlist,s:complete_panes WeztermFocus call wezterm#activate_pane(<q-args>)

" Kill pane
command! -bar -nargs=? -complete=customlist,s:complete_panes WeztermKill call wezterm#kill_pane(<q-args>)

" ==============================================================================
" Plug Key Mappings
" ==============================================================================

" Explorer and Output buffer openers
nnoremap <silent> <Plug>(wezterm-panes)  :<C-u>call wezterm#open_panes()<CR>
nnoremap <silent> <Plug>(wezterm-output) :<C-u>call wezterm#open_output()<CR>

" Text sending
nnoremap <silent> <Plug>(wezterm-send-line)      :<C-u>call wezterm#send_lines(line('.'), line('.'))<CR>
xnoremap <silent> <Plug>(wezterm-send-selection) :<C-u>call wezterm#send_selection()<CR>
nnoremap <silent> <Plug>(wezterm-send-buffer)    :<C-u>call wezterm#send_buffer()<CR>
nnoremap <silent> <Plug>(wezterm-send-operator)  :<C-u>set opfunc=wezterm#operator<CR>g@
nnoremap <silent> <Plug>(wezterm-prompt-send)    :<C-u>call wezterm#prompt_send()<CR>
nnoremap <silent> <Plug>(wezterm-send-enter)     :<C-u>call wezterm#send_enter()<CR>

" Pane actions
nnoremap <silent> <Plug>(wezterm-activate) :<C-u>call wezterm#activate_pane()<CR>

" ==============================================================================
" Default Key Mappings
" ==============================================================================

if g:wezterm_default_mappings
  if !hasmapto('<Plug>(wezterm-panes)', 'n')
    nmap <leader>wp <Plug>(wezterm-panes)
  endif

  if !hasmapto('<Plug>(wezterm-output)', 'n')
    nmap <leader>wo <Plug>(wezterm-output)
  endif

  if !hasmapto('<Plug>(wezterm-send-selection)', 'x')
    xmap <leader>ws <Plug>(wezterm-send-selection)
  endif

  if !hasmapto('<Plug>(wezterm-prompt-send)', 'n')
    nmap <leader>ws <Plug>(wezterm-prompt-send)
  endif

  if !hasmapto('<Plug>(wezterm-send-enter)', 'n')
    nmap <leader>we <Plug>(wezterm-send-enter)
  endif

  if !hasmapto('<Plug>(wezterm-activate)', 'n')
    nmap <leader>wa <Plug>(wezterm-activate)
  endif
endif
