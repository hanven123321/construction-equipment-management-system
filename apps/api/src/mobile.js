import { requireAuth } from './auth.js'
import { readDb, mutateDb, audit } from './store.js'

export function registerMobile(app) {
  app.post('/api/mobile/equipment/:id/collection', requireAuth, (req, res) => {
    const db = readDb(), equipment = db.equipment.find(e => e.id === req.params.id)
    if (!equipment) return res.status(404).json({message:'设备不存在'})
    const project = db.projects.find(p => p.id === equipment.projectId)
    const role = req.user.role
    const company = ['SUPER_ADMIN','COMPANY_ADMIN'].includes(role)
    if (!['SUPER_ADMIN','COMPANY_ADMIN','PROJECT_ADMIN','EQUIPMENT_MANAGER','OPERATOR'].includes(role) ||
        !project || project.companyId !== req.user.companyId || (!company && !req.user.projectIds.includes(project.id))) {
      return res.status(403).json({message:'无权采集该项目设备数据'})
    }
    const {requestId,date,shift,hours,fuel,workLocation} = req.body
    if (typeof requestId !== 'string' || !/^[a-zA-Z0-9-]{16,64}$/.test(requestId) ||
        typeof date !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(date) || !Number.isFinite(Date.parse(date)) || new Date(date).toISOString().slice(0,10) !== date ||
        !['day','night'].includes(shift) || typeof hours !== 'number' || !Number.isFinite(hours) || hours < 0 || hours > 24 ||
        typeof fuel !== 'number' || !Number.isFinite(fuel) || fuel < 0 || fuel > 100000 ||
        (workLocation !== undefined && (typeof workLocation !== 'string' || workLocation.length > 200))) {
      return res.status(400).json({message:'请检查日期、班次、工时（0—24）和油耗（非负数）'})
    }
    const payload = JSON.stringify({equipmentId:equipment.id,date,shift,hours,fuel,workLocation:workLocation||''})
    const result = mutateDb(current => {
      current.mobileSubmissions ??= []
      const previous = current.mobileSubmissions.find(x => x.actorId === req.user.id && x.requestId === requestId)
      if(previous) return previous.payload === payload ? {record:previous.record,duplicate:true} : {conflict:true}
      let record = current.equipmentDaily.find(x => x.equipmentId === equipment.id && x.date === date)
      const dayHours = shift === 'day' ? hours : Number(record?.dayHours ?? record?.workHours ?? 0)
      const nightHours = shift === 'night' ? hours : Number(record?.nightHours || 0)
      if(dayHours + nightHours > 24) return {invalid:true}
      // Existing unallocated fuel is retained until an administrator assigns it.
      const unallocatedFuel = record?.unallocatedFuel ?? (record?.dayFuel === undefined && record?.nightFuel === undefined ? Number(record?.fuelConsumption || 0) : 0)
      const dayFuel = shift === 'day' ? fuel : Number(record?.dayFuel || 0)
      const nightFuel = shift === 'night' ? fuel : Number(record?.nightFuel || 0)
      if(!record){record={id:crypto.randomUUID(),equipmentId:equipment.id,projectId:project.id,date};current.equipmentDaily.push(record)}
      Object.assign(record,{dayHours,nightHours,workHours:dayHours+nightHours,dayFuel,nightFuel,unallocatedFuel,fuelConsumption:dayFuel+nightFuel+unallocatedFuel,workLocation:workLocation||record.workLocation||'',source:'ios',updatedAt:new Date().toISOString()})
      const snapshot=structuredClone(record)
      current.mobileSubmissions.push({requestId,actorId:req.user.id,payload,record:snapshot})
      audit(current,req.user.id,'mobile.collection','equipment',equipment.id,{date,shift,hours,fuel,requestId})
      return {record:snapshot,duplicate:false}
    })
    if(result.conflict)return res.status(409).json({message:'重复请求编号对应的数据不同，请重新提交'})
    if(result.invalid)return res.status(400).json({message:'白夜班合计不能超过24小时'})
    res.json(result)
  })
}
