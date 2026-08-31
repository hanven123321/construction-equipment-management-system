export const ROLES = Object.freeze({
  SUPER_ADMIN: 'SUPER_ADMIN',
  COMPANY_ADMIN: 'COMPANY_ADMIN',
  COMPANY_OPERATOR: 'COMPANY_OPERATOR',
  PROJECT_ADMIN: 'PROJECT_ADMIN',
  EQUIPMENT_MANAGER: 'EQUIPMENT_MANAGER',
  MAINTAINER: 'MAINTAINER',
  WAREHOUSE_MANAGER: 'WAREHOUSE_MANAGER',
  DISPATCHER: 'DISPATCHER',
  OPERATOR: 'OPERATOR',
  READ_ONLY: 'READ_ONLY'
})

export const ROLE_SCOPE = Object.freeze({
  SUPER_ADMIN: 'company', COMPANY_ADMIN: 'company', COMPANY_OPERATOR: 'company',
  PROJECT_ADMIN: 'project', EQUIPMENT_MANAGER: 'project', MAINTAINER: 'project',
  WAREHOUSE_MANAGER: 'project', DISPATCHER: 'project', OPERATOR: 'project', READ_ONLY: 'assigned'
})

export const PERMISSIONS = Object.freeze({
  PROJECT_MANAGE: 'project.manage', USER_APPROVE: 'user.approve', GEOFENCE_MANAGE: 'geofence.manage',
  EQUIPMENT_READ: 'equipment.read', EQUIPMENT_WRITE: 'equipment.write',
  MAINTENANCE_READ: 'maintenance.read', MAINTENANCE_WRITE: 'maintenance.write',
  INVENTORY_READ: 'inventory.read', INVENTORY_WRITE: 'inventory.write',
  DISPATCH_READ: 'dispatch.read', DISPATCH_WRITE: 'dispatch.write', TRANSFER_WRITE: 'transfer.write',
  MAP_READ: 'map.read', REPORT_READ: 'report.read'
})

