# Android 现场采集端

独立于 iOS 工程的原生 Android 客户端，连接同一 CEDP API。最低 Android 8，目标 Android 15，不依赖 Google Play Services，可用于三星、华为、小米及其他 Android 设备。

## 构建版本

- `universalDebug`：通用 Android
- `samsungDebug`：三星 One UI
- `huaweiDebug`：华为 EMUI / HarmonyOS Android 兼容层
- `xiaomiDebug`：小米 HyperOS / MIUI

安装 Android Studio 后打开本目录，等待 SDK 35 和 Gradle 同步，再选择 Build Variants 中的版本运行。手机和电脑连接同一 Wi-Fi，服务器填写电脑局域网地址，例如 `http://192.168.1.186:3100`。

华为构建不依赖 GMS。各版本共用登录、角色工作台、设备数据采集、GPS、记录详情和受权限控制的删除接口；厂商版本会显示对应的后台运行设置指引。
