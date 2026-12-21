package cn.bucm.campus_schedule;

import static cn.bucm.campus_schedule.SnapshotFixture.*;

import android.app.Activity;
import android.content.pm.ApplicationInfo;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import android.view.ViewGroup;
import android.webkit.CookieManager;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Button;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;
import org.json.JSONArray;
import org.json.JSONException;

/** One run per launch. Nothing from an intent is ever used as HTML, a URL or script. */
public final class SnapshotProbe extends Activity {
    private static final String TAG = "BB_COPY";
    private final Handler ui = new Handler(Looper.getMainLooper());
    private final AtomicBoolean permit = new AtomicBoolean();
    private final AtomicInteger rulesGets = new AtomicInteger();
    private final AtomicInteger entries = new AtomicInteger();
    private final AtomicInteger posts = new AtomicInteger();
    private final AtomicInteger writes = new AtomicInteger();
    private final AtomicInteger unexpected = new AtomicInteger();
    private Trial trial;
    private WebView source;
    private Button button;
    private boolean ready, reading, destroyed, blocked, paused, reported;
    private int copies;
    private String pending;
    private String local;

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        if (state != null || (getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) == 0
                || !"cn.bucm.campus_schedule.bbfixture".equals(getPackageName())) {
            finish();
            return;
        }
        String name = getIntent().getStringExtra("trial");
        for (Trial option : Trial.values()) {
            if (option.name().equals(name)) trial = option;
        }
        if (trial == null) {
            finish();
            return;
        }
        WebViewPreparation.onUiThread();
        source = new WebView(this);
        WebSettings settings = source.getSettings();
        settings.setBlockNetworkLoads(true);
        settings.setAllowFileAccess(false);
        settings.setAllowContentAccess(false);
        settings.setCacheMode(WebSettings.LOAD_NO_CACHE);
        settings.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        settings.setJavaScriptEnabled(true);
        CookieManager.getInstance().setAcceptThirdPartyCookies(source, false);
        source.setSaveEnabled(false);
        source.setWebViewClient(new FixtureClient());
        button = SnapshotSurface.attach(this, source, this::read);
        source.loadUrl(RULES);
        ui.postDelayed(() -> report(false), 60000);
    }

    private final class FixtureClient extends WebViewClient {
        @Override public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest r) {
            if (source == view && ready && !reading && hasWindowFocus()
                    && RULES.equals(view.getUrl()) && r.hasGesture() && !r.isRedirect()
                    && r.isForMainFrame() && "GET".equals(r.getMethod())
                    && EXISTING.equals(r.getUrl().toString()) && entries.get() == 0
                    && permit.compareAndSet(false, true)) {
                ready = false;
                return false;
            }
            blocked = true;
            ui.post(() -> report(trial == Trial.auto));
            return true;
        }

        // This callback runs off the UI thread. Every request gets a local response,
        // including POSTs which skip shouldOverrideUrlLoading.
        @Override public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest r) {
            String url = r.getUrl().toString();
            boolean main = r.isForMainFrame();
            if ("GET".equals(r.getMethod())) {
                if (main && RULES.equals(url) && rulesGets.incrementAndGet() == 1)
                    return response(rules(trial));
                if (main && EXISTING.equals(url) && permit.compareAndSet(true, false)
                        && entries.incrementAndGet() == 1) return response(FORM);
                if (!main && (ORIGIN + "/favicon.ico").equals(url)) return response("");
            } else if ("POST".equals(r.getMethod())) {
                posts.incrementAndGet();
                if (main && EXISTING.equals(url)) {
                    ui.post(() -> report(trial == Trial.post));
                    return response("");
                }
                if (!main && (ORIGIN + "/write").equals(url)) {
                    writes.incrementAndGet();
                    return response("");
                }
            }
            unexpected.incrementAndGet();
            ui.post(() -> report(false));
            return response("");
        }

        @Override public void onPageFinished(WebView view, String url) {
            if (view != source || reading || !url.equals(view.getUrl())) return;
            if (RULES.equals(url) && entries.get() == 0) {
                ready = true;
                Log.i(TAG, "rules");
            } else if (EXISTING.equals(url) && entries.get() == 1 && posts.get() == 0) {
                button.setEnabled(true);
                Log.i(TAG, "ready");
            }
        }

        @Override public void doUpdateVisitedHistory(WebView view, String url, boolean reload) {
            if (view == source && (reload || (reading && !EXISTING.equals(url)))) {
                blocked = true;
                retire();
            }
        }
    }

    private boolean current() {
        return source != null && hasWindowFocus() && !isFinishing() && !blocked
                && EXISTING.equals(source.getUrl()) && entries.get() == 1 && posts.get() == 0;
    }

    private void read() {
        if (reading || !current()) return;
        reading = true;
        button.setEnabled(false);
        // A live control must see the same timer fire. No script touches a form field.
        if (trial == Trial.copy || trial == Trial.control || trial == Trial.inflight) {
            source.evaluateJavascript(ARM_TIMER, result -> {
                if (!"true".equals(result) || !current()) report(false);
                else capture();
            });
        } else {
            capture();
        }
    }

    private void capture() {
        source.evaluateJavascript(READ, result -> {
            if (!current()) {
                report(false);
                return;
            }
            pending = result;
            if (trial == Trial.control) {
                ui.postDelayed(() -> report(source != null && writes.get() == 1), 1600);
            } else if (trial == Trial.inflight) {
                // A request already observed before teardown cannot be undone.
                ui.postDelayed(this::deliver, 1600);
            } else if (trial == Trial.navigation || trial == Trial.pause) {
                // Deliberately delay delivery past a same-document change or Home.
                ui.postDelayed(this::deliver, 2500);
                if (trial == Trial.navigation)
                    source.evaluateJavascript("history.pushState(null,'','#changed')", null);
                else Log.i(TAG, "pending");
            } else {
                deliver();
            }
        });
    }

    private void deliver() {
        if (!current()) {
            report(switch (trial) {
                case pause -> paused && destroyed && pending == null;
                case navigation -> blocked && destroyed && pending == null;
                case inflight -> source != null && writes.get() == 1;
                default -> false;
            });
            return;
        }
        try {
            JSONArray visible = new JSONArray(pending);
            if (visible.length() != 3 || !"Fixture".equals(visible.get(0))
                    || !"Alpha".equals(visible.get(1)) || !"Beta".equals(visible.get(2))) {
                report(false);
                return;
            }
            retire();
            if (!destroyed || source != null || posts.get() != 0 || unexpected.get() != 0) {
                report(false);
                return;
            }
            // Detached strings only. No WebView reference, JavaScript, history or bridge.
            local = exercise(visible.getString(1), visible.getString(2));
            copies++;
            read(); // A repeated read must not re-open anything.
            ui.postDelayed(() -> report(trial == Trial.copy && "Beta".equals(local)), 1600);
        } catch (JSONException | RuntimeException invalid) {
            report(false);
        }
    }

    private static String exercise(String first, String second) {
        String[] options = {first, second};
        int selected = 0;
        if (!"Alpha".equals(options[selected])) throw new IllegalStateException();
        selected = 1;
        return options[selected];
    }

    private void retire() {
        pending = null;
        permit.set(false);
        WebView old = source;
        if (old == null) return;
        source = null;
        button.setEnabled(false);
        button.setOnClickListener(null);
        ((ViewGroup) old.getParent()).removeView(old);
        old.stopLoading();
        old.destroy();
        destroyed = true;
    }

    @Override protected void onPause() {
        paused = true;
        local = null;
        retire();
        super.onPause();
    }

    private void report(boolean expected) {
        if (reported) return;
        reported = true;
        ui.removeCallbacksAndMessages(null);
        retire();
        int saves = trial == Trial.control || trial == Trial.inflight ? 1 : 0;
        boolean success = expected && destroyed && rulesGets.get() == 1 && unexpected.get() == 0
                && entries.get() == (trial == Trial.post || trial == Trial.auto ? 0 : 1)
                && posts.get() == (trial == Trial.post ? 1 : saves)
                && writes.get() == saves
                && copies == (trial == Trial.copy ? 1 : 0);
        Log.i(TAG, trial + " entry=" + entries + " post=" + posts + " save=" + writes
                + " destroyed=" + destroyed + " copies=" + copies + " pass=" + success);
        local = null;
    }
}
