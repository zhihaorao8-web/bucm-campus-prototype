package cn.bucm.campus_schedule;

import androidx.annotation.NonNull;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.StandardMessageCodec;
import io.flutter.plugin.platform.PlatformView;
import io.flutter.plugin.platform.PlatformViewFactory;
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
    private BlackboardRulesView rules;
    private boolean foreground;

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
        String type = "cn.bucm.campus/blackboard_attempt";
        engine.getPlatformViewsController().getRegistry().registerViewFactory(type,
                new PlatformViewFactory(StandardMessageCodec.INSTANCE) {
                    @Override public PlatformView create(android.content.Context context, int id, Object args) {
                        if (rules != null) rules.cancel();
                        rules = new BlackboardRulesView(context, messenger, type + "/" + id) {
                            @Override public void dispose() {
                                if (rules == this) rules = null;
                                super.dispose();
                            }
                        };
                        if (!foreground) rules.cancel();
                        return rules;
                    }
                });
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
        foreground = true;
        appChannel.installer.foreground(true);
        if (credentials != null) credentials.setForeground(true);
        if (playback != null) playback.setForeground(true);
    }

    @Override
    protected void onPause() {
        foreground = false;
        if (rules != null) rules.background();
        appChannel.installer.foreground(false);
        appChannel.cancelVerification();
        if (credentials != null) credentials.setForeground(false);
        if (playback != null) playback.setForeground(false);
        super.onPause();
    }

    @Override
    protected void onDestroy() {
        if (rules != null) rules.dispose();
        loginActions.discardPendingQr();
        if (playback != null) playback.destroy();
        worker.shutdown();
        super.onDestroy();
    }
}
