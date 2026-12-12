package cn.bucm.campus_schedule;

import android.app.Activity;
import android.os.Looper;
import android.webkit.WebView;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.FutureTask;

/** WebView debugging is process-wide. Only the main thread may set the flag. */
final class WebViewPreparation {
    private static volatile boolean debuggingDisabled;

    private WebViewPreparation() {}

    static void onUiThread() {
        if (debuggingDisabled) return;
        WebView.setWebContentsDebuggingEnabled(false);
        debuggingDisabled = true;
    }

    static void ensure(Activity activity) throws InterruptedException, ExecutionException {
        if (debuggingDisabled) return;
        if (Looper.myLooper() == Looper.getMainLooper()) {
            onUiThread();
            return;
        }
        FutureTask<Void> preparation = new FutureTask<>(WebViewPreparation::onUiThread, null);
        activity.runOnUiThread(preparation);
        preparation.get();
    }
}
