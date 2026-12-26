import {defineConfig} from '@playwright/test'
// The PR runs the full public preview before its separate internal-only test.
// Keep public captures for visual review when Playwright cleans the next run's output.
const outputDir=process.env.LOGIVERSE_INTERNAL_PUZZLES==='true'?'test-results/internal':'test-results'
export default defineConfig({outputDir,reporter:'list',testMatch:'web.spec.mjs',timeout:90000,use:{baseURL:'http://127.0.0.1:4173',viewport:{width:390,height:844},serviceWorkers:'block'},webServer:{command:'python3 -m http.server 4173 -b 127.0.0.1 --directory dist',port:4173,reuseExistingServer:false}})
