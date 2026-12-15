// Made-up readings only: the IDs and numbers below belong to no real account.
import assert from 'node:assert/strict'
import { test } from 'orca/testing'
import {
  STALE_AFTER_MS,
  SYSTEM_DEFAULT,
  TEXT_MAX,
  TOOLTIP_MAX,
  buildFooter,
  clip,
  extractUsage,
  parseLabelMap
} from './usage.mjs'

const NOW = 1_800_000_000_000
const formatTime = (ms: number) => {
  const minutes = Math.round((ms - NOW) / 60000)
  return `T${minutes >= 0 ? '+' : ''}${minutes}m`
}
const labels = { homeLabel: 'Home', otherLabel: 'Work account', labelMap: new Map<string, string>() }

const win = (usedPercent: number, inMinutes: number) => ({
  usedPercent,
  windowMinutes: 300,
  resetsAt: NOW + inMinutes * 60000,
  resetDescription: null
})

function sample(overrides: { fable?: unknown; otherUpdatedAt?: number; homeUpdatedAt?: number } = {}) {
  return {
    ok: true,
    result: {
      claude: {
        activeAccountId: null,
        accounts: [
          { id: 'sample-account-b', displayName: 'Sample B', authMethod: 'subscription-oauth' },
          { id: 'sample-account-c', runsOnSystemDefault: true }
        ],
        systemDefaultHome: '/sample/home'
      },
      rateLimits: {
        claude: {
          provider: 'claude',
          session: win(0, 120),
          weekly: win(83, 3000),
          fableWeekly: win(22, 3000),
          updatedAt: overrides.homeUpdatedAt ?? NOW - 30000,
          error: null,
          status: 'ok'
        },
        inactiveClaudeAccounts: [
          {
            accountId: 'sample-account-b',
            updatedAt: NOW - 30000,
            isFetching: false,
            rateLimits: {
              provider: 'claude',
              session: win(15.4, 60),
              weekly: win(38, 2000),
              fableWeekly: 'fable' in overrides ? overrides.fable : win(5, 2000),
              updatedAt: overrides.otherUpdatedAt ?? NOW - 30000,
              error: null,
              status: 'ok'
            }
          }
        ]
      }
    }
  }
}

const footerOf = (answer: unknown, extra: Partial<typeof labels> = {}) =>
  buildFooter({ usage: extractUsage(answer), error: null, now: NOW, labels: { ...labels, ...extra }, formatTime })

test('shows both accounts from one reading', () => {
  const footer = footerOf(sample())
  assert.equal(footer.text, 'Home 0/83/22 · Work account 15/38/5')
  assert.equal(
    footer.tooltip,
    [
      'Each account: 5h / 7d / Fable, % used. – = no such window.',
      'Home: 5h 0% (T+120m) · 7d 83% (T+3000m) · Fable 22% (T+3000m)',
      'Work account: 5h 15% (T+60m) · 7d 38% (T+2000m) · Fable 5% (T+2000m)',
      'Click to refresh now.'
    ].join('\n')
  )
  assert.equal(footer.tone, 'warning')
})

test('shows a dash for a missing Fable window', () => {
  const footer = footerOf(sample({ fable: null }))
  assert.equal(footer.text, 'Home 0/83/22 · Work account 15/38/–')
  assert.match(footer.tooltip, /Work account: .*Fable –$/m)
})

test('says usage unknown when the reading failed', () => {
  const footer = buildFooter({ usage: null, error: 'the orca command timed out', now: NOW, labels, formatTime })
  assert.equal(footer.text, 'Claude usage unknown (reading failed)')
  assert.ok(footer.text.length <= TEXT_MAX)
  assert.match(footer.tooltip, /the orca command timed out/)
  assert.equal(footer.tone, 'warning')
})

test('says usage unknown for a reading older than 15 minutes', () => {
  const footer = footerOf(sample({ otherUpdatedAt: NOW - STALE_AFTER_MS - 60000 }))
  assert.equal(footer.text, 'Home 0/83/22 · Work account unknown')
  assert.match(footer.tooltip, /Work account: no reading since T-16m/)
  assert.equal(footer.tone, 'warning')
})

test('a reading exactly 15 minutes old still counts', () => {
  const footer = footerOf(sample({ homeUpdatedAt: NOW - STALE_AFTER_MS }))
  assert.match(footer.text, /^Home 0\/83\/22/)
})

test('names accounts from the Account names setting by ID', () => {
  const labelMap = parseLabelMap('# comment\nsample-account-b = Work\n\nbroken line\n')
  assert.deepEqual([...labelMap], [['sample-account-b', 'Work']])
  const footer = footerOf(sample(), { labelMap, homeLabel: 'Mine' })
  assert.equal(footer.text, 'Mine 0/83/22 · Work 15/38/5')
})

test('when a managed account is active, its reading is matched by ID', () => {
  const answer = sample()
  answer.result.claude.activeAccountId = 'sample-account-b' as unknown as null
  answer.result.rateLimits.inactiveClaudeAccounts = []
  const footer = footerOf(answer)
  assert.equal(footer.text, 'Home unknown · Work account 0/83/22')
})

