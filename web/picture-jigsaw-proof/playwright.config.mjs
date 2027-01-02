import {defineConfig} from '@playwright/test';
import {fileURLToPath} from 'node:url';
export default defineConfig({
  testDir:'.',testMatch:'browser.spec.mjs',reporter:'list',timeout:120000,
  outputDir:'../test-results/picture-jigsaw-proof',
  use:{baseURL:'http://127.0.0.1:4173',viewport:{width:320,height:740},
    hasTouch:true,serviceWorkers:'block',browserName:'chromium'},
  webServer:{cwd:fileURLToPath(new URL('..',import.meta.url)),
    command:'python3 -m http.server 4173 -b 127.0.0.1 --directory dist',port:4173,reuseExistingServer:false}
});
