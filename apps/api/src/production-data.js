import bcrypt from 'bcryptjs'

// Fail closed: deployment must migrate and provision accounts explicitly.
// Never silently seed demonstrations or reset an existing administrator.
export function validateProductionData(db) {
  const collections = ['companies','projects','users','auditLogs','zones','geofences','equipment','equipmentDaily','maintenancePlans','maintenanceRecords','purchaseRequests','parts','inventory','inventoryLogs','stocktakes','suppliers','dispatches','transfers','gpsTracks','locationAlerts']
  for (const name of collections) {
    if (!Array.isArray(db[name])) throw new Error(`Production data migration required: ${name}`)
  }
  if (!db.users.some(u => u.role === 'SUPER_ADMIN' && u.status === 'active')) {
    throw new Error('Provision an active administrator before production startup')
  }
  for (const user of db.users) {
    if (user.identifier === 'admin@cedp.local' || (user.passwordHash && bcrypt.compareSync('Admin@123456', user.passwordHash))) {
      throw new Error('Remove demonstration credentials before production startup')
    }
  }
}
