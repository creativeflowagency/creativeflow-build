import Foundation
import Capacitor
import WidgetKit

// Lets the web app hand the Home Screen widget a small summary (next video, today's tasks, streak).
// The summary is a JSON string kept in the shared App Group, where the widget reads it.
@objc(CFWidgetPlugin)
public class CFWidgetPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "CFWidgetPlugin"
    public let jsName = "CFWidget"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "setData", returnType: CAPPluginReturnPromise)
    ]
    static let group = "group.com.creativeminds.creativeflow"

    @objc func setData(_ call: CAPPluginCall) {
        guard let json = call.getString("json") else { call.reject("Missing json"); return }
        guard let shared = UserDefaults(suiteName: CFWidgetPlugin.group) else { call.reject("No App Group"); return }
        shared.set(json, forKey: "widget")
        WidgetCenter.shared.reloadAllTimelines()
        call.resolve()
    }
}
