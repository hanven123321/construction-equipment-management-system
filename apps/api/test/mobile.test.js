import test from 'node:test'
import assert from 'node:assert/strict'
import { once } from 'node:events'
import { mkdtempSync } from 'node:fs'
import { tmpdir } from 'node:os'
import path from 'node:path'

process.env.DATA_DIR=mkdtempSync(path.join(tmpdir(),'cedp-mobile-test-'))
const { createApp }=await import('../src/app.js')
const { mutateDb }=await import('../src/store.js')
const { signToken }=await import('../src/auth.js')

test('mobile collection preserves shifts, rejects invalid data and enforces scope',async t=>{
  const server=createApp().listen(0,'127.0.0.1');await once(server,'listening');t.after(()=>server.close())
  const base=`http://127.0.0.1:${server.address().port}`
  const users=[['allowed','OPERATOR',['project-a']],['denied','OPERATOR',['project-b']],['reader','READ_ONLY',['project-a']]].map(([id,role,projectIds])=>({id,role,projectIds,companyId:'company-demo',status:'active'}))
  mutateDb(db=>db.users.push(...users))
  const send=(body,user=users[0])=>fetch(base+'/api/mobile/equipment/equip-demo-1/collection',{method:'POST',headers:{'content-type':'application/json',authorization:`Bearer ${signToken(user)}`},body:JSON.stringify(body)})
  const day={requestId:crypto.randomUUID(),date:'2026-08-20',shift:'day',hours:8,fuel:30,workLocation:'A区'}
  assert.equal((await send(day,users[1])).status,403)
  assert.equal((await send(day,users[2])).status,403)
  assert.equal((await send({...day,date:'2026-02-30'})).status,400)
  assert.equal((await send({...day,hours:'NaN'})).status,400)
  assert.equal((await send({...day,fuel:-1})).status,400)
  let response=await send(day);assert.equal(response.status,200)
  const night={...day,requestId:crypto.randomUUID(),shift:'night',hours:6,fuel:20}
  response=await send(night);let value=await response.json()
  assert.equal(value.record.dayHours,8);assert.equal(value.record.nightHours,6);assert.equal(value.record.workHours,14);assert.equal(value.record.fuelConsumption,50)
  value=await (await send(night)).json();assert.equal(value.duplicate,true)
  assert.equal((await send({...night,hours:7})).status,409)
  assert.equal((await send({...night,requestId:crypto.randomUUID(),hours:20})).status,400)
  value=await (await send({...day,requestId:crypto.randomUUID(),hours:9,fuel:35})).json()
  assert.equal(value.record.nightHours,6);assert.equal(value.record.workHours,15);assert.equal(value.record.fuelConsumption,55)
  const photo=(user=users[0],accuracy='12')=>fetch(base+'/api/equipment/equip-demo-1/files?category=entry&source=ios',{method:'POST',headers:{authorization:`Bearer ${signToken(user)}`,'content-type':'image/jpeg','x-file-name':'capture.jpg','x-capture-time':new Date().toISOString(),'x-gps-lat':'25.2','x-gps-lng':'55.3','x-gps-accuracy':accuracy},body:Buffer.from('fake-jpeg')})
  assert.equal((await photo(users[1])).status,403)
  assert.equal((await photo(users[0],'200')).status,400)
  response=await photo();assert.equal(response.status,201);value=await response.json();assert.equal(value.file.capture.source,'ios');assert.equal(value.file.capture.accuracy,12);assert.match(value.file.capture.sha256,/^[a-f0-9]{64}$/)
})
