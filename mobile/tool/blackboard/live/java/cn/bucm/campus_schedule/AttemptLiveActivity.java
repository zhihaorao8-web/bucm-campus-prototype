package cn.bucm.campus_schedule;

import android.content.Context;
import android.content.pm.ApplicationInfo;
import android.os.Bundle;
import android.view.WindowManager;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.StandardMessageCodec;
import io.flutter.plugin.platform.PlatformView;
import io.flutter.plugin.platform.PlatformViewFactory;

/** Exists only in the .bblive debug manifest. One document owner per launch. */
public final class AttemptLiveActivity extends FlutterActivity {
    private LiveView owner;
    private boolean ended;

    @Override protected void onCreate(Bundle state) {
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
        ended = state != null || !"cn.bucm.campus_schedule.bblive".equals(getPackageName())
                || (getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) == 0;
        super.onCreate(state);
        if (ended) finish();
    }

    @Override public void configureFlutterEngine(FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        if (ended) return;
        WebViewPreparation.onUiThread();
        engine.getPlatformViewsController().getRegistry().registerViewFactory(
                "bb63", new PlatformViewFactory(StandardMessageCodec.INSTANCE) {
                    @Override public PlatformView create(Context context, int id, Object args) {
                        if (ended || owner != null) throw new IllegalStateException();
                        owner = new LiveView(context, engine.getDartExecutor(), id,
                                getIntent().getBooleanExtra("fixture", false));
                        return owner;
                    }
                });
    }

    @Override protected void onPause() {
        ended = true;
        if (owner != null) owner.cancel();
        super.onPause();
    }

    @Override protected void onDestroy() {
        if (owner != null) owner.dispose();
        owner = null;
        super.onDestroy();
    }
}
