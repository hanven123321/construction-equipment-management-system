import { createApp } from './app.js'
import { validateStore } from './store.js'
validateStore()
const port = Number(process.env.PORT || 3100)
const server=createApp().listen(port, '0.0.0.0', () => console.log(`CEDP API listening on port ${port}`))
for(const signal of ['SIGTERM','SIGINT'])process.on(signal,()=>{server.close(()=>process.exit(0));setTimeout(()=>process.exit(1),10000).unref()})
