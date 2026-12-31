import type { EngineInterface, Register } from 'claude-code'

// Claude Code's own code colors can't be changed, so this draws code blocks and diffs itself,
// with colors that lua/color.lua reads from the user's Neovim. Whatever it can't color
// (a language Neovim has no parser for, no Neovim, very long code) keeps Claude Code's drawing.

type Span = [text: string, color: string, style: string, changed: boolean]
type Row = { mark: string; number: number; spans: Span[] }
type Hunk = { oldStart: number; newStart: number; lines: string[] }
type Item =
  | { code: string; lang?: string; path?: string }
  | { old?: string; new?: string; hunks: Hunk[]; path: string }
type Answer = { lines?: Span[][]; rows?: Row[][]; none?: true }

const MAX_FILE = 400_000 // a longer file's diff is colored from its own lines alone
const MAX_ROWS = 600 // a longer drawing stays Claude Code's
const PREVIEW = 10 // the lines of a new file shown before ctrl+o, as Claude Code does

const known = new Map<string, Answer>()
let waiting: { item: Item; key: string; settle: (answer: Answer) => void }[] = []
let isRunning = false

/** One Neovim at a time: what is asked for while it runs goes to the next one together. */
async function drain($: EngineInterface) {
  isRunning = true
  try {
    while (waiting.length > 0) {
      const batch = waiting
      waiting = []
      let answers: Answer[] = []
      try {
        const env = await $.process.hookEnv()
        const { stdout } = await $.process.run(
          ['sh', '-c', 'exec nvim -n -i NONE -u "${XDG_CONFIG_HOME:-$HOME/.config}/nvim/init.lua" -l "$0"', `${env.CLAUDE_PLUGIN_ROOT}/lua/color.lua`],
          { stdin: JSON.stringify(batch.map(b => b.item)), timeoutMs: 8000 },
        )
        answers = JSON.parse(stdout) as Answer[]
      } catch (error) {
        $.ui.log(`editor-colors: ${String(error)}`, { to: 'debug' })
      }
      batch.forEach((b, i) => {
        const answer = answers[i]
        if (answer) {
          known.set(b.key, answer)
          if (known.size > 300) known.delete(known.keys().next().value as string)
        }
        b.settle(answer ?? { none: true })
      })
    }
  } finally {
    isRunning = false
  }
}

async function color($: EngineInterface, item: Item): Promise<Answer> {
  const key = JSON.stringify(item)
  const hit = known.get(key)
  if (hit) return hit
  const answer = new Promise<Answer>(settle => waiting.push({ item, key, settle }))
  if (!isRunning) await drain($)
  return answer
}

/** The new file: the old one with the hunks applied. */
function apply(old: string, hunks: Hunk[]) {
  const from = old.split('\n')
  const out: string[] = []
  let at = 0
  for (const hunk of hunks) {
    const start = Math.max(hunk.oldStart - 1, 0)
    out.push(...from.slice(at, start))
    at = start
    for (const line of hunk.lines) {
      if (line[0] === '+' || line[0] === ' ') out.push(line.slice(1))
      if (line[0] === '-' || line[0] === ' ') at++
    }
  }
  return [...out, ...from.slice(at)].join('\n')
}

const plural = (n: number, word: string) => `${n} ${word}${n === 1 ? '' : 's'}`

