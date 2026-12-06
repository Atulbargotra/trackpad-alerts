// Trackpad Alerts: feels the agent's activity through the trackpad's haptic motor.
//   task finished             -> "done", or "long" if it ran past LONG_TASK_MS
//   still working             -> a soft "busy" tick every PULSE_MS
//   approval needed           -> "approval"
//   session error             -> "error"
//   test or build finished    -> "pass", or "error" then the exit code in Morse
// Plays the buzz tool built in ../../build (see README.md).

import { spawn } from "node:child_process"
import { fileURLToPath } from "node:url"

const buzz = fileURLToPath(new URL("../../build/buzz", import.meta.url))

const WINDOW_MS = 1500 // the same event can arrive under more than one name
const LONG_TASK_MS = 3 * 60_000 // a task this long gets the long buzz when it finishes
const PULSE_MS = 20_000 // while busy, one soft tick this often
// Bash commands whose result is worth a pass or fail buzz (a heuristic on the command text).
const CHECK = /\b(test|build|lint|tsc|xcodebuild|pytest|jest|vitest)\b/

// Buzzes run one at a time: two motor runs at once would fight over the device.
let pending = 0
let queue = Promise.resolve()
function run(args, { skipIfBusy = false } = {}) {
  if (skipIfBusy && pending > 0) return
  pending++
  queue = queue
    .then(
      () =>
        new Promise((resolve) => {
          const child = spawn(buzz, args, { stdio: "ignore" })
          child.on("error", resolve)
          child.on("exit", resolve)
        }),
    )
    .finally(() => pending--)
}

let lastAlert = 0
function alert(pattern) {
  const now = Date.now()
  if (now - lastAlert < WINDOW_MS) return
  lastAlert = now
  run([pattern])
}

// Sessions that are working now: when they started, and the timer that pulses while they do.
const busy = new Map()

function startPulse(entry) {
  entry.timer = setInterval(() => run(["busy"], { skipIfBusy: true }), PULSE_MS)
}
function stopPulse(entry) {
  clearInterval(entry.timer)
  entry.timer = undefined
}

function working(sessionID) {
  let entry = busy.get(sessionID)
  if (!entry) {
    entry = { since: Date.now(), timer: undefined }
    busy.set(sessionID, entry)
  }
  if (!entry.timer) startPulse(entry)
}

// Ends a session's work and returns how it began, or undefined if it was not being tracked.
function finished(sessionID) {
  const entry = busy.get(sessionID)
  busy.delete(sessionID)
  if (entry) stopPulse(entry)
  return entry
}

function exitCode(state) {
  const code = state.metadata?.exit ?? state.metadata?.exitCode
  if (typeof code === "number") return Math.min(255, Math.abs(Math.trunc(code)))
  return state.status === "completed" ? 0 : 1
}

const reported = new Set()
function checkResult(part) {
  if (part?.type !== "tool" || part.tool !== "bash") return
  const status = part.state?.status
  if (status !== "completed" && status !== "error") return
  if (reported.has(part.id)) return
  reported.add(part.id)
  if (!CHECK.test(String(part.state.input?.command ?? ""))) return
  const code = exitCode(part.state)
  if (code === 0) {
    run(["pass"])
  } else {
    run(["error"])
    run(["morse", String(code)])
  }
}

function handle(event) {
  const p = event.properties ?? {}
  switch (event.type) {
    case "session.status":
      if (p.status?.type === "busy") working(p.sessionID)
      if (p.status?.type === "idle") finishDone(p.sessionID)
      return
    case "session.idle":
    case "session.execution.succeeded":
      return finishDone(p.sessionID)
    case "session.error":
    case "session.execution.failed":
      finished(p.sessionID)
      return alert("error")
    case "permission.asked":
      // It is waiting on you, not working: stop the pulse, keep the start time for the long-task check.
      if (busy.has(p.sessionID)) stopPulse(busy.get(p.sessionID))
      return alert("approval")
    case "message.part.updated":
      return checkResult(p.part)
  }
}

function finishDone(sessionID) {
  const entry = finished(sessionID)
  alert(entry && Date.now() - entry.since >= LONG_TASK_MS ? "long" : "done")
}

export default {
  id: "trackpad-alerts",
  setup(ctx) {
    const controller = new AbortController()
    void (async () => {
      try {
        for await (const event of ctx.event.subscribe({ signal: controller.signal })) handle(event)
      } catch (err) {
        if (!controller.signal.aborted) console.error("trackpad-alerts stopped:", err)
      }
    })()
    return () => {
      controller.abort()
      for (const entry of busy.values()) stopPulse(entry)
    }
  },
}
