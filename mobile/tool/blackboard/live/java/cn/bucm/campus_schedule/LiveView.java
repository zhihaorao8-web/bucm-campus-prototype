package cn.bucm.campus_schedule;

import android.content.Context;
import android.util.Log;
import android.view.View;
import android.webkit.*;
import android.widget.FrameLayout;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.platform.PlatformView;
import java.io.ByteArrayInputStream;
import java.util.HashMap;

import static cn.bucm.campus_schedule.LiveNavigation.*;

/** URLs stay native. A school document can only return rule flags, never question data. */
final class LiveView implements PlatformView {
    private final FrameLayout container;
    private final MethodChannel channel;
    private final LiveNavigation policy = new LiveNavigation();
    private final boolean fixture;
    private volatile WebView web;
    private volatile Kind kind = Kind.BLOCK;
    private int generation;
    private boolean started, ready, reading, disposed;
    private String current;

    LiveView(Context context, BinaryMessenger messenger, int id, boolean fixture) {
        this.fixture = fixture;
        container = new FrameLayout(context);
        channel = new MethodChannel(messenger, "bb63/" + id);
        channel.setMethodCallHandler(this::handle);
    }

    @Override public View getView() { return container; }

    private void handle(MethodCall call, MethodChannel.Result result) {
        if ("start".equals(call.method) && !started && !disposed) {
            started = true;
            open();
            result.success(null);
            return;
        }
        if ("destroy".equals(call.method)) {
            boolean valid = matches(call);
            boolean closed = retire();
            HashMap<String,Object> receipt = new HashMap<>();
            receipt.put("destroyed", closed);
            receipt.put("valid", valid && closed);
            result.success(receipt);
            return;
        }
        if (!matches(call) || reading) {
            result.success(null);
            return;
        }
        if ("rules".equals(call.method) && !fixture && kind == Kind.RULES) {
            evaluate(call, result, RULE_FLAGS);
        } else if ("read".equals(call.method) && fixture) {
            evaluate(call, result, call.argument("script"));
        } else {
            result.success(null);
        }
    }

    private boolean matches(MethodCall call) {
        return web != null && ready && web.hasWindowFocus() && web.isShown()
                && Integer.valueOf(generation).equals(call.argument("generation"))
                && current != null && current.equals(web.getUrl());
    }

    private void evaluate(MethodCall call, MethodChannel.Result result, String script) {
        reading = true;
        web.evaluateJavascript(script, value -> result.success(matches(call) ? value : null));
    }

    private void open() {
        WebView w = web = new WebView(container.getContext());
        WebSettings settings = w.getSettings();
        settings.setAllowFileAccess(false);
        settings.setAllowContentAccess(false);
        settings.setBlockNetworkLoads(fixture);
        settings.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        settings.setCacheMode(WebSettings.LOAD_NO_CACHE);
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(!fixture);
        w.setImportantForAutofill(View.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS);
        CookieManager.getInstance().setAcceptThirdPartyCookies(w, false);
        w.setDownloadListener((url, agent, name, mime, size) -> cancel());
        w.setWebChromeClient(new WebChromeClient() {
            @Override public boolean onConsoleMessage(ConsoleMessage message) { return true; }
        });
        w.setWebViewClient(new Client());
        container.addView(w);
        // Use the same isolated URL for base and history. A null history URL
        // can finish as about:blank and fail the document identity check.
        if (fixture) w.loadDataWithBaseURL(FIXTURE, SAMPLE, "text/html", "UTF-8", FIXTURE);
        else w.loadUrl(ENTRY);
    }

    private final class Client extends WebViewClient {
        @Override public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest r) {
            boolean allow = view == web && !fixture && !reading && policy.allow(kind,
                    classify(r.getUrl().toString()), r.isForMainFrame(), r.getMethod(),
                    true, r.hasGesture() && view.hasWindowFocus(), r.isRedirect());
            if (!allow && r.isForMainFrame()) cancel();
            return !allow;
        }

