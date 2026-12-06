import Capacitor
import UIKit

/// Registriert die eigenen Plugins der App (Capacitor findet Plugins im App-Target nicht von selbst).
class MainViewController: CAPBridgeViewController {
    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(KwBiometricPlugin())
    }
}
