// The plugin's worker. Once a minute it runs `orca account list --json`, keeps only the usage
// numbers and account IDs, and updates the status bar item. It never logs the command's output.

import { ReadingError, buildFooter, extractUsage, parseLabelMap, shortReason } from './usage.mjs'

export const ITEM_ID = 'claude-usage'
export const REFRESH_COMMAND = 'refresh'
const REFRESH_MS = 60 * 1000
const RUN_TIMEOUT_MS = 20 * 1000

// Only Orca's own copy runs: never one from /usr/local/bin or the PATH, which anything could replace.
export const ORCA_PATH = '/Applications/Orca.app/Contents/Resources/bin/orca'
const ORCA_MISSING = "Orca's own orca command was not found"

/** Runs the one fixed command: no shell, fixed arguments, a timeout. Resolves with its output. */
export async function runAccountList() {
  let execFile
  let existsSync
  try {
    ;({ execFile } = await import('node:child_process'))
    ;({ existsSync } = await import('node:fs'))
  } catch {
    throw new ReadingError('this Orca does not let the plugin run commands')
  }
  if (!existsSync(ORCA_PATH)) {
    throw new ReadingError(ORCA_MISSING)
  }
  return new Promise((resolve, reject) => {
    execFile(
      ORCA_PATH,
      ['account', 'list', '--json'],
      { shell: false, timeout: RUN_TIMEOUT_MS, maxBuffer: 8 * 1024 * 1024, windowsHide: true },
      (err, stdout) => {
        if (!err) {
          resolve(stdout)
          return
        }
        // Only the kind of failure is kept: stderr and stdout may hold anything.
        if (err.killed || err.signal) {
          reject(new ReadingError('the orca command timed out'))
        } else if (err.code === 'ENOENT') {
          reject(new ReadingError(ORCA_MISSING))
        } else if (typeof err.code === 'number') {
          reject(new ReadingError(`the orca command exited with code ${err.code}`))
        } else {
          reject(new ReadingError('the orca command could not run'))
        }
      }
    )
  })
}

const reasonOf = (error) =>
  error instanceof ReadingError
    ? error.message
    : error instanceof SyntaxError
      ? 'the orca command gave an unreadable answer'
      : 'unexpected error'

async function readLabels(orca) {
  const read = async (key) => {
    try {
      return await orca.settings.get(key)
    } catch {
      return undefined
    }
  }
  const text = async (key, fallback) => {
    const value = await read(key)
    return typeof value === 'string' && value.trim() ? value.trim() : fallback
  }
  return {
    homeLabel: await text('homeLabel', 'Home'),
    otherLabel: await text('otherLabel', 'Work account'),
    labelMap: parseLabelMap(await read('accountLabels'))
  }
}

/** Starts the footer. `run` is swapped for a fake in tests. Returns `refresh` and `stop`. */
export function startFooter(orca, run = runAccountList, options = {}) {
  const now = options.now ?? Date.now
  let running = null
  let stopped = false

  const refresh = () => {
    if (running) {
      return running
    }
    running = (async () => {
      let usage = null
      let error = null
      try {
        usage = extractUsage(JSON.parse(await run()))
      } catch (caught) {
        error = reasonOf(caught)
      }
      const labels = await readLabels(orca)
      const footer = buildFooter({ usage, error, now: now(), labels, formatTime: options.formatTime })
      if (error) {
        orca.log(`Claude usage reading failed: ${error}`)
      }
      if (!stopped) {
        try {
          await orca.host.call('statusBar.update', {
            id: ITEM_ID,
            text: footer.text,
            tooltip: footer.tooltip,
            tone: footer.tone,
            visible: true
          })
        } catch (caught) {
          // Orca's answer names the field and the rule it broke; it never holds the command's output.
          const refused = `Orca refused the footer update: ${shortReason(caught?.message ?? caught)}`
          orca.log(refused)
          return { ...footer, refused }
        }
      }
      return footer
    })().finally(() => {
      running = null
    })
    return running
  }

  // Never throws: the timer and the refresh command both get a short message to show or ignore.
  const safeRefresh = async () => {
    try {
      const footer = await refresh()
      return footer.refused ?? footer.text
    } catch (caught) {
      const message = `Claude usage footer could not update: ${reasonOf(caught)}`
      orca.log(message)
      return message
    }
  }

  orca.commands.register(REFRESH_COMMAND, safeRefresh)
  const settingsWatch = orca.settings.onDidChange?.(() => safeRefresh())
  const timer = setInterval(safeRefresh, REFRESH_MS)
  safeRefresh()

  return {
    refresh,
    stop: () => {
      stopped = true
      clearInterval(timer)
      settingsWatch?.dispose?.()
    }
  }
}

let footer = null

export default function activate(orca) {
  footer = startFooter(orca)
}

export function deactivate() {
  footer?.stop()
  footer = null
}
