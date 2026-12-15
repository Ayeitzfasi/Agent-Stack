// The worker with a fake command: made-up readings only, and the real orca command never runs.
import assert from 'node:assert/strict'
import { afterEach } from 'node:test'
import { mockHost, mountWorker, test } from 'orca/testing'
import { ITEM_ID, REFRESH_COMMAND, startFooter } from './main.mjs'
import { ReadingError } from './usage.mjs'

const NOW = 1_800_000_000_000
const formatTime = () => 'later'

const answer = JSON.stringify({
  result: {
    claude: { activeAccountId: null, accounts: [{ id: 'sample-account-b' }] },
    rateLimits: {
      claude: {
        session: { usedPercent: 10, resetsAt: null, resetDescription: '3pm' },
        weekly: { usedPercent: 20, resetsAt: null, resetDescription: 'Thu' },
        fableWeekly: null,
        updatedAt: NOW
      },
      inactiveClaudeAccounts: [
        {
          accountId: 'sample-account-b',
          rateLimits: {
            session: { usedPercent: 30, resetsAt: null, resetDescription: null },
            weekly: { usedPercent: 40, resetsAt: null, resetDescription: null },
            fableWeekly: { usedPercent: 50, resetsAt: null, resetDescription: null },
            updatedAt: NOW
          }
        }
      ]
    }
  }
})

type Orca = Parameters<typeof startFooter>[0]

// Makes every statusBar.update fail with `message`, as Orca does when it refuses one.
const refusingUpdates = (message: string) => (orca: Orca) =>
  Object.assign({}, orca, {
    host: {
      ...orca.host,
      call: (method: string, params: unknown) =>
        method === 'statusBar.update' ? Promise.reject(new Error(message)) : orca.host.call(method, params)
    }
  }) as Orca

// Clean up even if an assertion fails, so the refresh timer cannot hang the suite.
let mounted: Awaited<ReturnType<typeof mountWorker>> | undefined
afterEach(async () => {
  await mounted?.deactivate()
  mounted = undefined
})

async function mountWith(
  run: () => Promise<string>,
  settings: Record<string, string> = {},
  wrap: (orca: Orca) => Orca = (orca) => orca
) {
  let footer: ReturnType<typeof startFooter> | null = null
  const worker = await mountWorker(
    {
      default: (orca: Orca) => {
        footer = startFooter(wrap(orca), run, { now: () => NOW, formatTime })
      },
      deactivate: () => footer?.stop()
    },
    {
      host: mockHost({ capabilities: ['settings:own'], settings }),
      commands: [REFRESH_COMMAND]
    }
  )
  mounted = worker
  // Waits for the first reading to settle; a test that makes it fail checks the logs.
  await footer!.refresh().catch(() => undefined)
  return { worker, footer: footer! }
}

const lastUpdate = (worker: Awaited<ReturnType<typeof mountWorker>>) => {
  const calls = worker.host.callsOf('statusBar.update')
  return calls.at(-1) as { id: string; text: string; tooltip: string; tone: string }
}

test('puts both accounts in the status bar item', async () => {
  const { worker } = await mountWith(async () => answer)
  const update = lastUpdate(worker)
  assert.equal(update.id, ITEM_ID)
  assert.equal(update.text, 'Home 10/20/– · Work account 30/40/50')
  assert.match(update.tooltip, /^Home: 5h 10% \(3pm\) · 7d 20% \(Thu\) · Fable –$/m)
  assert.match(update.tooltip, /^Work account: 5h 30% · 7d 40% · Fable 50%$/m)
  assert.deepEqual(worker.refusals, [])
})

test('uses the names from the settings', async () => {
  const { worker } = await mountWith(async () => answer, {
    homeLabel: 'Me',
    otherLabel: 'Other',
    accountLabels: ''
  })
  assert.equal(lastUpdate(worker).text, 'Me 10/20/– · Other 30/40/50')
})

test('a failed command shows usage unknown and logs no output', async () => {
  const { worker } = await mountWith(async () => {
    throw new ReadingError('the orca command exited with code 1')
  })
  assert.equal(lastUpdate(worker).text, 'Claude usage unknown (reading failed)')
  assert.deepEqual(worker.logs, ['Claude usage reading failed: the orca command exited with code 1'])
})

test('an unreadable answer is reported without echoing it', async () => {
  const { worker } = await mountWith(async () => 'not json sample-secret-text')
  assert.equal(lastUpdate(worker).text, 'Claude usage unknown (reading failed)')
  const everything = JSON.stringify([worker.logs, worker.host.calls])
  assert.ok(!everything.includes('sample-secret-text'))
})

test('the refresh command reads again and answers with the text', async () => {
  let runs = 0
  const { worker } = await mountWith(async () => {
    runs += 1
    return answer
  })
  const before = runs
  const text = await worker.command(REFRESH_COMMAND)
  assert.equal(runs, before + 1)
  assert.equal(String(text), 'Home 10/20/– · Work account 30/40/50')
})

test('a refused statusBar.update is logged with a short, safe reason', async () => {
  const orcaAnswer = `Error invoking remote method 'plugins:invokeCommand': Error: Error: text: Too big: expected string to have <=64 characters ${'x'.repeat(200)}\nsecond line sample-secret-text`
  const { worker, footer } = await mountWith(async () => answer, {}, refusingUpdates(orcaAnswer))
  const expected = `Orca refused the footer update: ${orcaAnswer.split('\n')[0].slice(0, 119)}…`
  assert.ok(worker.logs.includes(expected), JSON.stringify(worker.logs))
  assert.ok(!JSON.stringify(worker.logs).includes('unexpected error'))
  assert.ok(!JSON.stringify(worker.logs).includes('sample-secret-text'))
  const result = await footer.refresh()
  assert.equal(result.refused, expected)
})

test('the refresh command does not throw when the update is refused', async () => {
  const { worker } = await mountWith(async () => answer, {}, refusingUpdates('text: Too big'))
  const reply = await worker.command(REFRESH_COMMAND)
  assert.equal(reply, 'Orca refused the footer update: text: Too big')
})

test('the refresh command does not throw on an unexpected error', async () => {
  // A failed reading whose log line itself throws: the error escapes refresh, never the command.
  const throwingLog = (orca: Orca) =>
    Object.assign({}, orca, {
      log: (line: string) => {
        if (line.startsWith('Claude usage reading failed')) {
          throw new TypeError('sample-secret-text')
        }
        orca.log(line)
      }
    }) as Orca
  const failing = async (): Promise<string> => {
    throw new ReadingError('the orca command timed out')
  }
  const { worker } = await mountWith(failing, {}, throwingLog)
  const reply = await worker.command(REFRESH_COMMAND)
  assert.equal(reply, 'Claude usage footer could not update: unexpected error')
  assert.ok(!JSON.stringify(worker.logs).includes('sample-secret-text'))
})