export const register: Register = on => {
  on('ui.render', { component: 'CodeBlock' }, async ($, e, next) => {
    const { source, language, isClosed } = e.props
    if (!isClosed || language === '' || language === 'diff' || source.split('\n').length > MAX_ROWS) return next(e)
    const { lines } = await color($, { code: source.replace(/\n$/, ''), lang: language })
    if (!lines) return next(e)
    const { Box, Text } = $.ui.resolve(e)
    return (
      <Box flexDirection="column">
        {lines.map(line => <Text>{line.length === 0 ? ' ' : line.map(span => paint(Text, span))}</Text>)}
      </Box>
    )
  })

  for (const tool of ['Edit', 'Write'] as const) {
    on('ui.render', { component: 'ToolResult', props: { tool } }, async ($, e, next) => {
      const output = e.props.output as {
        filePath?: string
        type?: 'create' | 'update'
        content?: string
        originalFile?: string | null
        structuredPatch?: Hunk[]
        staged?: boolean
      } | undefined
      if (e.props.isErrored || !output?.filePath || output.staged) return next(e)
      const { Box, Text, Link } = $.ui.resolve(e)
      const path = output.filePath
      // the mark and indent every tool result has
      const result = (body: ReturnType<typeof Box>) => (
        <Box flexDirection="row">
          <Box width={5} flexShrink={0}><Text dimColor>{'  ⎿  '}</Text></Box>
          <Box flexGrow={1} flexShrink={1}>{body}</Box>
        </Box>
      )

      // A new file
      if (output.type === 'create') {
        const all = (output.content ?? '').replace(/\n$/, '').split('\n')
        const shown = e.props.isExpanded ? all : all.slice(0, PREVIEW)
        if (shown.length > MAX_ROWS) return next(e)
        const { lines } = await color($, { code: shown.join('\n'), path })
        if (!lines) return next(e)
        const width = String(shown.length).length
        const cwd = await $.session.cwd()
        const name = path.startsWith(`${cwd}/`) ? path.slice(cwd.length + 1) : path
        return result(
          <Box flexDirection="column">
            <Text>Wrote <Text bold>{String(all.length)}</Text> {all.length === 1 ? 'line' : 'lines'} to <Text bold><Link href={`file://${encodeURI(path)}`}>{name}</Link></Text></Text>
            {lines.map((line, i) => (
              <Box flexDirection="row">
                <Box width={width + 2} flexShrink={0}><Text dimColor>{String(i + 1).padStart(width + 1)} </Text></Box>
                <Box flexGrow={1} flexShrink={1}><Text>{line.length === 0 ? ' ' : line.map(span => paint(Text, span))}</Text></Box>
              </Box>
            ))}
            {all.length > shown.length && <Text dimColor>… +{plural(all.length - shown.length, 'line')} (ctrl+o to expand)</Text>}
          </Box>
        )
      }

      // A change
      const hunks = (output.structuredPatch ?? []).map(({ oldStart, newStart, lines }) => ({ oldStart, newStart, lines }))
      const count = hunks.reduce((n, hunk) => n + hunk.lines.length, 0)
      if (count === 0 || count > MAX_ROWS) return next(e)
      const old = output.originalFile
      const whole = typeof old === 'string' && old.length <= MAX_FILE
      const { rows } = await color($, whole ? { old, new: apply(old, hunks), hunks, path } : { hunks, path })
      if (!rows) return next(e)

      const flat = rows.flat()
      const added = flat.filter(r => r.mark === '+').length
      const removed = flat.filter(r => r.mark === '-').length
      const width = String(Math.max(...flat.map(r => r.number))).length
      const words = [
        added > 0 && <Text>Added <Text bold>{String(added)}</Text> {added === 1 ? 'line' : 'lines'}</Text>,
        removed > 0 && <Text>{added > 0 ? 'removed' : 'Removed'} <Text bold>{String(removed)}</Text> {removed === 1 ? 'line' : 'lines'}</Text>,
      ].filter(w => w !== false)
      return result(
        <Box flexDirection="column">
          <Text>{words[0]}{words.length > 1 ? ', ' : ''}{words[1]}</Text>
          {rows.map((hunk, i) => (
            <Box flexDirection="column">
              {i > 0 && <Text dimColor>{' '.repeat(width)}...</Text>}
              {hunk.map(row => {
                const back = row.mark === '+' ? 'diffAdded' : row.mark === '-' ? 'diffRemoved' : undefined
                const word = row.mark === '+' ? 'diffAddedWord' : 'diffRemovedWord'
                const sign = row.mark === '+' ? 'success' : row.mark === '-' ? 'error' : undefined
                const ground = back ? { backgroundColor: back } : {}
                return (
                  <Box flexDirection="row" {...ground}>
                    <Box width={width + 3} flexShrink={0}>
                      {sign
                        ? <Text color={sign}>{String(row.number).padStart(width + 1)} {row.mark}</Text>
                        : <Text dimColor>{String(row.number).padStart(width + 1)}  </Text>}
                    </Box>
                    <Box flexGrow={1} flexShrink={1}>
                      <Text>{row.spans.length === 0 ? ' ' : row.spans.map(span => paint(Text, span, word))}</Text>
                    </Box>
                  </Box>
                )
              })}
            </Box>
          ))}
        </Box>
      )
    })
  }
}

function paint(Text: any, [text, hex, style, changed]: Span, word?: string) {
  const props = {
    ...(hex ? { color: hex } : {}),
    ...(style.includes('b') ? { bold: true } : {}),
    ...(style.includes('i') ? { italic: true } : {}),
    ...(changed && word ? { backgroundColor: word } : {}),
  }
  return <Text {...props}>{text.replaceAll('\t', '    ')}</Text>
}
