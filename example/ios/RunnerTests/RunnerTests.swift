import Flutter
import XCTest
import flutter_amap_map

final class RunnerTests: XCTestCase {
  func testMapPluginRegistersForEngineCleanup() throws {
    let engine = FlutterEngine(name: "map-registration")
    XCTAssertTrue(engine.run())
    defer { engine.destroyContext() }
    let name = "AmapFlutterBridgePlugin"
    let registrar = try XCTUnwrap(engine.registrar(forPlugin: name))
    AmapFlutterBridgePlugin.register(with: registrar)
    XCTAssertTrue(engine.valuePublished(byPlugin: name) is AmapFlutterBridgePlugin)
  }
}
