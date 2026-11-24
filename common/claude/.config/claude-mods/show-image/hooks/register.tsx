import type { Register } from 'claude-code'

const NAME = 'show'
const TOOL = 'mcp__show-image__show'

// A terminal cell's width over its height (JetBrains Mono in Ghostty is ~0.47).
const CELL_ASPECT = 0.47
const DEFAULT_COLUMNS = 80
const MAX_ROWS = 40

type Shown = {
  shown: string
  png: string
  width: number
  height: number
  columns: number
  rows: number
}

const clamp = (n: number, lo: number, hi: number) =>
  Math.max(lo, Math.min(hi, Math.round(n)))

// Fit the picture's aspect into a box of cells no wider than `columns`.
const fit = (width: number, height: number, columns: number, maxRows: number) => {
  let cols = clamp(columns, 1, 255)
  let rows = clamp((cols * height * CELL_ASPECT) / width, 1, 255)
  if (rows > maxRows) {
    rows = clamp(maxRows, 1, 255)
    cols = clamp((rows * width) / (height * CELL_ASPECT), 1, 255)
  }
  return { columns: cols, rows }
}

const asShown = (output: unknown): Shown | undefined => {
  let value = output
  if (Array.isArray(value)) {
    const block = value.find(b => b && typeof b.text === 'string')
    value = block?.text
  }
  if (typeof value === 'string') {
    try {
      value = JSON.parse(value)
    } catch {
      return undefined
    }
  }
  const v = value as Partial<Shown> | null
  return v && typeof v.png === 'string' && typeof v.width === 'number'
    ? (v as Shown)
    : undefined
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    await $.tool.register({
      name: NAME,
      description:
        'Show the user a picture inline in their terminal, drawn under this ' +
        'tool call (kitty graphics protocol, works in Ghostty). Any format ' +
        'ImageMagick reads (png, jpg, gif, webp, svg, pdf first page...). ' +
        'Pass a local file path; download remote images to a file first. ' +
        'Use it whenever showing the user an image beats describing it.',
      inputSchema: {
        type: 'object',
        properties: {
          path: { type: 'string', description: 'Path to the image file' },
          columns: {
            type: 'integer',
            minimum: 4,
            maximum: 255,
            description: `Max width in terminal columns (default ${DEFAULT_COLUMNS})`,
          },
        },
        required: ['path'],
      },
      isDeferred: false,
    })
    return next(e)
  })

  on('tool.run', { tool: TOOL }, async ($, e) => {
    const input = e as unknown as { path?: unknown; columns?: unknown; tool_use_id?: string }
    if (typeof input.path !== 'string' || input.path === '') {
      return { deny: 'show: `path` is required.' }
    }

    const real = await $.process.run(['realpath', '-e', '--', input.path])
    if (real.exitCode !== 0) {
      return { deny: `show: no such file: ${input.path}` }
    }
    const abs = real.stdout.trim()

    const home = (await $.process.run(['printenv', 'HOME'])).stdout.trim() || '/tmp'
    const dir = `${home}/.cache/claude-show-image`
    await $.process.run(['mkdir', '-p', dir])
    const id = (input.tool_use_id ?? `${Date.now()}`).replace(/[^A-Za-z0-9_-]/g, '')
    const png = `${dir}/${id}.png`

    const conv = await $.process.run(
      ['magick', `${abs}[0]`, '-auto-orient', '-background', 'none',
        '-resize', '1600x1600>', `png:${png}`],
      { timeoutMs: 60_000 },
    )
    if (conv.exitCode !== 0) {
      return { deny: `show: could not decode ${abs}: ${conv.stderr.trim().slice(0, 400)}` }
    }

    const ident = await $.process.run(['magick', 'identify', '-format', '%w %h', png])
    const [width = 0, height = 0] = ident.stdout.trim().split(/\s+/).map(Number)
    if (!(width > 0 && height > 0)) {
      return { deny: `show: could not read the size of ${abs}` }
    }

    const wanted = typeof input.columns === 'number' ? input.columns : DEFAULT_COLUMNS
    // Don't blow small pictures up past ~8px per cell.
    const cols = Math.min(wanted, Math.max(4, Math.ceil(width / 8)))
    const box = fit(width, height, cols, MAX_ROWS)

    const shown: Shown = { shown: abs, png, width, height, ...box }
    return { result: JSON.stringify(shown) }
  })

  on('ui.render', { component: 'ToolUse' }, async ($, e, next) => {
    if (e.props.tool !== TOOL || e.surface !== 'terminal') return next(e)
    const row = await next(e)
    const shown = asShown(e.props.output)
    if (!shown || e.props.isErrored) return row

    // Shrink to fit the terminal's current width, keeping the aspect.
    const room = Math.max(4, (e.viewport?.columns ?? 120) - 6)
    const box = shown.columns > room
      ? fit(shown.width, shown.height, room, MAX_ROWS)
      : { columns: shown.columns, rows: shown.rows }

    const { Box, Image } = $.ui.resolve(e)
    const alt = `[image: ${shown.shown.split('/').pop()} ${shown.width}x${shown.height}]`

    return (
      <Box flexDirection="column">
        {row}
        <Box marginLeft={2} marginTop={1}>
          <Image
            source={{ file: shown.png, format: 'png' }}
            columns={box.columns}
            rows={box.rows}
            alt={alt}
          />
        </Box>
      </Box>
    )
  })
}
