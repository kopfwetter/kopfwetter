package app.kopfwetter;

import android.os.Bundle;

import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        registerPlugin(BiometricKeyPlugin.class);   // own plugin: biometric unlocking
        super.onCreate(savedInstanceState);
    }
}
