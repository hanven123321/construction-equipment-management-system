import SwiftUI
import UIKit

struct Equipment: Decodable, Identifiable {
    let id: String
    let equipNo: String
    let equipmentName: String?
    let model: String?
    let plateNo: String?
    let projectId: String
    let lessorName: String?
    let dayOperatorName: String?
    let nightOperatorName: String?
    let status: String?
    var title: String { equipmentName ?? model ?? equipNo }
}
struct EquipmentList: Decodable { let items: [Equipment] }
struct Account: Decodable {
    let id: String
    let displayName: String
    let role: String
}
struct LoginResult: Decodable { let token: String; let user: Account }
struct Collection: Codable {
    var requestId = UUID().uuidString
    var date: String
    var shift: String
    var hours: Double
    var fuel: Double
    var workLocation: String
}
struct APIError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

@MainActor final class Session: ObservableObject {
    @Published var address = UserDefaults.standard.string(forKey: "serverAddress") ?? ""
    @Published var user: Account?
    @Published var equipment: [Equipment] = []
    @Published var message = ""
    @Published var busy = false
    @Published var workspace: Workspace?
    @Published var projectId = ""
    private var token = ""
    private var refreshId = UUID()
    var canCollect: Bool { ["SUPER_ADMIN","COMPANY_ADMIN","PROJECT_ADMIN","EQUIPMENT_MANAGER","OPERATOR"].contains(user?.role ?? "") }
    var canUpload: Bool { ["SUPER_ADMIN","PROJECT_ADMIN","EQUIPMENT_MANAGER","OPERATOR"].contains(user?.role ?? "") }

    func baseURL() throws -> URL {
        let text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text), let host = url.host, url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil, url.path == "" || url.path == "/" else {
            throw APIError(message: "填写电脑地址，例如 http://电脑名称.local:3100")
        }
        let octets = host.split(separator: ".").compactMap { Int($0) }
        let ipv4 = octets.count == 4 && octets.allSatisfy { (0...255).contains($0) }
        let privateIP = ipv4 && (octets[0] == 10 || (octets[0] == 192 && octets[1] == 168) || (octets[0] == 172 && (16...31).contains(octets[1])))
        guard url.scheme == "https" || (url.scheme == "http" && (privateIP || host.hasSuffix(".local"))) else {
            throw APIError(message: "HTTP 仅允许局域网 IP 或 .local 地址；手机不能填写 localhost。")
        }
        return url
    }
    func request(_ path: String, method: String = "GET", body: Data? = nil, mime: String = "application/json", headers:[String:String]=[:]) async throws -> Data {
        let base = try baseURL()
        guard let url = URL(string: path, relativeTo: base) else { throw APIError(message:"地址无效") }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.timeoutInterval = 20
        request.setValue(mime, forHTTPHeaderField:"Content-Type")
        if !token.isEmpty { request.setValue("Bearer \(token)", forHTTPHeaderField:"Authorization") }
        if mime == "image/jpeg" { request.setValue("capture.jpg", forHTTPHeaderField:"X-File-Name") }
        for (key,value) in headers { request.setValue(value,forHTTPHeaderField:key) }
        let (data, response) = try await URLSession.shared.data(for:request)
        guard let http = response as? HTTPURLResponse else { throw APIError(message:"服务器响应无效") }
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 401 { logout() }
            let object = (try? JSONSerialization.jsonObject(with:data)) as? [String:Any]
            throw APIError(message:object?["message"] as? String ?? "请求失败（\(http.statusCode)）")
        }
        return data
    }
    func login(identifier: String, password: String) async {
        busy = true; defer { busy = false }
        do {
            let data = try await request("/api/auth/login",method:"POST",body:JSONSerialization.data(withJSONObject:["identifier":identifier,"password":password]))
            let result = try JSONDecoder().decode(LoginResult.self,from:data)
            token = result.token; user = result.user
            UserDefaults.standard.set(address,forKey:"serverAddress")
            message = ""
            if let push=UserDefaults.standard.string(forKey:"apnsToken"),let body=try? JSONSerialization.data(withJSONObject:["token":push]) { _ = try? await request("/api/mobile/push-token",method:"POST",body:body) }
            let restored = await OfflineQueue.shared.sync(session:self,userId:result.user.id)
            if restored > 0 { LocalNotice.show(title:"离线数据已同步",body:"已成功补传 \(restored) 项现场数据。") }
            await reload()
        } catch { message = error.localizedDescription }
    }
    func reload() async {
        let id = UUID(); refreshId = id
        do {
            let data = try await request("/api/mobile/workspace?projectId=\(projectId.addingPercentEncoding(withAllowedCharacters:.urlQueryAllowed) ?? "")")
            let value = try JSONDecoder().decode(Workspace.self,from:data)
            guard user != nil, refreshId == id else { return }
            workspace = value; equipment = value.equipment; message = ""
        } catch { if refreshId == id { workspace = nil; equipment = []; message = error.localizedDescription } }
    }
    func deleteRecord(_ path:String) async throws { _ = try await request(path,method:"DELETE");await reload() }
    func logout() { refreshId = UUID(); token = ""; user = nil; equipment = []; workspace = nil; projectId = ""; message = "" }
}