// Orca refuses a status bar update with text over 64 or a tooltip over 256 characters.
const assertFits = (footer: { text: string; tooltip: string }) => {
  assert.ok(footer.text.length <= TEXT_MAX, `text is ${footer.text.length} characters: ${footer.text}`)
  assert.ok(footer.tooltip.length <= TOOLTIP_MAX, `tooltip is ${footer.tooltip.length} characters`)
}

// A reading with any number of managed accounts, each at 100% so every number has three digits.
function many(count: number) {
  const full = { session: win(100, 60), weekly: win(100, 60), fableWeekly: win(100, 60), updatedAt: NOW }
  const ids = Array.from({ length: count }, (_, index) => `sample-account-${index}`)
  return {
    result: {
      claude: { activeAccountId: null, accounts: ids.map((id) => ({ id })) },
      rateLimits: {
        claude: full,
        inactiveClaudeAccounts: ids.map((accountId) => ({ accountId, rateLimits: full }))
      }
    }
  }
}

test('two accounts with long names fit in 64 characters, by first word then initials', () => {
  const firstWords = footerOf(sample(), {
    homeLabel: 'Personal subscription account',
    otherLabel: 'Work account company workspace'
  })
  assertFits(firstWords)
  assert.equal(firstWords.text, 'Personal 0/83/22 · Work 15/38/5')

  const initials = footerOf(many(1), {
    homeLabel: 'Personalsubscriptionaccountname',
    otherLabel: 'Zeroecompanyworkspaceaccountname'
  })
  assertFits(initials)
  assert.equal(initials.text, 'P 100/100/100 · Z 100/100/100')
})

test('names that would look the same when shortened keep their difference', () => {
  const footer = footerOf(many(2), { homeLabel: 'Home', otherLabel: 'Work account' })
  assertFits(footer)
  assert.equal(footer.text, 'Home 100/100/100 · Wa1 100/100/100 · Wa2 100/100/100')
})

test('five accounts fit, with +N for the ones left out', () => {
  const footer = footerOf(many(4), { homeLabel: 'Home', otherLabel: 'Work account' })
  assertFits(footer)
  assert.equal(footer.text, 'Home 100/100/100 · Wa1 100/100/100 · Wa2 100/100/100 +2')
  assert.match(footer.tooltip, /^Each account: 5h \/ 7d \/ Fable/)
})

test('numbers are never cut, for any count of accounts and any names', () => {
  for (let count = 0; count <= 12; count += 1) {
    for (const otherLabel of ['W', 'Work account', 'A name that is exactly forty characters!', '😀 emoji name 😀']) {
      const footer = footerOf(many(count), { otherLabel, homeLabel: otherLabel })
      assertFits(footer)
      for (const part of footer.text.split(' · ')) {
        assert.match(part, /(100\/100\/100|unknown)( \+\d+)?$|^Claude usage: /)
      }
    }
  }
})

test('every account unknown still fits', () => {
  const answer = many(6)
  answer.result.rateLimits.inactiveClaudeAccounts = []
  ;(answer.result.rateLimits as { claude?: unknown }).claude = undefined
  const footer = footerOf(answer, { homeLabel: 'Personal subscription account', otherLabel: 'Work account company' })
  assertFits(footer)
  assert.match(footer.text, /unknown/)
  assert.equal(footer.tone, 'warning')
})

test('the tooltip never passes 256 characters and ends with … when cut', () => {
  const footer = footerOf(many(8), { homeLabel: 'Home', otherLabel: 'A name that is exactly forty characters!' })
  assertFits(footer)
  assert.equal(footer.tooltip.length, TOOLTIP_MAX)
  assert.ok(footer.tooltip.endsWith('…'))

  const failed = buildFooter({ usage: null, error: `first line ${'x'.repeat(400)}\nsecond line`, now: NOW, labels })
  assertFits(failed)
  assert.ok(!failed.tooltip.includes('second line'))
})

test('clip never leaves half of an emoji', () => {
  assert.equal(clip('ab😀cd', 4), 'ab…')
  assert.equal(clip('short', 10), 'short')
})

test('ignores Account names lines over 200 characters', () => {
  const labelMap = parseLabelMap(`sample-account-b=${'x'.repeat(200)}\nsample-account-c=Work`)
  assert.deepEqual([...labelMap], [['sample-account-c', 'Work']])
})

test('keeps only account IDs and window numbers', () => {
  const usage = extractUsage(sample())
  assert.deepEqual(usage.keys, [SYSTEM_DEFAULT, 'sample-account-b'])
  const kept = JSON.stringify([...usage.readings])
  assert.ok(!kept.includes('/sample/home'))
  assert.ok(!kept.includes('Sample B'))
  assert.deepEqual(Object.keys(usage.readings.get(SYSTEM_DEFAULT) ?? {}), ['updatedAt', 'session', 'weekly', 'fable'])
})

test('refuses an answer without rate limits', () => {
  assert.throws(() => extractUsage({ result: { claude: {} } }), /unexpected answer/)
})
