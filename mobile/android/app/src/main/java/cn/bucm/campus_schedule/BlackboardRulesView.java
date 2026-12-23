package cn.bucm.campus_schedule;

import android.content.Context;
import android.view.View;
import android.webkit.*;
import android.widget.FrameLayout;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.platform.PlatformView;
import java.io.ByteArrayInputStream;
import java.util.HashMap;

import static cn.bucm.campus_schedule.BlackboardNavigation.*;

/** URLs stay native. A school document can only return rule flags, never question data. */
class BlackboardRulesView implements PlatformView {
    private final FrameLayout container;
    private final MethodChannel channel;
    private final BlackboardNavigation policy = new BlackboardNavigation();
    private volatile WebView web;
    private volatile Kind kind = Kind.BLOCK;
    private int generation;
    private boolean started, ready, reading, disposed, instructions;
    private String current;

    BlackboardRulesView(Context context, BinaryMessenger messenger, String channelName) {
        container = new FrameLayout(context);
        channel = new MethodChannel(messenger, channelName);
        channel.setMethodCallHandler(this::handle);
    }

    @Override public View getView() { return container; }

    private void handle(MethodCall call, MethodChannel.Result result) {
        if ("start".equals(call.method)) {
            if (started || disposed) {
                result.error("closed", null, null);
                return;
            }
            started = true;
            open();
            result.success(null);
            return;
        }
        if ("destroy".equals(call.method)) {
            boolean valid = matches(call);
            boolean closed = retire();
            HashMap<String, Object> receipt = new HashMap<>();
            receipt.put("destroyed", closed);
            receipt.put("valid", valid && closed);
            result.success(receipt);
            return;
        }
        if (!matches(call) || reading) {
            result.success(null);
            return;
        }
        String script = scriptFor(call, kind);
        if (script == null) result.success(null);
        else evaluate(call, result, script);
    }

    String scriptFor(MethodCall call, Kind page) {
        return "rules".equals(call.method) && page == Kind.RULES ? RULE_FLAGS : null;
    }

    void loadDocument(WebView w) { w.loadUrl(ENTRY); }
    boolean isOffline() { return false; }
    Kind pageKind(String url) { return classify(url); }
    String pageName(Kind page) { return page.name(); }
    void trace(String event) {}
    void afterDestroy() {}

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
        WebViewPreparation.onUiThread();
        WebView w = web = new WebView(container.getContext()) {
            @Override public boolean dispatchTouchEvent(android.view.MotionEvent event) {
                return instructions || super.dispatchTouchEvent(event);
            }
            @Override public boolean dispatchKeyEvent(android.view.KeyEvent event) {
                return instructions || super.dispatchKeyEvent(event);
            }
        };
        WebSettings settings = w.getSettings();
        settings.setAllowFileAccess(false);
        settings.setAllowContentAccess(false);
        settings.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        settings.setCacheMode(WebSettings.LOAD_NO_CACHE);
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        w.setImportantForAutofill(View.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS);
        CookieManager.getInstance().setAcceptThirdPartyCookies(w, false);
        w.setDownloadListener((url, agent, name, mime, size) -> cancel());
        w.setWebChromeClient(new WebChromeClient() {
            @Override public boolean onConsoleMessage(ConsoleMessage message) { return true; }
        });
        w.setWebViewClient(new Client());
        container.addView(w);
        loadDocument(w);
    }

    // A visible instruction page is read-only even while subresources load.
    private void lockInstructions(WebView w) {
        instructions = true;
        w.clearFocus();
        w.setFocusable(false);
        w.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
    }

    private final class Client extends WebViewClient {
        @Override public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest r) {
            boolean allow = view == web && !isOffline() && !reading && policy.allow(kind,
                    classify(r.getUrl().toString()), r.isForMainFrame(), r.getMethod(),
                    true, r.hasGesture() && view.hasWindowFocus(), r.isRedirect());
            if (allow && r.isForMainFrame() && classify(r.getUrl().toString()) == Kind.LINK) {
                lockInstructions(view);
            }
            if (!allow && r.isForMainFrame()) cancel();
            return !allow;
        }

        @Override public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest r) {
            if (view == web && !isOffline() && policy.allow(kind, classify(r.getUrl().toString()),
                    r.isForMainFrame(), r.getMethod(), false, false, r.isRedirect())) return null;
            if (!isOffline() && r.isForMainFrame()) container.post(BlackboardRulesView.this::cancel);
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
            Kind incoming = pageKind(url);
            if (reading || !policy.arrived(incoming)) {
                cancel();
                return;
            }
            if (incoming == Kind.RULES || incoming == Kind.LINK) lockInstructions(web);
            current = null;
            kind = Kind.BLOCK;
            ready = false;
            generation++;
            channel.invokeMethod("loading", null);
        }

        @Override public void onPageFinished(WebView w, String url) {
            if (web != w || ready) return;
            if (url == null || !url.equals(w.getUrl())) {
                trace("staleFinish=true");
                return;
            }
            Kind page = pageKind(url);
            if (!policy.arrived(page)) {
                cancel();
                return;
            }
            current = url;
            kind = page;
            ready = true;
            if (page == Kind.RULES || page == Kind.LINK) lockInstructions(w);
            String state = pageName(page);
            trace("ready=" + state);
            HashMap<String, Object> info = new HashMap<>();
            info.put("generation", generation);
            info.put("kind", state);
            channel.invokeMethod("ready", info);
        }

        @Override public void onReceivedError(WebView w, WebResourceRequest r, WebResourceError error) {
            if (w == web && r.isForMainFrame()) cancel();
        }

        @Override public void onReceivedHttpError(WebView w, WebResourceRequest r, WebResourceResponse response) {
            if (w == web && r.isForMainFrame()) {
                trace("http=" + response.getStatusCode());
                cancel();
            }
        }

        @Override public boolean onRenderProcessGone(WebView w, RenderProcessGoneDetail detail) {
            if (w == web) cancel();
            return true;
        }
    }

    void cancel() { finish("cancelled"); }

    // onPause may arrive before Flutter's hidden/paused lifecycle event.
    void background() { finish("backgrounded"); }

    private void finish(String event) {
        if (disposed || (started && web == null)) return;
        started = true;
        boolean closed = retire();
        channel.invokeMethod(event, closed);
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
        trace("destroyed=" + detached);
        afterDestroy();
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
}
