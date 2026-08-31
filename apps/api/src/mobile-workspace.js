import bcrypt from 'bcryptjs'
import { createHash } from 'node:crypto'
import { requireAuth } from './auth.js'
import { readDb, mutateDb, audit } from './store.js'

const admins = ['SUPER_ADMIN','COMPANY_ADMIN','PROJECT_ADMIN']
const company = ['SUPER_ADMIN','COMPANY_ADMIN','COMPANY_OPERATOR']
const modules = {
  SUPER_ADMIN:['equipment','projects','users','maintenance','inventory','stocktakes','suppliers','dispatch','purchases','map','audit'],
  COMPANY_ADMIN:['equipment','projects','users','maintenance','inventory','stocktakes','suppliers','dispatch','purchases','map','audit'],
  PROJECT_ADMIN:['equipment','projects','users','maintenance','inventory','stocktakes','suppliers','dispatch','purchases','map'],
  EQUIPMENT_MANAGER:['equipment'], MAINTAINER:['equipment','maintenance','purchases'],
  WAREHOUSE_MANAGER:['inventory','stocktakes','suppliers'], DISPATCHER:['equipment','dispatch','map'],
  OPERATOR:['equipment','map'], READ_ONLY:['equipment','map'], COMPANY_OPERATOR:['equipment','projects','map']
}
const scope = (db,u) => db.projects.filter(p=>p.companyId===u.companyId&&(company.includes(u.role)||(u.projectIds||[]).includes(p.id)))
const fail = (message,status=400) => { const e=new Error(message);e.status=status;throw e }
const text = (v,name,max=200) => {if(typeof v!=='string'||!v.trim()||v.length>max)fail(`${name}不能为空，且不超过${max}字`);return v.trim()}
const num = (v,name,min=0,max=1000000)=>{if(typeof v!=='number'||!Number.isFinite(v)||v<min||v>max)fail(`${name}数值无效`);return v}
const date = v=>{if(typeof v!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(v)||!Number.isFinite(Date.parse(v))||new Date(v).toISOString().slice(0,10)!==v)fail('日期无效');return v}
const titles={equipment:'设备台账',projects:'项目管理',users:'人员与审批',maintenance:'维保中心',inventory:'物资仓库',stocktakes:'扫码盘点',suppliers:'供应商',dispatch:'调度中心',purchases:'采购申请',map:'位置与围栏',audit:'操作日志'}
const icons={equipment:'truck.box',projects:'building.2',users:'person.2',maintenance:'wrench.and.screwdriver',inventory:'shippingbox',stocktakes:'barcode.viewfinder',suppliers:'person.crop.rectangle.stack',dispatch:'arrow.triangle.swap',purchases:'cart',map:'map',audit:'clock.arrow.circlepath'}
const writable=(u,module)=>admins.includes(u.role)||({maintenance:['MAINTAINER'],inventory:['WAREHOUSE_MANAGER'],stocktakes:['WAREHOUSE_MANAGER'],suppliers:['WAREHOUSE_MANAGER'],dispatch:['DISPATCHER'],purchases:['MAINTAINER'],map:['EQUIPMENT_MANAGER','DISPATCHER','OPERATOR']}[module]||[]).includes(u.role)
const manageable=(u,target,ids)=>target.companyId===u.companyId&&target.id!==u.id&&target.role!=='SUPER_ADMIN'&&(u.role!=='PROJECT_ADMIN'||(!company.includes(target.role)&&target.role!=='PROJECT_ADMIN'&&target.projectIds?.length&&target.projectIds.every(id=>ids.has(id))))

