package app.kopfwetter;

import android.os.Bundle;

import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        registerPlugin(BiometricKeyPlugin.class);   // eigenes Plugin: biometrisches Entsperren
        super.onCreate(savedInstanceState);
    }
}
