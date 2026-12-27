import Capacitor
import UIKit

/// Registers the app's own plugins (Capacitor does not find plugins in the app target by itself).
class MainViewController: CAPBridgeViewController {
    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(KwBiometricPlugin())
    }
}
