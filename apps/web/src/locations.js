const regionCodes={
  '亚洲':'AF AM AZ BH BD BT BN KH CN CY GE IN ID IR IQ IL JP JO KZ KW KG LA LB MY MV MN MM NP KP KR OM PK PS PH QA SA SG LK SY TW TJ TH TL TR TM AE UZ VN YE HK MO',
  '欧洲':'AL AD AT BY BE BA BG HR CZ DK EE FI FR DE GR HU IS IE IT LV LI LT LU MT MD MC ME NL MK NO PL PT RO RU SM RS SK SI ES SE CH UA GB VA XK',
  '非洲':'DZ AO BJ BW BF BI CV CM CF TD KM CG CD CI DJ EG GQ ER SZ ET GA GM GH GN GW KE LS LR LY MG MW ML MR MU MA MZ NA NE NG RW ST SN SC SL SO ZA SS SD TZ TG TN UG ZM ZW EH',
  '北美洲':'AG BS BB BZ CA CR CU DM DO SV GD GT HT HN JM MX NI PA KN LC VC US TT',
  '南美洲':'AR BO BR CL CO EC GY PY PE SR UY VE GF FK',
  '大洋洲':'AU FJ KI MH FM NR NZ PW PG WS SB TO TV VU AS CK GU MP NC NU PF PN TK WF',
  '其他地区':'AQ BV IO CX CC HM NF SH GS UM'
}
const display=new Intl.DisplayNames(['zh-CN'],{type:'region'})
const preferredNames={CN:'中国大陆',TW:'中国台湾',MO:'中国澳门',HK:'中国香港'}
export const regions=Object.keys(regionCodes)
export const countriesByRegion=Object.fromEntries(Object.entries(regionCodes).map(([region,codes])=>[region,codes.split(' ').map(code=>({code,name:preferredNames[code]||display.of(code)||code})).sort((a,b)=>a.name.localeCompare(b.name,'zh-CN'))]))
export const countryCodeByName=new Map(Object.values(countriesByRegion).flat().map(x=>[x.name,x.code]))
export const commonCities={AE:['阿布扎比','迪拜','沙迦','阿治曼','富查伊拉','拉斯海马','乌姆盖万'],CN:['北京','上海','广州','深圳','天津','重庆','香港','澳门','南京','杭州','武汉','成都','西安','青岛'],SA:['利雅得','吉达','达曼','麦加','麦地那','朱拜勒'],QA:['多哈','赖扬','沃克拉'],OM:['马斯喀特','塞拉莱','苏哈尔'],KW:['科威特城','艾哈迈迪'],BH:['麦纳麦','穆哈拉格'],SG:['新加坡'],MY:['吉隆坡','新山','槟城','古晋'],ID:['雅加达','泗水','万隆'],VN:['河内','胡志明市','岘港'],TH:['曼谷','清迈','罗勇'],PH:['马尼拉','宿务','达沃'],PK:['伊斯兰堡','卡拉奇','拉合尔'],EG:['开罗','亚历山大','苏伊士'],KE:['内罗毕','蒙巴萨'],TZ:['达累斯萨拉姆','多多马'],NG:['阿布贾','拉各斯'],ZA:['约翰内斯堡','开普敦','德班'],AU:['悉尼','墨尔本','布里斯班','珀斯'],GB:['伦敦','曼彻斯特','伯明翰'],US:['纽约','洛杉矶','休斯敦','芝加哥','旧金山'],CA:['多伦多','温哥华','蒙特利尔'],BR:['圣保罗','里约热内卢','巴西利亚']}
