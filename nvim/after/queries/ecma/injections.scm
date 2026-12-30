; extends

; /* sql */ `SELECT ...` highlights the template as SQL (the same marker prettier-plugin-embed
; uses to format it), e.g. pool.query(/* sql */ `SELECT ...`, [id])
((comment) @_marker
  .
  (template_string) @injection.content
  (#lua-match? @_marker "^/%*%s*[sS][qQ][lL]%s*%*/$")
  (#offset! @injection.content 0 1 0 -1)
  (#set! injection.include-children)
  (#set! injection.language "sql"))
