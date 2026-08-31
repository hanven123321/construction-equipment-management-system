import SwiftUI

struct Choice: Decodable, Identifiable { let id: String; let name: String; let projectId: String? }
struct BusinessItem: Decodable, Identifiable {
    let id: String; let projectId: String; let title: String; let subtitle: String
    let status: String; let detail: [String]; let actions: [String]
    let scanCode: String?
}
struct BusinessModule: Decodable, Identifiable {
    let id: String; let title: String; let icon: String; let items: [BusinessItem]; let canCreate: Bool
}
struct Workspace: Decodable {
    let modules: [BusinessModule]; let projects: [Choice]; let equipment: [Equipment]
    let zones: [Choice]; let scopeLabel: String; let updatedAt: String
    let mapDevices: [MapDevice]; let mapFences: [MapFence]
}
let roleNames = ["SUPER_ADMIN":"超级管理员","COMPANY_ADMIN":"公司管理员","PROJECT_ADMIN":"项目管理员","WAREHOUSE_MANAGER":"物资管理员","MAINTAINER":"维保管理员","DISPATCHER":"调度管理员","EQUIPMENT_MANAGER":"设备管理员","OPERATOR":"操作手","READ_ONLY":"只读人员","COMPANY_OPERATOR":"公司操作员"]
let statusNames = ["pending":"待审批 / 待处理","active":"进行中 / 已启用","disabled":"已停用","rejected":"已驳回","approved":"已批准","completed":"已完成","working":"工作中","idle":"闲置","fault":"故障","exited":"已退场","dispatching":"调度中","low_stock":"库存预警","normal":"正常"]
let actionNames = ["maintenance.create":"新增维保计划","maintenance.complete":"完成维保并录入记录","inventory.in":"配件入库","inventory.out":"配件出库","stocktake.create":"扫码盘点","stocktake.approve":"批准盘点调整","stocktake.reject":"驳回盘点","supplier.create":"新增供应商","supplier.edit":"编辑供应商","supplier.disable":"停用 / 启用供应商","dispatch.create":"新建调度计划","dispatch.approve":"批准调度","dispatch.reject":"驳回调度","dispatch.start":"开始执行","dispatch.complete":"完成调度","purchase.create":"提交采购申请","purchase.approve":"批准采购","purchase.reject":"驳回采购","project.create":"创建项目","project.edit":"编辑项目资料","user.create":"新增人员","user.approve":"通过注册审批","user.reject":"驳回注册申请","user.enable":"启用账号","user.disable":"停用账号"]
let brand = Color(red:0.04,green:0.48,blue:0.51)
let ccccBlue = Color(red:0.0,green:0.36,blue:0.68)
let ccccBackground = LinearGradient(colors:[ccccBlue.opacity(0.26),Color(red:0.87,green:0.94,blue:0.98),.white],startPoint:.topLeading,endPoint:.bottomTrailing)
func L(_ key:String)->String { guard UserDefaults.standard.string(forKey:"appLanguage")=="en",let path=Bundle.main.path(forResource:"en",ofType:"lproj"),let bundle=Bundle(path:path) else{return key};return bundle.localizedString(forKey:key,value:key,table:nil) }
func D(_ value:String)->String { guard UserDefaults.standard.string(forKey:"appLanguage")=="en" else{return value};let pairs=["出租单位：":"Lessor: ","白班司机：":"Day operator: ","夜班司机：":"Night operator: ","负责人：":"Manager: ","地址：":"Address: ","计划日期：":"Due: ","库存：":"Stock: ","可用：":"Available: ","安全库存：":"Safety stock: ","预估金额：":"Estimated amount: ","评级：":"Rating: ","供应范围：":"Categories: ","开始：":"Start: ","结束：":"End: ","原因：":"Reason: ","对象：":"Target: ","编号：":"ID: "];for (a,b) in pairs where value.hasPrefix(a){return value.replacingOccurrences(of:a,with:b)};return value }

