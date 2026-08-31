import test from 'node:test'
import assert from 'node:assert/strict'
import {once} from 'node:events'
import {mkdtempSync} from 'node:fs'
import {tmpdir} from 'node:os'
import path from 'node:path'
process.env.DATA_DIR=mkdtempSync(path.join(tmpdir(),'cedp-workspace-test-'))
const {createApp}=await import('../src/app.js')
const {mutateDb,readDb}=await import('../src/store.js')
const {signToken}=await import('../src/auth.js')

test('role workspaces and mutations enforce tenant, project and transitions',async t=>{
  const roles=['SUPER_ADMIN','COMPANY_ADMIN','PROJECT_ADMIN','WAREHOUSE_MANAGER','MAINTAINER','DISPATCHER','OPERATOR','READ_ONLY','EQUIPMENT_MANAGER','COMPANY_OPERATOR']
  const users=roles.map(role=>({id:`test-${role}`,role,displayName:role,companyId:'company-demo',projectIds:['project-a'],status:'active'}))
  mutateDb(db=>{
    db.users.push(...users,{id:'pending-other-project',companyId:'company-demo',projectIds:['project-a','project-b'],role:'MAINTAINER',status:'pending',displayName:'共享人员',identifier:'shared@example.test'})
    db.projects.push({id:'foreign',companyId:'foreign-company',name:'Foreign'});db.equipment.push({id:'foreign-equipment',projectId:'foreign',equipNo:'SECRET'})
  })
  const server=createApp().listen(0,'127.0.0.1');await once(server,'listening');t.after(()=>server.close())
  const base=`http://127.0.0.1:${server.address().port}`
  const call=(role,url,body)=>fetch(base+url,{method:body?'POST':'GET',headers:{authorization:`Bearer ${signToken(users.find(u=>u.role===role))}`,'content-type':'application/json'},body:body?JSON.stringify(body):undefined})
  const action=(role,a,data,id=crypto.randomUUID())=>call(role,'/api/mobile/actions',{action:a,data,requestId:id})
  for(const role of roles){const response=await call(role,'/api/mobile/workspace');assert.equal(response.status,200);const w=await response.json();assert.ok(!JSON.stringify(w).includes('SECRET'));assert.ok(!w.projects.some(p=>p.id==='foreign'))}
  const warehouse=await (await call('WAREHOUSE_MANAGER','/api/mobile/workspace')).json()
  assert.deepEqual(warehouse.modules.map(m=>m.id),['inventory','stocktakes','suppliers']);assert.equal(warehouse.equipment.length,0)
  assert.equal((await call('MAINTAINER','/api/mobile/workspace?projectId=project-b')).status,403)
  assert.equal((await action('READ_ONLY','maintenance.create',{})).status,403)
  assert.equal((await action('DISPATCHER','inventory.in',{})).status,403)
  assert.equal((await action('COMPANY_ADMIN','maintenance.create',{projectId:'foreign',equipmentId:'foreign-equipment',date:'2026-09-01',name:'无权'})).status,403)
  assert.equal((await action('PROJECT_ADMIN','user.approve',{id:'pending-other-project'})).status,403)
  const tx={id:'inv-demo-1',quantity:2},requestId=crypto.randomUUID(),before=readDb().inventory[0].quantity
  assert.equal((await action('WAREHOUSE_MANAGER','inventory.in',tx,requestId)).status,200)
  assert.equal((await (await action('WAREHOUSE_MANAGER','inventory.in',tx,requestId)).json()).duplicate,true)
  assert.equal(readDb().inventory[0].quantity,before+2)
  assert.equal((await action('WAREHOUSE_MANAGER','inventory.out',{id:'inv-demo-1',quantity:-2})).status,400)
  assert.equal((await action('WAREHOUSE_MANAGER','inventory.out',{id:'inv-demo-1',quantity:99999})).status,409)
  assert.equal((await action('WAREHOUSE_MANAGER','stocktake.create',{projectId:'project-a',inventoryId:'inv-demo-1',actual:7})).status,200)
  const stocktakeId=readDb().stocktakes.at(-1).id
  assert.equal((await action('WAREHOUSE_MANAGER','stocktake.approve',{id:stocktakeId})).status,403)
  assert.equal((await action('PROJECT_ADMIN','stocktake.approve',{id:stocktakeId})).status,200)
  assert.equal(readDb().inventory.find(i=>i.id==='inv-demo-1').quantity,7)
  assert.equal((await action('WAREHOUSE_MANAGER','supplier.create',{projectId:'project-a',name:'供应商A',contact:'陈工',mobile:'+971500000000',address:'Dubai',rating:5,categories:'液压件,电气件'})).status,200)
  assert.ok(readDb().suppliers.some(s=>s.name==='供应商A'))
  assert.equal((await action('OPERATOR','map.geofence',{projectId:'project-a',name:'越权',buffer:0,points:[[55,25],[55.1,25],[55,25.1]]})).status,403)
  assert.equal((await action('PROJECT_ADMIN','map.geofence',{projectId:'project-a',name:'地理围栏',buffer:50,points:[[55,25],[55.1,25],[55,25.1]]})).status,200)
  assert.equal((await action('OPERATOR','map.telemetry',{projectId:'project-a',equipmentId:'equip-demo-1',lat:25.2,lng:55.3,speed:0})).status,200)
  const push=await call('OPERATOR','/api/mobile/push-token',{token:'a'.repeat(64)});assert.equal(push.status,200);assert.ok(readDb().pushTokens.some(x=>x.userId==='test-OPERATOR'))
  assert.equal((await action('MAINTAINER','maintenance.complete',{id:'plan-demo-1',content:'更换滤芯',date:'2026-08-28',cost:20,downtime:1})).status,200)
  assert.equal((await action('MAINTAINER','maintenance.complete',{id:'plan-demo-1',content:'重复',date:'2026-08-28',cost:20,downtime:1})).status,409)
  const dispatch={projectId:'project-a',equipmentId:'equip-demo-1',zoneId:'zone-a1',start:'2026-09-01T08:00:00Z',end:'2026-09-01T10:00:00Z',reason:'施工'}
  assert.equal((await action('DISPATCHER','dispatch.create',dispatch)).status,200)
  assert.equal((await action('DISPATCHER','dispatch.create',dispatch)).status,409)
  const id=readDb().dispatches.at(-1).id
  assert.equal((await action('DISPATCHER','dispatch.approve',{id})).status,403)
  assert.equal((await action('PROJECT_ADMIN','dispatch.approve',{id})).status,200)
  assert.equal((await action('DISPATCHER','dispatch.complete',{id})).status,409)
  assert.equal((await action('DISPATCHER','dispatch.start',{id})).status,200)
  assert.equal((await action('DISPATCHER','dispatch.complete',{id})).status,200)
  assert.equal(readDb().equipment.find(e=>e.id==='equip-demo-1').status,'idle')
  assert.ok(readDb().auditLogs.some(l=>l.action==='mobile.inventory.in'))
})
