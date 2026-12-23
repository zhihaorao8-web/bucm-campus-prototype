package cn.bucm.campus_schedule;

import android.content.Context;
import android.util.Log;
import android.webkit.CookieManager;
import android.webkit.WebStorage;
import android.webkit.WebView;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodCall;
import static cn.bucm.campus_schedule.BlackboardNavigation.*;

/** Only the isolated application can select the in-memory document. */
final class LiveView extends BlackboardRulesView {
    private static final String FIXTURE = "https://practice.invalid/catalog";
    private final boolean fixture;

    LiveView(Context context, BinaryMessenger messenger, int id, boolean fixture) {
        super(context, messenger, "bb63/" + id);
        this.fixture = fixture;
    }

    @Override void loadDocument(WebView w) {
        if (!fixture) {
            super.loadDocument(w);
            return;
        }
        w.getSettings().setBlockNetworkLoads(true);
        w.getSettings().setDomStorageEnabled(false);
        w.loadDataWithBaseURL(FIXTURE, SAMPLE, "text/html", "UTF-8", FIXTURE);
    }

    @Override boolean isOffline() { return fixture; }

    @Override Kind pageKind(String url) {
        if (!fixture) return super.pageKind(url);
        return FIXTURE.equals(url) ? Kind.SCHOOL : Kind.BLOCK;
    }

    @Override String pageName(Kind page) {
        return fixture ? "FIXTURE" : super.pageName(page);
    }

    @Override String scriptFor(MethodCall call, Kind page) {
        if (!fixture) return super.scriptFor(call, page);
        return "read".equals(call.method) ? call.argument("script") : null;
    }

    @Override void trace(String event) {
        Log.i("BB_P63", event);
    }

    @Override void afterDestroy() {
        if (!fixture) {
            CookieManager.getInstance().removeAllCookies(null);
            WebStorage.getInstance().deleteAllData();
        }
    }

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
