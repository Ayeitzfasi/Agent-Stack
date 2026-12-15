// Pure functions: turn one `orca account list --json` answer into the footer's text, tooltip
// and tone. No input or output here, so the tests can run every case with made-up numbers.

/** A reading older than this is shown as "usage unknown", never as current numbers. */
export const STALE_AFTER_MS = 15 * 60 * 1000

/** The key used for Orca's System default Claude account, which has no account ID. */
export const SYSTEM_DEFAULT = 'system-default'

/** Orca refuses a status bar update whose text or tooltip is longer than these. */
export const TEXT_MAX = 64
export const TOOLTIP_MAX = 256

/** Lines of the Account names setting longer than this are ignored. */
export const LABEL_LINE_MAX = 200

const DASH = '–'
const ELLIPSIS = '…'
const SEPARATOR = ' · '
const UNKNOWN_TEXT = 'Claude usage unknown (reading failed)'
const TOOLTIP_HEAD = 'Each account: 5h / 7d / Fable, % used. – = no such window.'
const TOOLTIP_TAIL = 'Click to refresh now.'
const REASON_MAX = 120

/** An error whose message is safe to show and log: it never carries the command's output. */
export class ReadingError extends Error {}

const isObject = (value) => value !== null && typeof value === 'object' && !Array.isArray(value)

// Orca names System default with a null account ID; `orca account list` calls it `system`.
const keyOf = (accountId) =>
  accountId === null || accountId === undefined || accountId === 'system' ? SYSTEM_DEFAULT : accountId

function pickWindow(window) {
  if (!isObject(window) || typeof window.usedPercent !== 'number' || !Number.isFinite(window.usedPercent)) {
    return null
  }
  return {
    usedPercent: window.usedPercent,
    resetsAt: typeof window.resetsAt === 'number' && Number.isFinite(window.resetsAt) ? window.resetsAt : null,
    resetDescription: typeof window.resetDescription === 'string' ? window.resetDescription : null
  }
}

function pickReading(limits) {
  return {
    updatedAt:
      typeof limits.updatedAt === 'number' && Number.isFinite(limits.updatedAt) && limits.updatedAt > 0
        ? limits.updatedAt
        : null,
    session: pickWindow(limits.session),
    weekly: pickWindow(limits.weekly),
    fable: pickWindow(limits.fableWeekly)
  }
}

/**
 * Keeps only what the footer needs: account IDs in Orca's order, and each account's window
 * numbers and reset times. Everything else in the answer (names, sign-ins, folders) is dropped.
 */
export function extractUsage(answer) {
  const root = isObject(answer) && isObject(answer.result) ? answer.result : answer
  if (!isObject(root) || !isObject(root.rateLimits)) {
    throw new ReadingError('unexpected answer')
  }
  const claude = isObject(root.claude) ? root.claude : {}
  const rateLimits = root.rateLimits
  const activeId = typeof claude.activeAccountId === 'string' ? claude.activeAccountId : null

  // Accounts that run on System default share its sign-in, so they are not shown twice.
  const managed = Array.isArray(claude.accounts)
    ? claude.accounts
        .filter(
          (account) =>
            isObject(account) &&
            typeof account.id === 'string' &&
            account.runsOnSystemDefault !== true &&
            account.managedAuthRuntime !== 'wsl'
        )
        .map((account) => account.id)
    : []

  const readings = new Map()
  if (isObject(rateLimits.claude)) {
    // The reading names the account it used when Orca says so; otherwise it is the active one.
    const readingAccount = isObject(rateLimits.claude.usageMetadata)
      ? rateLimits.claude.usageMetadata.readingAccount
      : undefined
    const readingId = isObject(readingAccount) ? (readingAccount.accountId ?? null) : activeId
    readings.set(keyOf(readingId), pickReading(rateLimits.claude))
  }
  if (Array.isArray(rateLimits.inactiveClaudeAccounts)) {
    for (const entry of rateLimits.inactiveClaudeAccounts) {
      if (!isObject(entry) || typeof entry.accountId !== 'string' || !isObject(entry.rateLimits)) {
        continue
      }
      const key = keyOf(entry.accountId)
      if (!readings.has(key)) {
        readings.set(key, pickReading(entry.rateLimits))
      }
    }
  }

  const keys = [SYSTEM_DEFAULT, ...managed.filter((id) => keyOf(id) !== SYSTEM_DEFAULT)]
  return { keys: [...new Set(keys)], readings }
}

/** Reads the "account ID=Name" lines of the Account names setting. */
export function parseLabelMap(text) {
  const map = new Map()
  for (const line of String(text ?? '').split('\n')) {
    const trimmed = line.trim()
    const split = trimmed.indexOf('=')
    if (!trimmed || trimmed.length > LABEL_LINE_MAX || trimmed.startsWith('#') || split <= 0) {
      continue
    }
    const id = trimmed.slice(0, split).trim()
    const label = trimmed.slice(split + 1).trim()
    if (id && label) {
      map.set(id, label)
    }
  }
  return map
}

