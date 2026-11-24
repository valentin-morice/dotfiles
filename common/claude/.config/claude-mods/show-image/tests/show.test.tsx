import type { On } from 'claude-code'
import { expect, test } from 'claude-code/testing'

const TOOL = 'mcp__show-image__show'
const SHOWN = {
  shown: '/pics/wall.jpg',
  png: '/cache/toolu_1.png',
  width: 1600,
  height: 1068,
  columns: 80,
  rows: 25,
}

const row = (output: unknown, isErrored = false) => ({
  plugin: 'show-image',
  component: 'ToolUse',
  requestId: 'toolu_1',
  props: {
    tool_use_id: 'toolu_1',
    tool: TOOL,
    input: { path: SHOWN.shown },
    isRunning: false,
    isErrored,
    isInterrupted: false,
    output,
  },
}) as const

// Stands for the engine's own row under the mod's picture.
const engineRow = (on: On) =>
  on('ui.render', ($, e) => {
    const { Text } = $.ui.resolve(e)
    return <Text>engine row</Text>
  })

test('tool.run converts with magick and sizes the box to the aspect', async ($, on) => {
  const ran: string[][] = []
  on('process.run', (_, e) => {
    ran.push([...e.argv])
    const out = (stdout: string, exitCode = 0) =>
      ({ value: { exitCode, stdout, stderr: '', isStdoutTruncated: false, isStderrTruncated: false } })
    if (e.argv[0] === 'realpath') return out('/pics/wall.jpg\n')
    if (e.argv[0] === 'printenv') return out('/home/u\n')
    if (e.argv[1] === 'identify') return out('1600 1068')
    return out('')
  })

  const res = await $.tool.run({ tool: TOOL, path: 'wall.jpg', tool_use_id: 'toolu_1' } as never)

  expect(res.deny).toBeUndefined()
  expect(JSON.parse(String(res.result))).toEqual({
    shown: '/pics/wall.jpg',
    png: '/home/u/.cache/claude-show-image/toolu_1.png',
    width: 1600,
    height: 1068,
    columns: 80,
    rows: 25,
  })
  expect(ran.some(a => a[0] === 'magick' && a[1] === '/pics/wall.jpg[0]')).toBe(true)
})

test('a missing file is refused', async ($, on) => {
  on('process.run', () => ({
    value: { exitCode: 1, stdout: '', stderr: 'no', isStdoutTruncated: false, isStderrTruncated: false },
  }))

  const res = await $.tool.run({ tool: TOOL, path: 'nope.png' } as never)

  expect(res.deny).toContain('no such file')
})

test('the terminal row draws the picture under the engine row', async ($, on) => {
  engineRow(on)
  const ui = await $.ui.mount({
    ...row(JSON.stringify(SHOWN)),
    surface: 'terminal',
    viewport: { columns: 200, rows: 50 },
  })

  expect(await ui.find({ type: 'Text', text: /engine row/ })).toBeDefined()
  const img = await ui.find({ type: 'Image' })
  expect(img?.props).toMatchObject({
    source: { file: SHOWN.png, format: 'png' },
    columns: 80,
    rows: 25,
  })
  await ui.unmount()
})

test('a narrow terminal shrinks the picture, keeping its aspect', async ($, on) => {
  engineRow(on)
  const ui = await $.ui.mount({
    ...row(JSON.stringify(SHOWN)),
    surface: 'terminal',
    viewport: { columns: 46, rows: 50 },
  })

  // 46 - 6 columns of room; rows = 40 * 1068 * 0.47 / 1600 ≈ 13.
  expect((await ui.find({ type: 'Image' }))?.props).toMatchObject({ columns: 40, rows: 13 })
  await ui.unmount()
})

test('no picture off the terminal, on an error, or for other tools', async ($, on) => {
  engineRow(on)
  for (const target of [
    { ...row(JSON.stringify(SHOWN)), surface: 'desktop' as const },
    { ...row('boom', true), surface: 'terminal' as const },
    {
      ...row(JSON.stringify(SHOWN)),
      props: { ...row(JSON.stringify(SHOWN)).props, tool: 'Bash' },
      surface: 'terminal' as const,
    },
  ]) {
    const ui = await $.ui.mount(target)
    expect(await ui.find({ type: 'Image' })).toBeUndefined()
    expect(await ui.find({ type: 'Text', text: /engine row/ })).toBeDefined()
    await ui.unmount()
  }
})