export function registerMobileWorkspace(app){
  app.post('/api/mobile/push-token',requireAuth,(req,res)=>{const token=String(req.body.token||'').toLowerCase();if(!/^[a-f0-9]{32,256}$/.test(token))return res.status(400).json({message:'推送令牌无效'});mutateDb(db=>{db.pushTokens??=[];db.pushTokens=db.pushTokens.filter(x=>x.token!==token&&x.userId!==req.user.id);db.pushTokens.push({token,userId:req.user.id,companyId:req.user.companyId,projectIds:req.user.scopeProjectIds,platform:'ios',updatedAt:new Date().toISOString()});audit(db,req.user.id,'mobile.push.register','push_token',req.user.id)});res.json({ok:true})})
  app.get('/api/mobile/workspace',requireAuth,(req,res)=>{
    const db=readDb(),u=req.user,projects=scope(db,u),ids=new Set(projects.map(p=>p.id)),allowed=modules[u.role]||[]
    const selected=String(req.query.projectId||'')
    if(selected&&!ids.has(selected))return res.status(403).json({message:'项目不在授权范围'})
    const visible=new Set(selected?[selected]:ids),inScope=x=>visible.has(x.projectId)
    const equipment=db.equipment.filter(inScope),label=id=>equipment.find(e=>e.id===id)?.equipmentName||equipment.find(e=>e.id===id)?.model||'设备'
    const card=(x,title,subtitle,status,detail,actions=[],scanCode='')=>({id:x.id,projectId:x.projectId||'',title,subtitle:subtitle||'',status:status||'',detail,actions,scanCode})
    const groups=[]
    const add=(id,items,create)=>{if(allowed.includes(id))groups.push({id,title:titles[id],icon:icons[id],items,canCreate:!!create})}
    add('equipment',equipment.map(e=>card(e,e.equipmentName||e.model||e.equipNo,`${e.equipNo} · ${e.plateNo||'无车牌'}`,e.status,[`出租单位：${e.lessorName||'—'}`,`白班司机：${e.dayOperatorName||e.operatorName||'—'}`,`夜班司机：${e.nightOperatorName||'—'}`])),false)
    add('projects',projects.filter(p=>visible.has(p.id)).map(p=>card({...p,projectId:p.id},p.name,p.code,p.status,[`负责人：${p.manager||'—'}`,`地址：${p.address||'—'}`],admins.includes(u.role)?['project.edit']:[])),['SUPER_ADMIN','COMPANY_ADMIN'].includes(u.role))
    add('users',db.users.filter(t=>t.companyId===u.companyId&&(company.includes(u.role)?(!selected||t.projectIds?.includes(selected)):manageable(u,t,visible))).map(t=>card(t,t.displayName,t.identifier,t.status,[`角色：${t.role}`],manageable(u,t,visible)?(t.status==='pending'?['user.approve','user.reject']:['active','disabled'].includes(t.status)?[t.status==='active'?'user.disable':'user.enable']:[]):[])),admins.includes(u.role))
    add('maintenance',db.maintenancePlans.filter(inScope).map(p=>card(p,p.name,label(p.equipmentId),p.status,[`计划日期：${p.dueDate}`,...db.maintenanceRecords.filter(r=>r.planId===p.id&&inScope(r)).map(r=>`${r.date} · ${r.maintainer} · ${r.content} · 费用 ${r.cost} · 停机 ${r.downtime} 小时`)],p.status==='pending'&&writable(u,'maintenance')?['maintenance.complete']:[])),writable(u,'maintenance'))
    add('inventory',db.inventory.filter(inScope).map(i=>{const p=db.parts.find(p=>p.id===i.partId);return card(i,p?.name||'配件',`${p?.partNo||''} · ${i.location}`,Number(i.quantity)-Number(i.frozenQuantity||0)<=Number(p?.safetyStock||0)?'low_stock':'normal',[`库存：${i.quantity} ${p?.unit||''}`,`可用：${Number(i.quantity)-Number(i.frozenQuantity||0)}`,`安全库存：${p?.safetyStock||0}`,...db.inventoryLogs.filter(l=>l.projectId===i.projectId&&l.partId===i.partId&&l.location===i.location).slice(-10).reverse().map(l=>`${l.time} · ${l.type==='in'?'入库':'出库'} ${l.quantity} · 结存 ${l.balance}`)],writable(u,'inventory')?['inventory.in','inventory.out']:[],p?.barcode||p?.partNo||'')}),writable(u,'inventory'))
    add('stocktakes',db.stocktakes.filter(inScope).map(s=>card(s,`盘点单 ${s.id.slice(0,8)}`,`${s.lines.length} 项`,s.status,[`提交：${s.createdAt}`,...s.lines.map(l=>`账面 ${l.bookQuantity} · 实盘 ${l.actualQuantity} · 差异 ${l.difference}`)],admins.includes(u.role)&&s.status==='pending_approval'?['stocktake.approve','stocktake.reject']:[])),writable(u,'stocktakes'))
    add('suppliers',db.suppliers.filter(inScope).map(s=>card(s,s.name,`${s.contact||'—'} · ${s.mobile||'—'}`,s.status||'active',[`地址：${s.address||'—'}`,`评级：${s.rating||0}`,`供应范围：${(s.categories||[]).join('、')||'—'}`],writable(u,'suppliers')?['supplier.edit','supplier.disable']:[])),writable(u,'suppliers'))
    add('dispatch',db.dispatches.filter(inScope).map(d=>card(d,label(d.equipmentId),db.zones.find(z=>z.id===d.toZoneId)?.name||'工区',d.status,[`开始：${d.planStart}`,`结束：${d.planEnd}`,`原因：${d.reason||'—'}`],admins.includes(u.role)&&d.status==='pending'?['dispatch.approve','dispatch.reject']:writable(u,'dispatch')&&d.status==='approved'?['dispatch.start']:writable(u,'dispatch')&&d.status==='active'?['dispatch.complete']:[])),writable(u,'dispatch'))
    add('purchases',db.purchaseRequests.filter(inScope).map(p=>card(p,p.partName,`数量 ${p.quantity}`,p.status,[`预估金额：${p.estimatedAmount||0}`],admins.includes(u.role)&&p.status==='pending'?['purchase.approve','purchase.reject']:[])),writable(u,'purchases'))
    const mapDevices=equipment.map(e=>{const t=db.gpsTracks.filter(t=>t.equipmentId===e.id).sort((a,b)=>b.timestamp.localeCompare(a.timestamp))[0];return t?{id:e.id,name:e.equipmentName||e.model||e.equipNo,projectId:e.projectId,lat:t.lat,lng:t.lng,status:t.status,timestamp:t.timestamp}:null}).filter(Boolean)
    const mapFences=db.geofences.filter(inScope).filter(f=>Array.isArray(f.coordinates)&&f.coordinates.every(p=>Array.isArray(p)&&Math.abs(Number(p[0]))<=180&&Math.abs(Number(p[1]))<=90))
    add('map',mapDevices.map(d=>card(d,d.name,new Date(d.timestamp).toLocaleString('zh-CN'),d.status,[`${d.lat.toFixed(6)}, ${d.lng.toFixed(6)}`])),writable(u,'map'))
    const actorIds=new Set(db.users.filter(t=>t.companyId===u.companyId).map(t=>t.id))
    add('audit',db.auditLogs.filter(l=>actorIds.has(l.actorId)).slice(-100).reverse().map(l=>card(l,l.action,l.createdAt,'',[`对象：${l.targetType}`,`编号：${l.targetId}`])),false)
    const safeEquipment=allowed.includes('equipment')?equipment.map(e=>({id:e.id,equipNo:e.equipNo,equipmentName:e.equipmentName||e.model||'',model:e.model||'',plateNo:e.plateNo||'',projectId:e.projectId,lessorName:e.lessorName||'',dayOperatorName:e.dayOperatorName||e.operatorName||'',nightOperatorName:e.nightOperatorName||'',status:e.status||''})):[]
    res.json({modules:groups,projects:projects.map(p=>({id:p.id,name:p.name})),equipment:safeEquipment,zones:allowed.includes('dispatch')?db.zones.filter(inScope).map(z=>({id:z.id,name:z.name,projectId:z.projectId})):[],mapDevices,mapFences,scopeLabel:company.includes(u.role)?'本公司授权项目':'已授权项目',updatedAt:new Date().toISOString()})
  })

  app.post('/api/mobile/actions',requireAuth,(req,res)=>{
    try {
      const u=req.user,b=req.body
      if(!b||typeof b.requestId!=='string'||!/^[\w-]{16,64}$/.test(b.requestId))fail('请求编号无效')
      const action=text(b.action,'操作'),module=action.split('.')[0],data=b.data||{}
      const moduleKey={user:'users',project:'projects',purchase:'purchases',supplier:'suppliers',stocktake:'stocktakes'}[module]||module
      if(!(modules[u.role]||[]).includes(moduleKey)||!writable(u,moduleKey))fail('当前角色不能执行此操作',403)
      const result=mutateDb(db=>{
        db.mobileActions??=[]
        const payload=createHash('sha256').update(JSON.stringify({action,data})).digest('hex'),previous=db.mobileActions.find(r=>r.actorId===u.id&&r.requestId===b.requestId)
        if(previous){if(previous.payload!==payload)fail('请求编号冲突',409);return {ok:true,duplicate:true}}
        const ids=new Set(scope(db,u).map(p=>p.id)),check=id=>{if(!ids.has(id))fail('项目不在授权范围',403)}
        const record=(collection)=>{const r=db[collection].find(r=>r.id===data.id);if(!r)fail('记录不存在',404);check(r.projectId);return r}
        const eq=()=>{check(data.projectId);const e=db.equipment.find(e=>e.id===data.equipmentId&&e.projectId===data.projectId);if(!e)fail('设备与项目不匹配');return e}
        const now=new Date().toISOString();let target=data.id||crypto.randomUUID()
        if(action==='maintenance.create'){
          eq();db.maintenancePlans.push({id:target,projectId:data.projectId,equipmentId:data.equipmentId,name:text(data.name,'计划名称'),dueDate:date(data.date),triggerType:'date',status:'pending',createdAt:now})
        }else if(action==='maintenance.complete'){
          const p=record('maintenancePlans');if(p.status!=='pending')fail('计划已经处理',409)
          db.maintenanceRecords.push({id:crypto.randomUUID(),projectId:p.projectId,equipmentId:p.equipmentId,planId:p.id,type:'maintenance',content:text(data.content,'维保内容'),maintainer:u.displayName,date:date(data.date),cost:num(data.cost,'费用'),downtime:num(data.downtime,'停机时间',0,8760),createdAt:now});p.status='completed'
        }else if(action==='inventory.create'){
          check(data.projectId);const partNo=text(data.code,'配件编号')
          if(db.parts.some(p=>p.partNo===partNo))fail('配件编号已存在，请从现有库存办理入库',409)
          const partId=crypto.randomUUID(),quantity=num(data.quantity,'初始数量'),location=text(data.location,'库位')
          db.parts.push({id:partId,partNo,name:text(data.name,'配件名称'),unit:text(data.unit,'单位',20),safetyStock:num(data.safetyStock,'安全库存'),refPrice:0})
          db.inventory.push({id:target,projectId:data.projectId,partId,quantity,frozenQuantity:0,location})
          db.inventoryLogs.push({id:crypto.randomUUID(),projectId:data.projectId,partId,type:'in',quantity,location,operatorId:u.id,time:now,balance:quantity})
        }else if(action==='stocktake.create'){
          check(data.projectId);const i=db.inventory.find(i=>i.id===data.inventoryId&&i.projectId===data.projectId);if(!i)fail('库存记录不存在')
          const actual=num(data.actual,'实盘数量'),line={inventoryId:i.id,bookQuantity:Number(i.quantity),actualQuantity:actual,difference:actual-Number(i.quantity)}
          db.stocktakes.push({id:target,projectId:i.projectId,status:'pending_approval',lines:[line],createdBy:u.id,createdAt:now})
        }else if(['stocktake.approve','stocktake.reject'].includes(action)){
          if(!admins.includes(u.role))fail('仅管理员可以审批盘点',403);const s=record('stocktakes');if(s.status!=='pending_approval')fail('盘点单已处理',409)
          if(action.endsWith('approve'))for(const l of s.lines){const i=db.inventory.find(i=>i.id===l.inventoryId&&i.projectId===s.projectId);if(i)i.quantity=l.actualQuantity}
          s.status=action.endsWith('approve')?'approved':'rejected';s.approvedBy=u.id;s.approvedAt=now
        }else if(action==='supplier.create'){
          check(data.projectId);db.suppliers.push({id:target,projectId:data.projectId,name:text(data.name,'供应商名称'),contact:text(data.contact,'联系人'),mobile:text(data.mobile,'联系电话',30),address:text(data.address,'地址'),rating:num(data.rating,'评级',0,5),categories:String(data.categories||'').split(/[、,]/).map(v=>v.trim()).filter(Boolean),status:'active',createdAt:now})
        }else if(action==='supplier.edit'){
          const s=record('suppliers');Object.assign(s,{name:text(data.name,'供应商名称'),contact:text(data.contact,'联系人'),mobile:text(data.mobile,'联系电话',30),address:text(data.address,'地址'),rating:num(data.rating,'评级',0,5),categories:String(data.categories||'').split(/[、,]/).map(v=>v.trim()).filter(Boolean),updatedAt:now})
        }else if(action==='supplier.disable'){
          const s=record('suppliers');s.status=s.status==='disabled'?'active':'disabled';s.updatedAt=now
        }else if(action==='map.telemetry'){
          eq();const lat=num(data.lat,'纬度',-90,90),lng=num(data.lng,'经度',-180,180),track={id:target,equipmentId:data.equipmentId,projectId:data.projectId,lat,lng,mapX:lng,mapY:lat,speed:num(data.speed||0,'速度'),status:'idle',fuelLevel:0,timestamp:now};db.gpsTracks.push(track)
        }else if(action==='map.geofence'){
          if(!admins.includes(u.role))fail('仅管理员可以编辑围栏',403);check(data.projectId)
          if(!Array.isArray(data.points)||data.points.length<3||data.points.length>100||!data.points.every(p=>Array.isArray(p)&&p.length===2&&Number.isFinite(p[0])&&Number.isFinite(p[1])&&Math.abs(p[0])<=180&&Math.abs(p[1])<=90))fail('围栏坐标无效')
          const shape=['polygon','rectangle','circle'].includes(data.type)?data.type:'polygon',existing=data.id&&db.geofences.find(f=>f.id===data.id&&f.projectId===data.projectId)
          if(existing)Object.assign(existing,{name:text(data.name,'围栏名称'),type:shape,bufferDistance:num(data.buffer,'缓冲距离',0,10000),coordinates:data.points,enabled:true,updatedAt:now})
          else db.geofences.push({id:target,projectId:data.projectId,name:text(data.name,'围栏名称'),type:shape,bufferDistance:num(data.buffer,'缓冲距离',0,10000),coordinates:data.points,enabled:true,updatedAt:now})
        }else if(['inventory.in','inventory.out'].includes(action)){
          const i=record('inventory'),quantity=num(data.quantity,'数量',0.001),sign=action==='inventory.in'?1:-1
          if(sign<0&&Number(i.quantity)-Number(i.frozenQuantity||0)<quantity)fail('可用库存不足',409)
          i.quantity=Number(i.quantity)+sign*quantity
          db.inventoryLogs.push({id:crypto.randomUUID(),projectId:i.projectId,partId:i.partId,type:sign>0?'in':'out',quantity,location:i.location,operatorId:u.id,time:now,balance:i.quantity})
        }else if(action==='dispatch.create'){
          const e=eq();if(['fault','exited'].includes(e.status))fail('故障或退场设备不可调度')
          if(e.isSpecial&&e.nextInspectionDate&&Date.parse(e.nextInspectionDate)<Date.now())fail('设备检测已过期')
          if(!db.zones.some(z=>z.id===data.zoneId&&z.projectId===data.projectId))fail('目标工区无效')
          const start=Date.parse(data.start),end=Date.parse(data.end);if(!Number.isFinite(start)||!Number.isFinite(end)||end<=start)fail('结束时间必须晚于开始时间')
          if(db.dispatches.some(d=>d.equipmentId===e.id&&!['rejected','completed'].includes(d.status)&&start<Date.parse(d.planEnd)&&end>Date.parse(d.planStart)))fail('该时段已有调度计划',409)
          db.dispatches.push({id:target,projectId:e.projectId,equipmentId:e.id,toZoneId:data.zoneId,planStart:new Date(start).toISOString(),planEnd:new Date(end).toISOString(),reason:text(data.reason,'调度原因'),status:'pending',createdBy:u.id,createdAt:now})
        }else if(action.startsWith('dispatch.')){
          const d=record('dispatches'),states={approve:['pending','approved'],reject:['pending','rejected'],start:['approved','active'],complete:['active','completed']},transition=states[action.split('.')[1]]
          if(!transition)fail('不支持的操作');if(['approve','reject'].includes(action.split('.')[1])&&!admins.includes(u.role))fail('仅管理员可以审批',403)
          if(d.status!==transition[0])fail('状态已变化，请刷新',409);d.status=transition[1];d.updatedAt=now;d.approvedBy=u.id
          const e=db.equipment.find(e=>e.id===d.equipmentId&&e.projectId===d.projectId);if(e&&['approved','active'].includes(d.status)){if(['fault','exited'].includes(e.status))fail('设备不可调度');e.status='dispatching'}if(e&&d.status==='completed'&&e.status==='dispatching')e.status='idle'
        }else if(action==='purchase.create'){
          check(data.projectId);db.purchaseRequests.push({id:target,projectId:data.projectId,partName:text(data.name,'配件名称'),quantity:num(data.quantity,'数量',0.001),estimatedAmount:num(data.cost,'金额'),status:'pending',applicantId:u.id,createdAt:now})
        }else if(['purchase.approve','purchase.reject'].includes(action)){
          if(!admins.includes(u.role))fail('仅管理员可以审批',403);const p=record('purchaseRequests');if(p.status!=='pending')fail('申请已处理',409);p.status=action.endsWith('approve')?'approved':'rejected';p.approvedBy=u.id;p.approvedAt=now
        }else if(action==='project.create'){
          if(!['SUPER_ADMIN','COMPANY_ADMIN'].includes(u.role))fail('仅公司管理员可以创建项目',403)
          const code=text(data.code,'项目编号');if(db.projects.some(p=>p.code===code))fail('项目编号已存在',409)
          db.projects.push({id:target,companyId:u.companyId,name:text(data.name,'项目名称'),code,manager:text(data.manager,'负责人'),address:text(data.address,'地址'),status:'active',createdAt:now})
        }else if(action==='project.edit'){
          check(data.id);const p=db.projects.find(p=>p.id===data.id);Object.assign(p,{name:text(data.name,'项目名称'),manager:text(data.manager,'负责人'),address:text(data.address,'地址'),updatedAt:now})
        }else if(action==='user.create'){
          check(data.projectId);const roles=['EQUIPMENT_MANAGER','MAINTAINER','WAREHOUSE_MANAGER','DISPATCHER','OPERATOR','READ_ONLY'];if(u.role!=='PROJECT_ADMIN')roles.push('PROJECT_ADMIN','COMPANY_ADMIN','COMPANY_OPERATOR')
          if(!roles.includes(data.role))fail('不能分配该角色',403)
          const identifier=text(data.identifier,'邮箱或手机号').toLowerCase();if(!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(identifier)&&!/^\+?[1-9]\d{7,14}$/.test(identifier))fail('仅支持邮箱或手机号')
          if(db.users.some(t=>t.identifier===identifier))fail('账号已存在',409)
          const password=text(data.password,'密码',128);if(password.length<10)fail('密码至少10位')
          db.users.push({id:target,companyId:u.companyId,projectIds:company.includes(data.role)?[]:[data.projectId],identifier,displayName:text(data.name,'姓名'),role:data.role,status:'active',passwordHash:bcrypt.hashSync(password,12),createdAt:now})
        }else if(['user.approve','user.reject','user.enable','user.disable'].includes(action)){
          const t=db.users.find(t=>t.id===data.id);if(!t||!manageable(u,t,ids))fail('无权管理该账号',403)
          const transition={approve:['pending','active'],reject:['pending','rejected'],enable:['disabled','active'],disable:['active','disabled']}[action.split('.')[1]]
          if(t.status!==transition[0])fail('账号状态已变化',409);t.status=transition[1];t.approvedBy=u.id;t.updatedAt=now
        }else fail('不支持的操作')
        // Do not persist passwords or full request bodies in replay/audit metadata.
        db.mobileActions.push({actorId:u.id,requestId:b.requestId,payload,createdAt:now})
        audit(db,u.id,`mobile.${action}`,module,target)
        return {ok:true,duplicate:false}
      })
      res.json(result)
    }catch(e){res.status(e.status||500).json({message:e.status?e.message:'操作失败，请稍后重试'})}
  })
}
