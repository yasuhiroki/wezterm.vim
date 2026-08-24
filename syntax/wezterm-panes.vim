" syntax/wezterm-panes.vim - Syntax highlighting for WezTerm Pane Explorer
" Maintainer: yasuhiroki

if exists('b:current_syntax')
  finish
endif

syn match weztermComment     '^".*$'
syn match weztermHeader      '^\s*ID\s\+TARGET.*$'
syn match weztermDivider     '^-\+$'
syn match weztermCurrent     '^\*'
syn match weztermTarget      '\[TARGET\]'
syn match weztermActiveYes   '\s\+\zsyes\ze\s\+'
syn match weztermActiveNo    '\s\+\zsno\ze\s\+'
syn match weztermPaneId      '^\s*[* ]\s*\zs\d\+\ze'
syn match weztermLocation    'Tab:\d\+\s\+Win:\d\+'

hi def link weztermComment   Comment
hi def link weztermHeader    Title
hi def link weztermDivider   Delimiter
hi def link weztermCurrent   Special
hi def link weztermTarget    Keyword
hi def link weztermActiveNo  NonText
hi def link weztermPaneId    Number
hi def link weztermLocation  Identifier

if hlexists('DiagnosticOk')
  hi def link weztermActiveYes DiagnosticOk
else
  hi def link weztermActiveYes Statement
endif

let b:current_syntax = 'wezterm-panes'
