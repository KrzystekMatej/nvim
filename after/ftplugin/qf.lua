local function map(lhs, rhs, desc)
  vim.keymap.set("n", lhs, rhs, { buffer = true, desc = desc })
end

map("<C-S-j>", "j", "Next entry")
map("<C-S-k>", "k", "Previous entry")
map("<C-n>", "j", "Next entry")
map("<C-p>", "k", "Previous entry")
map("<C-y>", "<CR>", "Open entry")
map("<C-S-y>", "<CR>", "Open entry")
map("<CR>", "<Nop>", "Use Ctrl+y to open an entry")

vim.b.undo_ftplugin = (vim.b.undo_ftplugin or "")
  .. "\n silent! nunmap <buffer> <C-S-j> | silent! nunmap <buffer> <C-S-k>"
  .. "\n silent! nunmap <buffer> <C-n> | silent! nunmap <buffer> <C-p>"
  .. "\n silent! nunmap <buffer> <C-y> | silent! nunmap <buffer> <C-S-y> | silent! nunmap <buffer> <CR>"
