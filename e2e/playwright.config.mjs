import {defineConfig} from '@playwright/test'
import {fileURLToPath} from 'node:url'

// Separate ports let independent spec files run side by side, each with its own world.
const origin=`http://127.0.0.1:${process.env.E2E_PORT||4003}`

export default defineConfig({
  outputDir:`test-results/${process.env.E2E_PORT||4003}`,
  testDir:'./tests',
  workers:1,
  retries:process.env.CI?1:0,
  timeout:30_000,
  use:{baseURL:origin,trace:'retain-on-failure',
    launchOptions:process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH?{executablePath:process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH}:{}},
  webServer:{command:'MIX_ENV=test mix run --no-start ../e2e/preview.exs',
    cwd:fileURLToPath(new URL('../evolving_minds',import.meta.url)),
    url:`${origin}/healthz`,timeout:60_000,reuseExistingServer:false},
  reporter:process.env.CI?'github':'list'
})