struct RootView: View {
    @EnvironmentObject var session: Session
    var body: some View {
        Group {
            if session.user != nil { PortalView() } else { SignInView() }
        }.tint(brand)
    }
}
struct SignInView: View {
    @EnvironmentObject var session: Session
    @State private var identifier = ""
    @State private var password = ""
    @AppStorage("appLanguage") private var language="zh-Hans"
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:24) {
                    Picker("Language / 语言",selection:$language){Text("中文").tag("zh-Hans");Text("English").tag("en")}.pickerStyle(.segmented)
                    HStack {
                        Image("BrandMark").resizable().scaledToFit().frame(width:72,height:72).clipShape(RoundedRectangle(cornerRadius:18))
                        VStack(alignment:.leading,spacing:6) {
                            Text("工建设备").font(.largeTitle.bold())
                            Text("现场协同 · 设备管理").foregroundStyle(.secondary)
                        }
                    }.padding(.top,24)
                    Text("连接项目，开始今天的工作").font(.title2.bold())
                    VStack(alignment:.leading,spacing:16) {
                        Label("服务器",systemImage:"network").font(.headline)
                        TextField("http://电脑名称.local:3100",text:$session.address)
                            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                            .textFieldStyle(.roundedBorder)
                        Text("手机与电脑连接同一可信 Wi-Fi。HTTP 仅用于局域网试用。").font(.footnote).foregroundStyle(.secondary)
                    }.padding(20).background(.background,in:RoundedRectangle(cornerRadius:20))
                    VStack(alignment:.leading,spacing:16) {
                        Label("账号登录",systemImage:"person.crop.circle").font(.headline)
                        TextField("邮箱或手机号",text:$identifier).textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled().textFieldStyle(.roundedBorder)
                        SecureField("密码",text:$password).textContentType(.password).textFieldStyle(.roundedBorder)
                        Text("登录后按账号的已审批角色显示对应工作台，无需手动选择权限。").font(.footnote).foregroundStyle(.secondary)
                        Button { Task { await session.login(identifier:identifier,password:password);if session.user != nil { password="" } } } label: {
                            HStack { Spacer();if session.busy { ProgressView().tint(.white) };Text(session.busy ? "连接中…":"进入工作台");Spacer() }.padding(.vertical,8)
                        }.buttonStyle(.borderedProminent).disabled(session.busy||identifier.isEmpty||password.isEmpty)
                    }.padding(20).background(.background,in:RoundedRectangle(cornerRadius:20))
                    if !session.message.isEmpty { Label(session.message,systemImage:"exclamationmark.triangle").foregroundStyle(.red) }
                    Text("使用电脑端同一账号。首次使用请由管理员创建账号，或在网页申请注册并等待审批。").font(.footnote).foregroundStyle(.secondary)
                }.padding(24)
            }.background(ccccBackground.ignoresSafeArea()).navigationBarHidden(true)
        }
    }
}
struct PortalView: View {
    @EnvironmentObject var session: Session
    var body: some View {
        TabView {
            NavigationStack { DashboardView() }.tabItem { Label("工作台",systemImage:"square.grid.2x2.fill") }
            NavigationStack { ModuleDirectory() }.tabItem { Label("业务",systemImage:"tray.full.fill") }
            NavigationStack { AccountView() }.tabItem { Label("我的",systemImage:"person.crop.circle.fill") }
        }
    }
}
struct ProjectFilter: View {
    @EnvironmentObject var session: Session
    var body: some View {
        Picker("项目范围",selection:$session.projectId) {
            Text("全部授权项目").tag("")
            ForEach(session.workspace?.projects ?? []) { Text($0.name).tag($0.id) }
        }.onChange(of:session.projectId) { _,_ in Task { await session.reload() } }
    }
}
struct DashboardView: View {
    @EnvironmentObject var session: Session
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:22) {
                VStack(alignment:.leading,spacing:12) {
                    Text(L(roleNames[session.user?.role ?? ""] ?? "工作台")).font(.caption.bold()).foregroundStyle(.white.opacity(0.8))
                    Text("你好，\(session.user?.displayName ?? "")").font(.title2.bold())
                    Text("按职责处理事务，让现场记录及时归档。").font(.subheadline)
                    Label(session.workspace?.scopeLabel ?? "正在读取授权范围",systemImage:"checkmark.shield")
                        .font(.caption).padding(8).background(.white.opacity(0.12),in:Capsule())
                }.frame(maxWidth:.infinity,alignment:.leading).padding(24)
                    .foregroundStyle(.white).background(LinearGradient(colors:[Color(red:0.03,green:0.14,blue:0.24),brand],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:24))
                ProjectFilter()
                if !session.message.isEmpty { ErrorPanel() }
                Text("常用业务").font(.title3.bold())
                LazyVGrid(columns:[GridItem(.adaptive(minimum:145),spacing:14)],spacing:14) {
                    ForEach(session.workspace?.modules ?? []) { module in
                        NavigationLink { if module.id=="map" { MobileMapView() } else { ModuleView(moduleId:module.id) } } label: {
                            VStack(alignment:.leading,spacing:12) {
                                Image(systemName:module.icon).font(.title2).foregroundStyle(brand)
                                Text(L(module.title)).font(.headline).foregroundStyle(.primary)
                                Text("\(module.items.count) 条记录").font(.caption).foregroundStyle(.secondary)
                            }.frame(maxWidth:.infinity,minHeight:105,alignment:.leading).padding(18)
                                .background(.background,in:RoundedRectangle(cornerRadius:20))
                        }.buttonStyle(.plain)
                    }
                }
                Text("待办提醒").font(.title3.bold())
                let pending = session.workspace?.modules.filter { $0.items.contains { ["pending","low_stock"].contains($0.status) } } ?? []
                if pending.isEmpty { Label("当前范围内暂无待办",systemImage:"checkmark.circle").foregroundStyle(.secondary) }
                ForEach(pending) { module in
                    NavigationLink { if module.id=="map" { MobileMapView() } else { ModuleView(moduleId:module.id) } } label: {
                        HStack { Image(systemName:module.icon).foregroundStyle(.orange);Text(L(module.title));Spacer();Text("\(module.items.filter { ["pending","low_stock"].contains($0.status) }.count)");Image(systemName:"chevron.right") }.padding().background(.background,in:RoundedRectangle(cornerRadius:16))
                    }.buttonStyle(.plain)
                }
            }.padding(20)
        }.background(ccccBackground.ignoresSafeArea()).navigationTitle("工作台")
            .refreshable { await session.reload() }
            .toolbar { Button { Task { await session.reload() } } label: { Image(systemName:"arrow.clockwise") }.accessibilityLabel("刷新数据") }
    }
}
struct ErrorPanel: View {
    @EnvironmentObject var session: Session
    var body: some View { VStack(alignment:.leading) { Label(session.message,systemImage:"wifi.exclamationmark").foregroundStyle(.red);Button("重新加载") { Task { await session.reload() } } } }
}
struct ModuleDirectory: View {
    @EnvironmentObject var session: Session
    var body: some View {
        List {
            ProjectFilter()
            if !session.message.isEmpty { ErrorPanel() }
            ForEach(session.workspace?.modules ?? []) { module in NavigationLink { if module.id=="map" { MobileMapView() } else { ModuleView(moduleId:module.id) } } label: { Label(L(module.title),systemImage:module.icon) } }
        }.scrollContentBackground(.hidden).background(ccccBackground.ignoresSafeArea()).navigationTitle("业务中心").refreshable { await session.reload() }
    }
}
struct ModuleView: View {
    @EnvironmentObject var session: Session
    let moduleId: String
    @State private var search = ""
    @State private var pendingOnly = false
    @State private var creating = false
    var module: BusinessModule? { session.workspace?.modules.first { $0.id==moduleId } }
    var rows: [BusinessItem] { (module?.items ?? []).filter { (!pendingOnly || ["pending","low_stock"].contains($0.status)) && (search.isEmpty || "\($0.title) \($0.subtitle)".localizedCaseInsensitiveContains(search)) } }
    var createAction: String { ["projects":"project.create","users":"user.create","maintenance":"maintenance.create","purchases":"purchase.create","dispatch":"dispatch.create","inventory":"inventory.create","stocktakes":"stocktake.create","suppliers":"supplier.create"][moduleId] ?? "" }
    var body: some View {
        List {
            if !session.message.isEmpty { ErrorPanel() }
            Toggle("仅显示待处理 / 预警",isOn:$pendingOnly)
            if rows.isEmpty { ContentUnavailableView("暂无匹配记录",systemImage:"tray",description:Text("可下拉刷新，或调整搜索与筛选条件。")) }
            ForEach(rows) { item in
                NavigationLink {
                    if moduleId=="equipment",let e=session.equipment.first(where:{$0.id==item.id}) { CollectionView(equipment:e) }
                    else { BusinessDetail(moduleId:moduleId,itemId:item.id) }
                } label: {
                    VStack(alignment:.leading,spacing:7) {
                        Text(item.title).font(.headline)
                        if !item.subtitle.isEmpty { Text(item.subtitle).font(.subheadline).foregroundStyle(.secondary) }
                        if !item.status.isEmpty { Text(L(statusNames[item.status] ?? item.status)).font(.caption.bold()).foregroundStyle(["fault","low_stock"].contains(item.status) ? .orange:brand) }
                    }.padding(.vertical,7)
                }
            }
        }.scrollContentBackground(.hidden).background(ccccBackground.ignoresSafeArea()).navigationTitle(L(module?.title ?? "业务")).searchable(text:$search,prompt:"搜索名称或编号")
            .refreshable { await session.reload() }
            .toolbar { if module?.canCreate == true { Button("新增",systemImage:"plus") { creating=true } } }
            .sheet(isPresented:$creating) { ActionForm(action:createAction,item:nil) }
    }
}
struct BusinessDetail: View {
    @EnvironmentObject var session: Session
    let moduleId: String; let itemId: String
    @State private var selected: String?
    @State private var confirmDelete=false
    var item: BusinessItem? { session.workspace?.modules.first { $0.id==moduleId }?.items.first { $0.id==itemId } }
    var deletePath:String? { guard let item else{return nil};switch moduleId {case "users":return "/api/admin/users/\(item.id)";case "maintenance":return "/api/maintenance/\(item.status == "completed" ? "records":"plans")/\(item.id)";case "inventory":return "/api/inventory/\(item.id)";case "suppliers":return "/api/suppliers/\(item.id)";case "dispatch":return "/api/dispatch/\(item.id)";default:return nil} }
    var canDelete:Bool { let role=session.user?.role ?? "";switch moduleId {case "users":return ["SUPER_ADMIN","COMPANY_ADMIN","PROJECT_ADMIN"].contains(role);case "maintenance":return ["SUPER_ADMIN","PROJECT_ADMIN","MAINTAINER"].contains(role);case "inventory","suppliers":return ["SUPER_ADMIN","PROJECT_ADMIN","WAREHOUSE_MANAGER"].contains(role);case "dispatch":return ["SUPER_ADMIN","PROJECT_ADMIN","DISPATCHER"].contains(role);default:return false} }
    var body: some View {
        List {
            if let item {
                Section { Text(item.title).font(.title2.bold());Text(item.subtitle);Text(L(statusNames[item.status] ?? item.status)).foregroundStyle(brand) }
                Section("详细信息") { ForEach(Array(item.detail.enumerated()),id:\.offset) { _,line in Text(D(line)) } }
                if !item.actions.isEmpty {
                    Section("可执行操作") {
                        ForEach(item.actions,id:\.self) { a in Button(L(actionNames[a] ?? a)) { selected=a } }
                    }
                } else { Text("当前角色或状态下无可执行操作").foregroundStyle(.secondary) }
                if canDelete,deletePath != nil { Section { Button("删除错误记录",role:.destructive) { confirmDelete=true } } }
            } else { ContentUnavailableView("记录已更新",systemImage:"arrow.clockwise",description:Text("返回列表查看最新数据。")) }
        }.scrollContentBackground(.hidden).background(ccccBackground.ignoresSafeArea()).navigationTitle("业务详情").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented:Binding(get:{selected != nil},set:{if !$0 { selected=nil }})) { if let selected { ActionForm(action:selected,item:item) } }
            .confirmationDialog("确认删除？关键业务历史有关联时系统会拒绝删除。",isPresented:$confirmDelete,titleVisibility:.visible) { Button("确认删除",role:.destructive) { if let path=deletePath { Task { do { try await session.deleteRecord(path) } catch { session.message=error.localizedDescription } } } } }
    }
}
struct AccountView: View {
    @EnvironmentObject var session: Session
    @State private var confirm = false
    @AppStorage("appLanguage") private var language="zh-Hans"
    var body: some View {
        List {
            Section("Language / 语言") { Picker("Language / 语言",selection:$language){Text("中文").tag("zh-Hans");Text("English").tag("en")}.pickerStyle(.segmented) }
            Section { Label(session.user?.displayName ?? "",systemImage:"person.crop.circle.fill").font(.title2);Text(L(roleNames[session.user?.role ?? ""] ?? ""));Text("权限由管理员分配，不能自行切换角色。").font(.footnote).foregroundStyle(.secondary) }
            Section("连接信息") { Text(session.address).textSelection(.enabled);Text("数据保存到电脑服务器。请保持电脑运行，勿使用公共 Wi-Fi。");Button("检查连接并刷新") { Task { await session.reload() } };if !session.message.isEmpty { ErrorPanel() } }
            Section("使用说明") { Text("在工作台选择业务 → 打开记录 → 执行操作。下拉刷新可获取最新状态。");Text("网络中断时，已确认提交的数据会进入离线队列；尚未点击提交的表单不会保存。").font(.footnote).foregroundStyle(.secondary) }
            Section("通知与离线") { Button("申请通知权限") { LocalNotice.request() };LabeledContent("待补传数据",value:"\(OfflineQueue.shared.count)");Text("联网登录时自动补传。远程推送还需在正式部署时配置 APNs 密钥和公网 HTTPS 服务。").font(.footnote).foregroundStyle(.secondary) }
            Section { Button("退出登录",role:.destructive) { confirm=true } }
        }.scrollContentBackground(.hidden).background(ccccBackground.ignoresSafeArea()).navigationTitle("我的").confirmationDialog("确认退出登录？未提交表单不会保存。",isPresented:$confirm,titleVisibility:.visible) { Button("退出登录",role:.destructive) { session.logout() } }
    }
}

