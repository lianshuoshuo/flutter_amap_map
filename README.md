# flutter_amap_map

[![pub.dev 版本](https://img.shields.io/pub/v/flutter_amap_map)](https://pub.dev/packages/flutter_amap_map)

Flutter 高德地图插件，适用于 **Android、iOS 和 HarmonyOS NEXT**。可以显示原生地图、绘制轨迹和围栏，也可以独立搜索地点或查询地址。

## 快速接入

### 1. 从 pub.dev 安装

在你的 Flutter 项目根目录运行：

```sh
flutter pub add flutter_amap_map
```

也可以在现有的 `pubspec.yaml` 中添加依赖，再运行 `flutter pub get`。

```yaml
dependencies:
  flutter_amap_map: ^0.0.1
```

插件要求 Flutter 3.38.4 或以上，以及 Dart 3.10.3 至 4.0 以下。开发 HarmonyOS NEXT 应用时，请使用支持 OHOS 的 Flutter SDK。

### 2. 申请高德 Key，配置平台

在高德开放平台创建应用，为每个目标平台申请对应的 Key。[高德开放平台控制台](https://console.amap.com/)

| 平台 | Key 绑定 | 工程配置 |
| --- | --- | --- |
| Android | 应用包名和实际签名证书的 SHA-1 | 最低 Android API 24，使用 Java 17 和 compileSdk 36 |
| iOS | 应用的 Bundle ID | 使用 CocoaPods 和静态 Framework，在 Podfile 中声明地图 SDK 来源 |
| HarmonyOS NEXT | 实际安装包的应用标识 | 在专用 Dart 入口调用 `registerAMapHarmonyView()`，并在 ArkUI 中配置透明纹理的 `FlutterPage` |

Android 的网络权限已由插件声明。显示地图、搜索地点和查询地址无需申请手机定位权限。

**iOS** 在 `ios/Podfile` 的 `Runner` 配置中，紧跟 `flutter_install_all_ios_pods` 添加下面一行。确认 Runner 使用静态 Framework，再运行 `flutter pub get` 和 `cd ios && pod install`。

```ruby
pod 'AMap3DMap', :podspec => '.symlinks/plugins/flutter_amap_map/ios/sdk/AMap3DMap.podspec.json'
```

**HarmonyOS NEXT** 先配置 ArkUI 的透明纹理 `FlutterPage`，再从调用了 `registerAMapHarmonyView()` 的专用入口启动。完整 Podfile、鸿蒙入口代码和平台要求见配置说明。[三端配置步骤](doc/platforms.md)

### 3. 初始化高德 SDK

在 Dart 文件中导入 `package:flutter_amap_map/flutter_amap_map.dart`。在应用里展示高德隐私说明，取得用户同意后，在异步回调里初始化。

```dart
if (!userAgreed) return;
await AMapSdk.initialize(
  apiKey: platformKey,
  privacyAgreed: userAgreed,
);
```

`platformKey` 是当前平台的高德 Key，`userAgreed` 是用户实际的同意结果。用户拒绝时跳过初始化。等待初始化成功后，再创建地图或调用地点搜索、地址查询。初始化抛出异常时，由应用提示失败原因。[常见错误](doc/api.md#常见错误)

当前源码支持撤回同意。已初始化后，调用 `AMapSdk.initialize(apiKey: '', privacyAgreed: false)`，并处理预期的 `privacy_not_agreed`。地图会关闭，查询会失效。重新同意后使用原 Key 初始化，并通过 `onMapCreated` 重新获取控制器。[撤回与共装说明](doc/platforms.md#隐私和数据)

### 4. 显示地图

初始化成功后，把 `AMapView` 放进有宽高的区域，例如 `Scaffold.body`。

```dart
AMapView(
  latitude: 22.5431,
  longitude: 114.0579,
  zoom: 16,
  onError: (code) => debugPrint('地图错误：$code'),
)
```

示例以深圳市中心为起点。坐标使用 **GCJ-02**，先传纬度，再传经度。可以通过 `onStatusChanged` 查看地图加载状态。

## 常用示例

### 移动地图到指定位置

用 `AMapView.onMapCreated` 保存当前地图的控制器。地图就绪后，可以在按钮回调中用它回中或调整缩放。

```dart
await controller.moveCamera(AMapCameraPosition(
  latitude: 22.5431,
  longitude: 114.0579,
  zoom: 16,
));
```

### 绘制圆形围栏

把圆形加入 `AMapView.circles`。半径单位是米。重建 `AMapView` 时，保留同一个 `id` 会更新围栏，从列表移除即可删除。

```dart
final circles = [
  AMapCircle(
    id: 'home',
    center: const AMapLatLng(22.5431, 114.0579),
    radiusMeters: 150,
  ),
];
```

### 搜索地点

初始化成功后就可以搜索，页面上可以不显示地图。无匹配时返回空列表，服务错误由调用方处理。

```dart
final places = await AMapPoiSearch.searchKeyword('市民中心', city: '深圳');
```

想先体验效果，可以运行仓库里的完整示例。它包含位置校准、围栏选点、轨迹、地点搜索和地图设置等页面。[运行示例](example/README.md) · [详细 API 用法](doc/api.md)

## 平台兼容性

三端均有基础地图真机出图记录。搜索、地址查询和选点联动已在 Android 真机验证，在 iOS 和鸿蒙完成构建验证。iOS 建议用真机调试，固定的高德依赖缺少 Apple Silicon 上 iOS 26 及以上模拟器所需的架构。鸿蒙透明度、裁切和转场的适配限制见平台说明。[平台接入与限制](doc/platforms.md)

## 许可证

插件源码和自绘示例图标采用 MIT 许可证。高德 SDK、地图数据和服务遵循高德开放平台的条款。[第三方说明](THIRD_PARTY_NOTICES.md) · [高德服务协议](https://lbs.amap.com/pages/terms/)
