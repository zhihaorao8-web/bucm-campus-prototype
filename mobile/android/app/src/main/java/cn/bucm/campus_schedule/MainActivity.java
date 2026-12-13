package cn.bucm.campus_schedule;

import androidx.annotation.NonNull;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodChannel;
import java.io.IOException;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Owns the engine, permission callbacks and one ordered queue for all school operations. */
public class MainActivity extends FlutterActivity {
    private final ExecutorService worker = Executors.newSingleThreadExecutor();
    private final AppChannel appChannel = new AppChannel(this);
    private final LoginActionsChannel loginActions = new LoginActionsChannel(this, worker);
    private CredentialChannel credentials;
    private ClassroomPlayback playback;

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        credentials = new CredentialChannel(this, worker);
        try {
            playback = new ClassroomPlayback(this, engine);
        } catch (IOException error) {
            throw new IllegalStateException("Missing public player adapter asset");
        }
        BinaryMessenger messenger = engine.getDartExecutor().getBinaryMessenger();
        new MethodChannel(messenger, "cn.bucm.campus/app")
                .setMethodCallHandler(appChannel);
        new MethodChannel(messenger, "cn.bucm.campus/credentials")
                .setMethodCallHandler(credentials);
        new MethodChannel(messenger, "cn.bucm.campus/login_actions")
                .setMethodCallHandler(loginActions);
        new MethodChannel(messenger, "cn.bucm.campus/school")
                .setMethodCallHandler(new SchoolChannel(this, worker, credentials, playback::clear));
    }

    @Override
    public void onRequestPermissionsResult(
            int requestCode,
            @NonNull String[] permissions,
            @NonNull int[] grantResults) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        loginActions.onPermissionResult(requestCode, grantResults);
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, android.content.Intent data) {
        if (!appChannel.installer.result(requestCode, resultCode)) {
            super.onActivityResult(requestCode, resultCode, data);
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        appChannel.installer.foreground(true);
        if (credentials != null) credentials.setForeground(true);
        if (playback != null) playback.setForeground(true);
    }

    @Override
    protected void onPause() {
        appChannel.installer.foreground(false);
        appChannel.cancelVerification();
        if (credentials != null) credentials.setForeground(false);
        if (playback != null) playback.setForeground(false);
        super.onPause();
    }

    @Override
    protected void onDestroy() {
        loginActions.discardPendingQr();
        if (playback != null) playback.destroy();
        worker.shutdown();
        super.onDestroy();
    }
}
