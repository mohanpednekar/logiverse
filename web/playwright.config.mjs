import {defineConfig} from '@playwright/test'
export default defineConfig({reporter:'list',testMatch:'web.spec.mjs',timeout:90000,use:{baseURL:'http://127.0.0.1:4173',viewport:{width:390,height:844},serviceWorkers:'block'},webServer:{command:'python3 -m http.server 4173 -b 127.0.0.1 --directory dist',port:4173,reuseExistingServer:false}})