struct ActionForm: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) var dismiss
    let action: String; let item: BusinessItem?
    @State private var project = ""
    @State private var equipment = ""
    @State private var zone = ""
    @State private var name = ""
    @State private var code = ""
    @State private var manager = ""
    @State private var address = ""
    @State private var content = ""
    @State private var quantity = ""
    @State private var unit = "件"
    @State private var safetyStock = "0"
    @State private var location = ""
    @State private var cost = "0"
    @State private var downtime = "0"
    @State private var identifier = ""
    @State private var password = ""
    @State private var role = "EQUIPMENT_MANAGER"
    @State private var contact = ""
    @State private var mobile = ""
    @State private var categories = ""
    @State private var rating = "5"
    @State private var scanning = false
    @State private var scannedInventory = ""
    @State private var day = Date()
    @State private var start = Date()
    @State private var end = Date().addingTimeInterval(3600)
    @State private var busy = false
    @State private var error = ""
    @State private var success = false
    @State private var previousBody: Data?
    @State private var requestId = UUID().uuidString
    var creates: Bool { action.hasSuffix(".create") }
    var needsEquipment: Bool { ["maintenance.create","dispatch.create"].contains(action) }
    var roles: [String] { ["EQUIPMENT_MANAGER","MAINTAINER","WAREHOUSE_MANAGER","DISPATCHER","OPERATOR","READ_ONLY"] + (session.user?.role == "PROJECT_ADMIN" ? []:["PROJECT_ADMIN","COMPANY_ADMIN","COMPANY_OPERATOR"]) }
    var body: some View {
        NavigationStack {
            Form {
                if let item { Section("当前记录") { Text(item.title);Text(item.subtitle).font(.footnote).foregroundStyle(.secondary) } }
                if creates && action != "project.create" {
                    Section("项目") { Picker("所属项目",selection:$project) { Text("请选择").tag("");ForEach((session.workspace?.projects ?? []).filter { session.projectId.isEmpty || $0.id==session.projectId }) { Text($0.name).tag($0.id) } } }
                }
                if needsEquipment {
                    Section("设备") { Picker("选择设备",selection:$equipment) { Text("请选择").tag("");ForEach(session.equipment.filter { $0.projectId==project }) { Text("\($0.title) · \($0.equipNo)").tag($0.id) } } }
                }
                if action=="maintenance.create" { Section("维保计划") { TextField("计划名称",text:$name);DatePicker("到期日期",selection:$day,displayedComponents:.date) } }
                if action=="maintenance.complete" { Section("维保记录") { TextField("维保内容",text:$content,axis:.vertical);DatePicker("完成日期",selection:$day,displayedComponents:.date);TextField("费用",text:$cost).keyboardType(.decimalPad);TextField("停机小时",text:$downtime).keyboardType(.decimalPad) } }
                if action=="inventory.create" { Section("新配件与库位") { TextField("配件名称",text:$name);TextField("唯一配件编号",text:$code);TextField("计量单位",text:$unit);TextField("库位",text:$location);TextField("安全库存",text:$safetyStock).keyboardType(.decimalPad) } }
                if action.hasPrefix("inventory.") { Section("出入库") { TextField("数量",text:$quantity).keyboardType(.decimalPad);Text("出入库数量必须大于零，初始建档可为零。出库不能超过可用库存。").font(.footnote).foregroundStyle(.secondary) } }
                if action=="stocktake.create" {
                    Section("扫码确认配件") {
                        Button(scannedInventory.isEmpty ? "扫描条码 / 二维码":"已匹配：\(inventoryName(scannedInventory))",systemImage:"barcode.viewfinder") { scanning=true }
                        TextField("实盘数量",text:$quantity).keyboardType(.decimalPad)
                        Text("扫码仅用于匹配库存记录。盘点差异提交后必须由管理员审批，审批通过才调整账面库存。").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if action.hasPrefix("supplier.") && action != "supplier.disable" { Section("供应商资料") { TextField("供应商名称",text:$name);TextField("联系人",text:$contact);TextField("联系电话",text:$mobile).keyboardType(.phonePad);TextField("地址",text:$address);TextField("供应范围（逗号分隔）",text:$categories);TextField("评级 0—5",text:$rating).keyboardType(.decimalPad) } }
                if action=="dispatch.create" {
                    Section("调度安排") {
                        Picker("目标工区",selection:$zone) { Text("请选择").tag("");ForEach((session.workspace?.zones ?? []).filter { $0.projectId==project }) { Text($0.name).tag($0.id) } }
                        DatePicker("开始",selection:$start);DatePicker("结束",selection:$end)
                        TextField("调度原因",text:$content,axis:.vertical)
                        Text("需管理员批准后执行。设备时间冲突会阻止提交。").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if action=="purchase.create" { Section("采购内容") { TextField("配件名称 / 规格",text:$name);TextField("数量",text:$quantity).keyboardType(.decimalPad);TextField("预估金额",text:$cost).keyboardType(.decimalPad) } }
                if action.hasPrefix("project.") { Section("项目资料") { TextField("项目名称",text:$name);if creates { TextField("项目编号",text:$code) };TextField("负责人",text:$manager);TextField("项目地址",text:$address) } }
                if action=="user.create" {
                    Section("新人员") {
                        TextField("姓名",text:$name);TextField("邮箱或手机号",text:$identifier).textInputAutocapitalization(.never).autocorrectionDisabled()
                        SecureField("初始密码（至少10位）",text:$password)
                        Picker("分配角色",selection:$role) { ForEach(roles,id:\.self) { Text(L(roleNames[$0] ?? $0)).tag($0) } }
                        Text("此操作直接创建已启用账号，公司级角色可访问本公司全部项目。").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section { Text("确认后将保存到电脑服务器，并记录操作日志。").font(.footnote);if !error.isEmpty { Text(error).foregroundStyle(.red) };Button { Task { await submit() } } label: { HStack { if busy { ProgressView() };Text(busy ? "正在保存…":"确认提交") } }.disabled(busy) }
            }.navigationTitle(L(action=="inventory.create" ? "新增配件库存":actionNames[action] ?? "处理事务")).navigationBarTitleDisplayMode(.inline)
                .disabled(busy).interactiveDismissDisabled(busy)
                .toolbar { ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() }.disabled(busy) } }
                .onAppear {
                    project=item?.projectId ?? session.projectId
                    if let item,action=="project.edit" { name=item.title;manager=item.detail.first?.replacingOccurrences(of:"负责人：",with:"") ?? "";address=item.detail.last?.replacingOccurrences(of:"地址：",with:"") ?? "" }
                    if let item,action=="supplier.edit" { name=item.title;let contactParts=item.subtitle.components(separatedBy:" · ");contact=contactParts.first ?? "";mobile=contactParts.count>1 ? contactParts[1]:"";address=item.detail.first?.replacingOccurrences(of:"地址：",with:"") ?? "";rating=item.detail.dropFirst().first?.replacingOccurrences(of:"评级：",with:"") ?? "0";categories=item.detail.last?.replacingOccurrences(of:"供应范围：",with:"") ?? "" }
                }
                .onChange(of:project) { _,_ in equipment="";zone="" }
                .alert("操作已保存",isPresented:$success) { Button("完成") { dismiss() } } message: { Text("服务器已确认。若列表刷新失败，可返回后重新加载。") }
                .sheet(isPresented:$scanning) { ScannerView { code in match(code);scanning=false } }
        }
    }
    func submit() async {
        busy=true;defer { busy=false }
        do {
            var data: [String:Any] = [:]
            if let item { data["id"]=item.id }
            if creates && action != "project.create" { guard !project.isEmpty else { throw APIError(message:"请选择项目") };data["projectId"]=project }
            if needsEquipment { guard !equipment.isEmpty else { throw APIError(message:"请选择设备") };data["equipmentId"]=equipment }
            let f=DateFormatter();f.locale=Locale(identifier:"en_US_POSIX");f.dateFormat="yyyy-MM-dd"
            if action=="maintenance.create" { data["name"]=name;data["date"]=f.string(from:day) }
            if action=="maintenance.complete" { data["content"]=content;data["date"]=f.string(from:day);data["cost"]=try number(cost);data["downtime"]=try number(downtime) }
            if action.hasPrefix("inventory.") { data["quantity"]=try number(quantity) }
            if action=="inventory.create" { data["name"]=name;data["code"]=code;data["unit"]=unit;data["location"]=location;data["safetyStock"]=try number(safetyStock) }
            if action=="stocktake.create" { guard !scannedInventory.isEmpty else { throw APIError(message:"请先扫码匹配库存") };data["inventoryId"]=scannedInventory;data["actual"]=try number(quantity) }
            if action.hasPrefix("supplier.") && action != "supplier.disable" { data["name"]=name;data["contact"]=contact;data["mobile"]=mobile;data["address"]=address;data["categories"]=categories;data["rating"]=try number(rating) }
            if action=="dispatch.create" { data["zoneId"]=zone;data["start"]=ISO8601DateFormatter().string(from:start);data["end"]=ISO8601DateFormatter().string(from:end);data["reason"]=content }
            if action=="purchase.create" { data["name"]=name;data["quantity"]=try number(quantity);data["cost"]=try number(cost) }
            if action.hasPrefix("project.") { data["name"]=name;data["code"]=code;data["manager"]=manager;data["address"]=address }
            if action=="user.create" { data["name"]=name;data["identifier"]=identifier;data["password"]=password;data["role"]=role }
            let canonical=try JSONSerialization.data(withJSONObject:data,options:.sortedKeys)
            if previousBody != canonical { requestId=UUID().uuidString;previousBody=canonical }
            let body=try JSONSerialization.data(withJSONObject:["action":action,"requestId":requestId,"data":data],options:.sortedKeys)
            _ = try await session.request("/api/mobile/actions",method:"POST",body:body)
            password="";previousBody=nil;await session.reload();success=true
        } catch {
            if isOffline(error) && action != "user.create" {
                do { try OfflineQueue.shared.add(userId:session.user?.id ?? "",server:session.address,path:"/api/mobile/actions",method:"POST",body:try JSONSerialization.data(withJSONObject:["action":action,"requestId":requestId,"data":try JSONSerialization.jsonObject(with:previousBody ?? Data("{}".utf8))]),mime:"application/json",headers:[:]);self.error="";success=true }
                catch { self.error="离线保存失败：\(error.localizedDescription)" }
            } else { self.error=error.localizedDescription }
        }
    }
    func number(_ value:String) throws -> Double { guard let n=Double(value.replacingOccurrences(of:",",with:".")),n.isFinite,n>=0 else { throw APIError(message:"请输入有效非负数值") };return n }
    func inventoryName(_ id:String)->String { session.workspace?.modules.first{$0.id=="inventory"}?.items.first{$0.id==id}?.title ?? "库存" }
    func match(_ code:String) { if let row=session.workspace?.modules.first(where:{$0.id=="inventory"})?.items.first(where:{$0.scanCode==code}) { scannedInventory=row.id;project=row.projectId;error="" } else { error="未找到条码 \(code) 对应的库存" } }
}
