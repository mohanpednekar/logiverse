import {defineConfig} from '@playwright/test'
export default defineConfig({
  reporter:'list',testMatch:'web-deploy.spec.mjs',timeout:120000,
  use:{baseURL:'http://127.0.0.1:4173',viewport:{width:390,height:844},serviceWorkers:'allow'},
  projects:[{name:'chromium',use:{browserName:'chromium'}},{name:'webkit',use:{browserName:'webkit'}}],
  webServer:{command:'python3 test_nested_server.py',port:4173,reuseExistingServer:false}
})
