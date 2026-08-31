import SwiftUI
import VisionKit
import MapKit
import CoreLocation
import UserNotifications

func isOffline(_ error:Error)->Bool {
    if let url=error as? URLError { return [.notConnectedToInternet,.networkConnectionLost,.cannotConnectToHost,.cannotFindHost,.timedOut].contains(url.code) }
    return false
}
struct OfflineRequest:Codable,Identifiable {let id:String;let userId:String;let server:String;let path:String;let method:String;let mime:String;let headers:[String:String];let file:String}
@MainActor final class OfflineQueue {
    static let shared=OfflineQueue();private init(){}
    private var folder:URL { let url=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("CEDPOffline",isDirectory:true);try? FileManager.default.createDirectory(at:url,withIntermediateDirectories:true);return url }
    private var manifest:URL { folder.appendingPathComponent("queue.json") }
    private func load()->[OfflineRequest] { guard let d=try? Data(contentsOf:manifest) else{return []};return (try? JSONDecoder().decode([OfflineRequest].self,from:d)) ?? [] }
    private func save(_ rows:[OfflineRequest]) throws { let d=try JSONEncoder().encode(rows);try d.write(to:manifest,options:.atomic);try (manifest as NSURL).setResourceValue(URLFileProtection.complete,forKey:.fileProtectionKey) }
    func add(userId:String,server:String,path:String,method:String,body:Data,mime:String,headers:[String:String]) throws {
        guard !userId.isEmpty else{throw APIError(message:"登录身份无效")};let id=UUID().uuidString,file=folder.appendingPathComponent(id+".payload");try body.write(to:file,options:.atomic);try (file as NSURL).setResourceValue(URLFileProtection.complete,forKey:.fileProtectionKey);var rows=load();rows.append(.init(id:id,userId:userId,server:server,path:path,method:method,mime:mime,headers:headers,file:file.path));try save(rows)
    }
    func sync(session:Session,userId:String) async->Int {
        var rows=load(),remaining:[OfflineRequest]=[],count=0
        for row in rows {
            guard row.userId==userId&&row.server==session.address else{remaining.append(row);continue}
            do { let data=try Data(contentsOf:URL(fileURLWithPath:row.file));_ = try await session.request(row.path,method:row.method,body:data,mime:row.mime,headers:row.headers);try? FileManager.default.removeItem(atPath:row.file);count+=1 }
            catch { remaining.append(row) }
        }
        try? save(remaining);return count
    }
    var count:Int { load().count }
}

struct ScannerView: View {
    let onCode: (String)->Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Group {
                if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                    DataScanner(onCode:onCode).ignoresSafeArea()
                } else { ContentUnavailableView("此设备无法使用扫描器",systemImage:"barcode.viewfinder",description:Text("请检查相机权限和设备支持情况。")) }
            }.navigationTitle("扫描配件标签").navigationBarTitleDisplayMode(.inline).toolbar { Button("取消") { dismiss() } }
        }
    }
}
struct DataScanner: UIViewControllerRepresentable {
    let onCode:(String)->Void
    func makeCoordinator()->Coordinator { Coordinator(onCode:onCode) }
    func makeUIViewController(context:Context)->DataScannerViewController {
        let controller=DataScannerViewController(recognizedDataTypes:[.barcode()],qualityLevel:.balanced,recognizesMultipleItems:false,isHighFrameRateTrackingEnabled:true,isPinchToZoomEnabled:true,isGuidanceEnabled:true,isHighlightingEnabled:true)
        controller.delegate=context.coordinator
        try? controller.startScanning()
        return controller
    }
    func updateUIViewController(_ uiViewController:DataScannerViewController,context:Context) {}
    static func dismantleUIViewController(_ controller:DataScannerViewController,coordinator:Coordinator){controller.stopScanning()}
    final class Coordinator:NSObject,DataScannerViewControllerDelegate {
        let onCode:(String)->Void;var completed=false
        init(onCode:@escaping(String)->Void){self.onCode=onCode}
        func dataScanner(_ dataScanner:DataScannerViewController,didAdd addedItems:[RecognizedItem],allItems:[RecognizedItem]) {
            guard !completed else{return}
            for item in addedItems { if case .barcode(let barcode)=item,let code=barcode.payloadStringValue { completed=true;onCode(code);return } }
        }
    }
}

