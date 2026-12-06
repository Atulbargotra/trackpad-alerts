// Pomodoro timer for the trackpad: work, then a break, on repeat.
//   node pomodoro/pomodoro.js          25 minutes work, 5 minutes break
//   node pomodoro/pomodoro.js 50 10    50 minutes work, 10 minutes break
// Buzzes once to start, "long" when work ends (time to rest), and "approval" when the
// break ends (time to go back). Stop it with Ctrl-C.

import { spawnSync } from "node:child_process"
import { fileURLToPath } from "node:url"

const buzz = fileURLToPath(new URL("../build/buzz", import.meta.url))
const [workMin = 25, breakMin = 5] = process.argv.slice(2).map(Number)
if (!(workMin > 0 && breakMin > 0)) {
  console.error("usage: node pomodoro/pomodoro.js [work minutes] [break minutes]")
  process.exit(64)
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms))
const clock = () => new Date().toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })
function buzzFor(pattern) {
  const result = spawnSync(buzz, [pattern], { stdio: "ignore" })
  if (result.error) console.error("buzz not found: build it first (see README.md)")
}

async function main() {
  buzzFor("tap")
  for (let cycle = 1; ; cycle++) {
    console.log(`${clock()}  work ${cycle}: ${workMin} min`)
    await sleep(workMin * 60_000)
    buzzFor("long")
    console.log(`${clock()}  break: ${breakMin} min`)
    await sleep(breakMin * 60_000)
    buzzFor("approval")
  }
}

main()
