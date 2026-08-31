<script setup>
import {computed,ref} from 'vue'
const props=defineProps({data:Object,equipment:Array,projects:Array})
defineEmits(['delete'])
const tab=ref('inventory'),selected=ref(null),kind=ref('inventory'),projectId=ref('')
const inventory=computed(()=>props.data.inventory.filter(x=>!projectId.value||x.projectId===projectId.value))
const suppliers=computed(()=>props.data.suppliers.filter(x=>!projectId.value||x.projectId===projectId.value))
const logs=computed(()=>props.data.logs.filter(x=>!projectId.value||x.projectId===projectId.value))
const summary=computed(()=>({varieties:inventory.value.length,totalQuantity:inventory.value.reduce((n,x)=>n+Number(x.quantity||0),0),totalValue:inventory.value.reduce((n,x)=>n+Number(x.value||0),0),lowStock:inventory.value.filter(x=>x.lowStock).length}))
const turnover=computed(()=>logs.value.reduce((n,x)=>n+Number(x.quantity||0),0))
function open(x,k){selected.value=x;kind.value=k}
</script>
<template>
  <div class="project-scope-filter"><b>仓库分析项目</b><select v-model="projectId"><option value="">全部项目</option><option v-for="p in projects" :key="p.id" :value="p.id">{{p.name}}</option></select><span>{{projectId?projects.find(p=>p.id===projectId)?.name:'全公司汇总'}}</span></div>
  <section class="ledger-insights"><article><small>库存品种</small><strong>{{summary.varieties}}</strong><p>库存总量 {{summary.totalQuantity}}</p></article><article :class="{warning:summary.lowStock}"><small>低库存预警</small><strong>{{summary.lowStock}}</strong><p>安全库存预警</p></article><article><small>库存总金额</small><strong>¥{{summary.totalValue.toLocaleString()}}</strong><p>参考单价计算</p></article><article><small>累计流转量</small><strong>{{turnover}}</strong><p>当前项目出入库流水</p></article></section>
  <div class="maintenance-tabs"><button v-for="x in [['inventory','实时库存'],['parts','配件档案'],['suppliers','供应商']]" :key="x[0]" :class="{active:tab===x[0]}" @click="tab=x[0]">{{x[1]}}</button></div>
  <section class="panel"><template v-if="tab==='inventory'"><article v-for="i in inventory" :key="i.id" class="part-row clickable" @click="open(i,'inventory')"><div><b>{{i.part.name}}</b><p>{{projects.find(p=>p.id===i.projectId)?.name}} · {{i.part.partNo}} · {{i.location}}</p></div><strong>{{i.available}} {{i.part.unit}}</strong></article></template><template v-else-if="tab==='parts'"><article v-for="p in data.parts" :key="p.id" class="part-row clickable" @click="open(p,'parts')"><div><b>{{p.name}}</b><p>{{p.partNo}} · {{p.spec}}</p></div><strong>¥{{p.refPrice}} / {{p.unit}}</strong></article></template><template v-else><article v-for="s in suppliers" :key="s.id" class="part-row clickable" @click="open(s,'suppliers')"><div><b>{{s.name}}</b><p>{{projects.find(p=>p.id===s.projectId)?.name}} · {{s.contact}} · {{s.mobile}}</p></div><strong>{{s.rating}} 分</strong></article></template></section>
  <div v-if="selected" class="drawer-mask" @click.self="selected=null"><aside class="equipment-drawer"><button class="drawer-close" @click="selected=null">×</button><small>WAREHOUSE DETAIL</small><h2>{{selected.part?.name||selected.name}}</h2><p>{{selected.part?.partNo||selected.partNo||selected.contact}}</p><dl><div><dt>所属项目</dt><dd>{{projects.find(p=>p.id===selected.projectId)?.name||'公共配件目录'}}</dd></div><div><dt>记录类型</dt><dd>{{kind}}</dd></div><div v-if="kind==='inventory'"><dt>数量 / 库位</dt><dd>{{selected.quantity}} / {{selected.location}}</dd></div></dl><button class="danger-action" @click="$emit('delete',{type:kind,id:selected.id});selected=null">删除此{{kind==='inventory'?'库存记录':kind==='parts'?'配件档案':'供应商'}}</button></aside></div>
</template>