struct MapDevice:Decodable,Identifiable { let id:String;let name:String;let projectId:String;let lat:Double;let lng:Double;let status:String;let timestamp:String }
struct MapFence:Decodable,Identifiable { let id:String;let projectId:String;let name:String;let type:String;let coordinates:[[Double]];let bufferDistance:Double? }
@MainActor final class LocationService:NSObject,ObservableObject,CLLocationManagerDelegate {
    @Published var location:CLLocation?;@Published var error=""
    private let manager=CLLocationManager()
    override init(){super.init();manager.delegate=self;manager.desiredAccuracy=kCLLocationAccuracyBest}
    func request(){manager.requestWhenInUseAuthorization();manager.requestLocation()}
    func locationManager(_ manager:CLLocationManager,didUpdateLocations locations:[CLLocation]){location=locations.last;error=""}
    func locationManager(_ manager:CLLocationManager,didFailWithError error:Error){self.error=error.localizedDescription}
}
struct MobileMapView:View {
    @EnvironmentObject var session:Session
    @StateObject private var locator=LocationService()
    @State private var points:[CLLocationCoordinate2D]=[]
    @State private var name="项目电子围栏"
    @State private var buffer="50"
    @State private var editing=false
    @State private var shape="polygon"
    @State private var editingId=""
    @State private var busy=false
    @State private var message=""
    var canEdit:Bool {["SUPER_ADMIN","COMPANY_ADMIN","PROJECT_ADMIN"].contains(session.user?.role ?? "")}
    var devices:[MapDevice]{(session.workspace?.mapDevices ?? []).filter{session.projectId.isEmpty||$0.projectId==session.projectId}}
    var fences:[MapFence]{(session.workspace?.mapFences ?? []).filter{session.projectId.isEmpty||$0.projectId==session.projectId}}
    var body:some View {
        VStack(spacing:0){
            MapReader { proxy in
                Map {
                    ForEach(devices){d in Marker(d.name,coordinate:.init(latitude:d.lat,longitude:d.lng)).tint(d.status=="working" ? .green:brand)}
                    ForEach(fences){f in MapPolygon(coordinates:f.coordinates.map{.init(latitude:$0[1],longitude:$0[0])}).foregroundStyle(.orange.opacity(0.16)).stroke(.orange,lineWidth:2) }
                    if points.count>1 { MapPolyline(coordinates:points+(points.count>2 ? [points[0]]:[])).stroke(brand,lineWidth:4) }
                    ForEach(Array(points.enumerated()),id:\.offset){_,p in Annotation("",coordinate:p){Circle().fill(brand).frame(width:12,height:12).overlay(Circle().stroke(.white,lineWidth:2))}}
                    if let location=locator.location { Marker("我的位置",systemImage:"location.fill",coordinate:location.coordinate).tint(.blue) }
                }.mapStyle(.hybrid(elevation:.realistic)).onTapGesture { point in if editing,let coordinate=proxy.convert(point,from:.local){points.append(coordinate)} }
            }
            VStack(spacing:10){
                ProjectFilter()
                HStack { Button("定位",systemImage:"location") { locator.request() };if let l=locator.location { Button("上报设备位置",systemImage:"antenna.radiowaves.left.and.right") { Task{await report(l)} }.disabled(session.equipment.isEmpty||busy) };Spacer();if canEdit { Button(editing ? "结束绘制":"绘制围栏",systemImage:"pencil.and.outline") { editing.toggle();if editing{points=[]} } } }
                if editing {
                    Picker("围栏形状",selection:$shape){Text("多边形").tag("polygon");Text("矩形").tag("rectangle");Text("圆形").tag("circle")}.pickerStyle(.segmented)
                    TextField("围栏名称",text:$name).textFieldStyle(.roundedBorder)
                    HStack{TextField("缓冲距离（米）",text:$buffer).keyboardType(.numberPad).textFieldStyle(.roundedBorder);Button("撤销") { _=points.popLast() }.disabled(points.isEmpty);Button("保存") { Task{await saveFence()} }.disabled(!enoughPoints||session.projectId.isEmpty||busy)}
                    Text(shape=="polygon" ? "依次点击至少三个边界点。":"点击两个点：矩形为对角点，圆形为圆心和边缘点。必须先选择单个项目。").font(.caption).foregroundStyle(.secondary)
                }
                if canEdit && !fences.isEmpty { HStack { Menu("编辑已有围栏",systemImage:"square.and.pencil") { ForEach(fences){f in Button(f.name){session.projectId=f.projectId;editingId=f.id;name=f.name;buffer=String(f.bufferDistance ?? 0);shape=f.type;points=f.coordinates.map{.init(latitude:$0[1],longitude:$0[0])};editing=true}} };Menu("删除围栏",systemImage:"trash") { ForEach(fences){f in Button(f.name,role:.destructive){Task{await deleteFence(f)}}} } } }
                if !locator.error.isEmpty { Text(locator.error).foregroundStyle(.red).font(.caption) };if !message.isEmpty { Text(message).font(.caption).foregroundStyle(message.contains("成功") ? .green:.red) }
            }.padding().background(.ultraThinMaterial)
        }.navigationTitle("位置与电子围栏").navigationBarTitleDisplayMode(.inline).onAppear{locator.request()}
    }
    var enoughPoints:Bool { shape=="polygon" ? points.count>=3:points.count>=2 }
    var normalizedPoints:[[Double]] {
        if shape=="rectangle",points.count>=2 { let a=points[0],b=points[1];return [[a.longitude,a.latitude],[b.longitude,a.latitude],[b.longitude,b.latitude],[a.longitude,b.latitude]] }
        if shape=="circle",points.count>=2 { let center=points[0],radius=MKMapPoint(center).distance(to:MKMapPoint(points[1]));return (0..<36).map{i in let angle=Double(i)*2*Double.pi/36,dx=radius*cos(angle),dy=radius*sin(angle),p=MKMapPoint(x:MKMapPoint(center).x+dx,y:MKMapPoint(center).y+dy).coordinate;return[p.longitude,p.latitude]} }
        return points.map{[$0.longitude,$0.latitude]}
    }
    func action(_ action:String,_ data:[String:Any]) async throws { let body=try JSONSerialization.data(withJSONObject:["action":action,"requestId":UUID().uuidString,"data":data]);do{_ = try await session.request("/api/mobile/actions",method:"POST",body:body)}catch{if isOffline(error){try OfflineQueue.shared.add(userId:session.user?.id ?? "",server:session.address,path:"/api/mobile/actions",method:"POST",body:body,mime:"application/json",headers:[:])}else{throw error}} }
    func report(_ location:CLLocation) async { guard let e=session.equipment.first else{message="当前范围没有设备";return};busy=true;defer{busy=false};do{try await action("map.telemetry",["projectId":e.projectId,"equipmentId":e.id,"lat":location.coordinate.latitude,"lng":location.coordinate.longitude,"speed":max(0,location.speed*3.6)]);await session.reload();message="位置上报成功"}catch{message=error.localizedDescription}}
    func saveFence() async { guard let n=Double(buffer),n>=0 else{message="缓冲距离无效";return};busy=true;defer{busy=false};do{var data:[String:Any]=["projectId":session.projectId,"name":name,"buffer":n,"type":shape,"points":normalizedPoints];if !editingId.isEmpty{data["id"]=editingId};try await action("map.geofence",data);points=[];editing=false;editingId="";await session.reload();message="围栏保存成功"}catch{message=error.localizedDescription}}
    func deleteFence(_ fence:MapFence) async { busy=true;defer{busy=false};do{try await session.deleteRecord("/api/geofences/\(fence.id)");message="围栏删除成功"}catch{message=error.localizedDescription} }
}

enum LocalNotice {
    static func request(){UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.sound,.badge]){_,_ in}}
    static func show(title:String,body:String){let c=UNMutableNotificationContent();c.title=title;c.body=body;c.sound = .default;let r=UNNotificationRequest(identifier:UUID().uuidString,content:c,trigger:UNTimeIntervalNotificationTrigger(timeInterval:1,repeats:false));UNUserNotificationCenter.current().add(r)}
}
String .distance(<#T##self: String##String#>)
