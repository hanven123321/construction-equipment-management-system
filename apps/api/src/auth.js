import jwt from 'jsonwebtoken'
import { readDb } from './store.js'
import { config } from './config.js'
const secret=config.jwtSecret
export const signToken=user=>jwt.sign({sub:user.id,role:user.role,companyId:user.companyId,projectIds:user.projectIds},secret,{expiresIn:'8h',issuer:'cedp-api'})
export function requireAuth(req,res,next){const token=req.headers.authorization?.replace(/^Bearer\s+/i,'');if(!token)return res.status(401).json({code:'AUTH_REQUIRED',message:'请先登录'});try{const payload=jwt.verify(token,secret,{issuer:'cedp-api'});const db=readDb(),user=db.users.find(u=>u.id===payload.sub&&u.status==='active');if(!user)return res.status(401).json({code:'ACCOUNT_INACTIVE',message:'账号不可用'});const company=['SUPER_ADMIN','COMPANY_ADMIN','COMPANY_OPERATOR'].includes(user.role);req.user={...user,scopeProjectIds:db.projects.filter(p=>p.companyId===user.companyId&&(company||(user.projectIds||[]).includes(p.id))).map(p=>p.id)};next()}catch{return res.status(401).json({code:'TOKEN_INVALID',message:'登录已失效'})}}
export const allowRoles=(...roles)=>(req,res,next)=>roles.includes(req.user.role)?next():res.status(403).json({code:'FORBIDDEN',message:'无权执行此操作'})