        @Override public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest r) {
            if (view == web && !fixture && policy.allow(kind, classify(r.getUrl().toString()),
                    r.isForMainFrame(), r.getMethod(), false, false, r.isRedirect())) return null;
            if (!fixture && r.isForMainFrame()) container.post(LiveView.this::cancel);
            return new WebResourceResponse("text/plain", "UTF-8", new ByteArrayInputStream(new byte[0]));
        }

        @Override public void onPageStarted(WebView w, String url, android.graphics.Bitmap icon) {
            if (web != w) return;
            changed(url);
        }

        @Override public void doUpdateVisitedHistory(WebView w, String url, boolean reload) {
            if (web == w) changed(url);
        }

        private void changed(String url) {
            if (reading || (fixture ? !FIXTURE.equals(url) : !policy.arrived(classify(url)))) {
                cancel();
                return;
            }
            current = null;
            kind = Kind.BLOCK;
            ready = false;
            generation++;
            channel.invokeMethod("loading", null);
        }

        @Override public void onPageFinished(WebView w, String url) {
            if (web != w || ready) return;
            if (url == null || !url.equals(w.getUrl())) {
                Log.i("BB_P63", "staleFinish=true");
                return;
            }
            Kind page = classify(url);
            if (fixture ? !FIXTURE.equals(url) : !policy.arrived(page)) {
                cancel();
                return;
            }
            current = url;
            kind = page;
            ready = true;
            if (page == Kind.RULES || page == Kind.LINK) {
                w.setOnTouchListener((v, event) -> true);
                w.clearFocus();
                w.setFocusable(false);
            }
            String state = fixture ? "FIXTURE" : page.name();
            Log.i("BB_P63", "ready=" + state);
            HashMap<String,Object> info = new HashMap<>();
            info.put("generation", generation);
            info.put("kind", state);
            channel.invokeMethod("ready", info);
        }

        @Override public void onReceivedError(WebView w, WebResourceRequest r, WebResourceError error) {
            if (w == web && r.isForMainFrame()) cancel();
        }

        @Override public void onReceivedHttpError(WebView w, WebResourceRequest r, WebResourceResponse response) {
            if (w == web && r.isForMainFrame()) {
                Log.i("BB_P63", "http=" + response.getStatusCode());
                cancel();
            }
        }

        @Override public boolean onRenderProcessGone(WebView w, RenderProcessGoneDetail detail) {
            if (w == web) cancel();
            return true;
        }
    }

    void cancel() {
        if (disposed || (started && web == null)) return;
        started = true;
        boolean closed = retire();
        channel.invokeMethod("cancelled", closed);
    }

    private boolean retire() {
        WebView old = web;
        if (old == null) return false;
        web = null;
        current = null;
        ready = false;
        generation++;
        old.stopLoading();
        old.setWebChromeClient(null);
        old.setWebViewClient(new WebViewClient());
        container.removeView(old);
        boolean detached = old.getParent() == null && container.getChildCount() == 0;
        old.destroy();
        Log.i("BB_P63", "destroyed=" + detached);
        if (!fixture) {
            CookieManager.getInstance().removeAllCookies(null);
            WebStorage.getInstance().deleteAllData();
        }
        return detached;
    }

    @Override public void dispose() {
        if (disposed) return;
        disposed = true;
        retire();
        channel.setMethodCallHandler(null);
    }

    // Only positive, visible, unambiguous instructions. Multiple != unlimited.
    private static final String RULE_FLAGS = """
        (() => {
          if (window !== top || document.visibilityState !== 'visible' ||
              document.readyState !== 'complete' || location.origin !== 'https://bb.bucm.edu.cn' ||
              location.pathname !== '/webapps/assessment/take/launchAssessment.jsp') return null;
          const visible = e => e && e.getClientRects().length && getComputedStyle(e).visibility==='visible';
          const rows = Array.from(document.querySelectorAll('li')).filter(visible);
          function matches(name, value) {
            const found = rows.filter(r => r.querySelector(':scope > .label')?.innerText.trim() === name);
            if (found.length !== 1) return false;
            const fields = found[0].querySelectorAll(':scope > .field');
            return fields.length===1 && visible(fields[0]) && fields[0].innerText.trim()===value;
          }
          return [matches('强制完成','本测试可保存并可稍后继续。'),
                  matches('多次尝试','此测试允许进行多次尝试。')];
        })()
        """;

    private static final String SAMPLE = """
        <!doctype html><meta name="viewport" content="width=device-width">
        <div class="takeQuestionDiv"><h3 class="steptitle">问题 1</h3>
        <fieldset><legend class="legend-visible">Sample</legend>
        <table class="multiple-choice-table">
        <tr><td><input name="g" id="one" type="radio"></td><td><label for="one" class="labels">A</label></td></tr>
        <tr><td><input name="g" id="two" type="radio"></td><td><label for="two" class="labels">B</label></td></tr>
        </table></fieldset></div>
        """;
}