/** One name per account: the Account names setting first, then the two default names. */
export function labelAccounts(keys, { homeLabel, otherLabel, labelMap }) {
  const unnamed = keys.filter((key) => key !== SYSTEM_DEFAULT && !labelMap.has(key))
  return keys.map((key) => {
    if (labelMap.has(key)) {
      return labelMap.get(key)
    }
    if (key === SYSTEM_DEFAULT) {
      return homeLabel
    }
    return unnamed.length > 1 ? `${otherLabel} ${unnamed.indexOf(key) + 1}` : otherLabel
  })
}

/**
 * Cuts text to at most `max` characters, ending with `…` when it was cut. Never leaves half of a
 * two-part character (such as an emoji) at the end.
 */
export function clip(text, max) {
  const value = String(text)
  if (value.length <= max) {
    return value
  }
  let cut = value.slice(0, max - ELLIPSIS.length)
  if (/[\uD800-\uDBFF]$/.test(cut)) {
    cut = cut.slice(0, -1)
  }
  return cut + ELLIPSIS
}

/** A short reason that is safe to show and log: the first line of a message, at most 120 characters. */
export const shortReason = (message) => clip(String(message ?? '').split(/\r?\n/)[0].trim() || 'no reason given', REASON_MAX)

const number = (window) => (window ? String(Math.round(window.usedPercent)) : DASH)

const words = (name) => String(name).trim().split(/\s+/).filter(Boolean)

// A name of four characters or fewer, such as "Home", is already short and is kept as it is.
const shorten = (form) => (name) => (name.length <= 4 ? name : form(name) || name)

// The ways to write the names, longest first: as set, first word only, then initials (at most 3).
const NAME_FORMS = [
  (name) => name,
  shorten((name) => words(name)[0]),
  shorten((name) => Array.from(words(name).map((word) => Array.from(word)[0]).join('')).slice(0, 3).join(''))
]

/**
 * The footer text: one `name 5h/7d/Fable` part per account. If it is too long, the names get
 * shorter, then accounts are dropped from the end and `+N` says how many. Numbers are never cut.
 */
function fitText(accounts) {
  let shortestNames = accounts.map((account) => account.name)
  for (const form of NAME_FORMS) {
    const names = accounts.map((account) => form(account.name))
    // A shorter form that makes two accounts look the same is skipped.
    if (new Set(names).size < new Set(shortestNames).size) {
      continue
    }
    shortestNames = names
    const text = accounts.map((account, index) => `${names[index]} ${account.numbers}`).join(SEPARATOR)
    if (text.length <= TEXT_MAX) {
      return text
    }
  }
  const parts = accounts.map((account, index) => `${shortestNames[index]} ${account.numbers}`)
  for (let shown = parts.length - 1; shown >= 1; shown -= 1) {
    const text = `${parts.slice(0, shown).join(SEPARATOR)} +${parts.length - shown}`
    if (text.length <= TEXT_MAX) {
      return text
    }
  }
  return clip(`Claude usage: ${accounts.length} accounts, hover for numbers`, TEXT_MAX)
}

export const defaultFormatTime = (ms) =>
  new Date(ms).toLocaleString(undefined, { weekday: 'short', hour: '2-digit', minute: '2-digit' })

/**
 * The footer for one reading. `usage` is what `extractUsage` returned, or null when `error`
 * says why the reading failed.
 */
export function buildFooter({ usage, error, now, labels, formatTime = defaultFormatTime }) {
  if (error || !usage) {
    return {
      text: UNKNOWN_TEXT,
      tooltip: clip(
        `Could not read Claude usage: ${shortReason(error || 'no answer')}. It tries again every minute. Click to try now.`,
        TOOLTIP_MAX
      ),
      tone: 'warning'
    }
  }
  const windowTip = (label, window) => {
    if (!window) {
      return `${label} ${DASH}`
    }
    const reset = window.resetsAt !== null ? formatTime(window.resetsAt) : window.resetDescription
    return `${label} ${Math.round(window.usedPercent)}%${reset ? ` (${reset})` : ''}`
  }

  const names = labelAccounts(usage.keys, labels)
  const accounts = []
  const tips = []
  let unknown = false
  let highest = 0
  usage.keys.forEach((key, index) => {
    const name = names[index]
    const reading = usage.readings.get(key)
    if (!reading || reading.updatedAt === null || now - reading.updatedAt > STALE_AFTER_MS) {
      unknown = true
      accounts.push({ name, numbers: 'unknown' })
      tips.push(
        reading && reading.updatedAt !== null
          ? `${name}: no reading since ${formatTime(reading.updatedAt)}`
          : `${name}: no reading yet`
      )
      return
    }
    for (const window of [reading.session, reading.weekly, reading.fable]) {
      if (window) {
        highest = Math.max(highest, window.usedPercent)
      }
    }
    accounts.push({ name, numbers: [reading.session, reading.weekly, reading.fable].map(number).join('/') })
    tips.push(
      `${name}: ${windowTip('5h', reading.session)} · ${windowTip('7d', reading.weekly)} · ${windowTip('Fable', reading.fable)}`
    )
  })
  return {
    text: fitText(accounts),
    tooltip: clip([TOOLTIP_HEAD, ...tips, TOOLTIP_TAIL].join('\n'), TOOLTIP_MAX),
    tone: highest >= 90 ? 'danger' : unknown || highest >= 75 ? 'warning' : 'neutral'
  }
}
