import UIKit
import Capacitor

// The app's own plugins (the widget bridge) are registered here.
class MainViewController: CAPBridgeViewController {
    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(CFWidgetPlugin())
    }
}