final class AppDelegate:NSObject,UIApplicationDelegate {
    func application(_ application:UIApplication,didFinishLaunchingWithOptions launchOptions:[UIApplication.LaunchOptionsKey:Any]?=nil)->Bool { LocalNotice.request();application.registerForRemoteNotifications();return true }
    func application(_ application:UIApplication,didRegisterForRemoteNotificationsWithDeviceToken deviceToken:Data){UserDefaults.standard.set(deviceToken.map{String(format:"%02x",$0)}.joined(),forKey:"apnsToken")}
}
@main struct EquipmentCollectorApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var session = Session()
    @AppStorage("appLanguage") private var language="zh-Hans"
    var body: some Scene { WindowGroup { RootView().environmentObject(session).environment(\.locale,Locale(identifier:language)) } }
}
struct LegacyRootView: View {
    @EnvironmentObject var session: Session
    @State private var identifier = ""
    @State private var password = ""
    @State private var search = ""
    var body: some View {
        NavigationStack {
            if let user = session.user {
                List {
                    Section {
                        Label(user.displayName,systemImage:"person.crop.circle")
                        Text("局域网采集 · 数据同步到电脑").font(.caption).foregroundStyle(.secondary)
                    }
                    if !session.message.isEmpty { Text(session.message).foregroundStyle(.red) }
                    Section("设备（\(session.equipment.count)）") {
                        ForEach(session.equipment.filter { search.isEmpty || "\($0.title) \($0.equipNo) \($0.plateNo ?? "")".localizedCaseInsensitiveContains(search) }) { item in
                            NavigationLink {
                                CollectionView(equipment:item)
                            } label: {
                                VStack(alignment:.leading,spacing:5) {
                                    Text(item.title).font(.headline)
                                    Text("\(item.equipNo) · \(item.plateNo ?? "未填车牌")").font(.caption).foregroundStyle(.secondary)
                                }.padding(.vertical,5)
                            }
                        }
                    }
                }
                .navigationTitle("施工现场采集")
                .searchable(text:$search,prompt:"设备名称、编号、车牌")
                .refreshable { await session.reload() }
                .toolbar { Button("退出") { password = ""; session.logout() } }
            } else {
                Form {
                    Section {
                        Label("设备采集",systemImage:"building.2.crop.circle.fill").font(.largeTitle)
                        Text("手机和电脑需连接同一 Wi-Fi").foregroundStyle(.secondary)
                    }
                    Section("连接电脑") {
                        TextField("http://电脑名称.local:3100",text:$session.address).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                        Text("仅在可信局域网试用。HTTP 不加密，请勿使用公共 Wi-Fi。").font(.caption).foregroundStyle(.secondary)
                    }
                    Section("系统账号") {
                        TextField("邮箱或手机号",text:$identifier).textInputAutocapitalization(.never).autocorrectionDisabled().textContentType(.username)
                        SecureField("密码",text:$password).textContentType(.password)
                        Button(session.busy ? "正在连接…" : "登录") {
                            Task { await session.login(identifier:identifier,password:password); if session.user != nil { password = "" } }
                        }.disabled(session.busy || identifier.isEmpty || password.isEmpty)
                    }
                    if !session.message.isEmpty { Text(session.message).foregroundStyle(.red) }
                    Section { Text("账号沿用电脑端系统；新人员请先在网页申请注册并由管理员审批。").font(.footnote) }
                }.navigationTitle("连接管理系统")
            }
        }.tint(.teal)
    }
}
struct CollectionView: View {
    @EnvironmentObject var session: Session
    let equipment: Equipment
    @State private var date = Date()
    @State private var shift = "day"
    @State private var hours = ""
    @State private var fuel = ""
    @State private var location = ""
    @State private var category = "entry"
    @State private var image: UIImage?
    @State private var camera = false
    @State private var gallery = false
    @State private var busy = false
    @State private var message = ""
    @State private var pending: Collection?
    @State private var confirmDelete = false
    @StateObject private var locator = LocationService()
    var dateString: String {
        let f = DateFormatter(); f.locale = Locale(identifier:"en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.string(from:date)
    }
    var body: some View {
        Form {
            Section(equipment.title) {
                LabeledContent("设备编号",value:equipment.equipNo)
                LabeledContent("车牌号",value:equipment.plateNo ?? "未填")
                LabeledContent("设备状态",value:statusNames[equipment.status ?? ""] ?? "未填")
                LabeledContent("出租单位",value:equipment.lessorName ?? "—")
                LabeledContent("白班司机",value:equipment.dayOperatorName ?? "—")
                LabeledContent("夜班司机",value:equipment.nightOperatorName ?? "—")
            }
            if session.canCollect {
                Section("班次日报") {
                    DatePicker("工作日期",selection:$date,displayedComponents:.date)
                    Picker("班次",selection:$shift) { Text("白班").tag("day"); Text("夜班").tag("night") }.pickerStyle(.segmented)
                    TextField("本班累计工时（小时）",text:$hours).keyboardType(.decimalPad)
                    TextField("本班累计油耗（升）",text:$fuel).keyboardType(.decimalPad)
                    TextField("施工位置 / 工区",text:$location)
                    Text("填写本班累计值，不是新增量。同班再次提交会更新本班数据，不修改另一班。历史未分班油耗会单独保留。").font(.caption).foregroundStyle(.secondary)
                    Button("提交本班日报") { Task { await submit() } }.disabled(busy)
                }
            }
            if session.canUpload {
                Section("现场照片") {
                    Picker("照片用途",selection:$category) { Text("进场").tag("entry"); Text("退场").tag("exit"); Text("设备资料").tag("document") }
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button("拍摄GPS防伪照片",systemImage:"camera") { locator.request();camera = true }
                    }
                    Button("选择已有照片",systemImage:"photo") { gallery = true }
                    if let image {
                        Image(uiImage:image).resizable().scaledToFit().frame(maxHeight:180)
                        Button("上传照片") { Task { await upload(image) } }.disabled(busy)
                    }
                    Text("上传退场照片仅保存凭证，不会自动办理设备退场。").font(.caption).foregroundStyle(.secondary)
                    if let l=locator.location { Text(String(format:"定位 %.6f, %.6f · 精度 %.0fm",l.coordinate.latitude,l.coordinate.longitude,l.horizontalAccuracy)).font(.caption).foregroundStyle(.secondary) }
                    else { Text("尚未取得位置；防伪上传要求允许定位并在室外获得有效坐标。").font(.caption).foregroundStyle(.orange) }
                }
            }
            if !session.canCollect && !session.canUpload { Text("当前角色仅可查看，不能提交采集数据。") }
            if busy { ProgressView("正在提交…") }
            if !message.isEmpty { Section("结果") { Text(message) } }
        }
        .navigationTitle("设备采集")
        .scrollContentBackground(.hidden).background(ccccBackground.ignoresSafeArea())
        .toolbar { if ["SUPER_ADMIN","PROJECT_ADMIN","EQUIPMENT_MANAGER"].contains(session.user?.role ?? "") { Button("删除",role:.destructive) { confirmDelete=true } } }
        .confirmationDialog("确认删除这条设备台账？有关联业务记录时系统会拒绝删除。",isPresented:$confirmDelete,titleVisibility:.visible) { Button("删除设备台账",role:.destructive) { Task { do { try await session.deleteRecord("/api/equipment/\(equipment.id)") } catch { message=error.localizedDescription } } } }
        .disabled(busy)
        .sheet(isPresented:$camera) { ImagePicker(source:.camera,image:$image) }
        .sheet(isPresented:$gallery) { ImagePicker(source:.photoLibrary,image:$image) }
        .onAppear { locator.request() }
    }
    func submit() async {
        guard let h = Double(hours.replacingOccurrences(of:",",with:".")),let f = Double(fuel.replacingOccurrences(of:",",with:".")),h.isFinite,f.isFinite,h >= 0,h <= 24,f >= 0 else { message = "请输入有效工时和油耗"; return }
        busy = true; defer { busy = false }
        var value = Collection(date:dateString,shift:shift,hours:h,fuel:f,workLocation:location)
        if let old = pending,old.date == value.date,old.shift == value.shift,old.hours == h,old.fuel == f,old.workLocation == location { value = old }
        pending = value
        do {
            _ = try await session.request("/api/mobile/equipment/\(equipment.id)/collection",method:"POST",body:JSONEncoder().encode(value))
            message = "日报已保存到电脑。重复点击不会重复累计。"
            await session.reload()
        } catch {
            if isOffline(error) {
                do { try OfflineQueue.shared.add(userId:session.user?.id ?? "",server:session.address,path:"/api/mobile/equipment/\(equipment.id)/collection",method:"POST",body:JSONEncoder().encode(value),mime:"application/json",headers:[:]);message="网络不可用，日报已安全保存在本机，登录并联网后会自动补传。" }
                catch { message="离线保存失败：\(error.localizedDescription)" }
            } else { message = "提交未确认：\(error.localizedDescription)。可保持表单不变重试，请勿退出页面。" }
        }
    }
    func upload(_ photo: UIImage) async {
        busy = true; defer { busy = false }
        let ratio = min(1,1600 / max(photo.size.width,photo.size.height))
        guard let l=locator.location,l.horizontalAccuracy>=0,l.horizontalAccuracy<=100 else { message="未取得100米以内的有效GPS定位，不能生成防伪照片";return }
        let size=CGSize(width:photo.size.width*ratio,height:photo.size.height*ratio),stamp=ISO8601DateFormatter().string(from:Date())
        let resized = UIGraphicsImageRenderer(size:size).image { context in
            photo.draw(in:CGRect(origin:.zero,size:size))
            let value=String(format:"%@\nGPS %.6f, %.6f  ±%.0fm",stamp,l.coordinate.latitude,l.coordinate.longitude,l.horizontalAccuracy)
            let font=UIFont.monospacedSystemFont(ofSize:max(18,size.width/36),weight:.semibold)
            let attrs:[NSAttributedString.Key:Any]=[.font:font,.foregroundColor:UIColor.white,.backgroundColor:UIColor.black.withAlphaComponent(0.62)]
            value.draw(at:CGPoint(x:size.width*0.035,y:size.height*0.86),withAttributes:attrs)
        }
        guard let data = resized.jpegData(compressionQuality:0.75),data.count < 8*1024*1024 else { message = "照片过大，请重新拍摄"; return }
        do {
            let headers=["X-Capture-Time":stamp,"X-GPS-Lat":String(l.coordinate.latitude),"X-GPS-Lng":String(l.coordinate.longitude),"X-GPS-Accuracy":String(l.horizontalAccuracy),"X-File-Name":"gps-capture.jpg"]
            _ = try await session.request("/api/equipment/\(equipment.id)/files?category=\(category)&source=ios",method:"POST",body:data,mime:"image/jpeg",headers:headers)
            image = nil; message = "照片已上传。"
        } catch {
            if isOffline(error) { do { try OfflineQueue.shared.add(userId:session.user?.id ?? "",server:session.address,path:"/api/equipment/\(equipment.id)/files?category=\(category)&source=ios",method:"POST",body:data,mime:"image/jpeg",headers:["X-Capture-Time":stamp,"X-GPS-Lat":String(l.coordinate.latitude),"X-GPS-Lng":String(l.coordinate.longitude),"X-GPS-Accuracy":String(l.horizontalAccuracy),"X-File-Name":"gps-capture.jpg"]);image=nil;message="照片已离线保存，联网登录后自动补传。" } catch { message="离线保存失败：\(error.localizedDescription)" } }
            else { message = "上传未确认：\(error.localizedDescription)。请先在电脑核对是否已收到，避免重复上传。" }
        }
    }
}
struct ImagePicker: UIViewControllerRepresentable {
    let source: UIImagePickerController.SourceType
    @Binding var image: UIImage?
    @Environment(\.dismiss) var dismiss
    func makeUIViewController(context:Context) -> UIImagePickerController {
        let picker = UIImagePickerController(); picker.sourceType = source; picker.delegate = context.coordinator; return picker
    }
    func updateUIViewController(_ uiViewController:UIImagePickerController,context:Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    final class Coordinator: NSObject,UIImagePickerControllerDelegate,UINavigationControllerDelegate {
        let parent: ImagePicker
        init(_ parent:ImagePicker) { self.parent = parent }
        func imagePickerController(_ picker:UIImagePickerController,didFinishPickingMediaWithInfo info:[UIImagePickerController.InfoKey:Any]) {
            parent.image = info[.originalImage] as? UIImage; parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker:UIImagePickerController) { parent.dismiss() }
    }
}
