import test from 'node:test'
import assert from 'node:assert/strict'
import { loadConfig } from '../src/config.js'
import { validateProductionData } from '../src/production-data.js'
import bcrypt from 'bcryptjs'

const validEnv = {NODE_ENV:'production', JWT_SECRET:'a'.repeat(48), DATA_DIR:'/data', ALLOWED_ORIGINS:'https://equipment.example.com'}
test('production refuses missing or development secrets', () => {
  assert.throws(() => loadConfig({...validEnv, JWT_SECRET:''}), /JWT_SECRET/)
  assert.throws(() => loadConfig({...validEnv, JWT_SECRET:'development-only-change-in-production'}), /JWT_SECRET/)
})
test('production requires persistent storage and exact origins', () => {
  assert.throws(() => loadConfig({...validEnv, DATA_DIR:''}), /DATA_DIR/)
  for(const origin of ['', '*', 'https://equipment.example.com/path']) {
    assert.throws(() => loadConfig({...validEnv, ALLOWED_ORIGINS:origin}), /ALLOWED_ORIGINS/)
  }
  assert.deepEqual(loadConfig(validEnv).allowedOrigins, ['https://equipment.example.com'])
})
function fixture() {
  const db=Object.fromEntries('companies projects users auditLogs zones geofences equipment equipmentDaily maintenancePlans maintenanceRecords purchaseRequests parts inventory inventoryLogs stocktakes suppliers dispatches transfers gpsTracks locationAlerts'.split(' ').map(k=>[k,[]]))
  db.users=[{identifier:'owner@example.com',role:'SUPER_ADMIN',status:'active',passwordHash:bcrypt.hashSync('test-only-safe-password',4)}]
  return db
}
test('production data validation rejects demo credentials and absent administrator', () => {
  const db=fixture()
  assert.doesNotThrow(()=>validateProductionData(db))
  db.users[0].passwordHash=bcrypt.hashSync('Admin@123456',4)
  assert.throws(()=>validateProductionData(db), /demonstration/)
  db.users=[]
  assert.throws(()=>validateProductionData(db), /administrator/)
})
test('production requires explicit schema migration', () => {
  const db=fixture(); delete db.equipment
  assert.throws(()=>validateProductionData(db), /migration/)
})
