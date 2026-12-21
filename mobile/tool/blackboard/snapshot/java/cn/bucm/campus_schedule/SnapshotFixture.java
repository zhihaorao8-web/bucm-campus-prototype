package cn.bucm.campus_schedule;

import android.webkit.WebResourceResponse;
import java.io.ByteArrayInputStream;
import java.nio.charset.StandardCharsets;

/** Only synthetic in-memory documents. No live URL, DOM, or form data. */
final class SnapshotFixture {
    static final String ORIGIN = "https://practice.invalid";
    static final String RULES = ORIGIN + "/rules";
    static final String EXISTING = ORIGIN + "/existing";

    enum Trial { copy, pause, navigation, post, auto, control, inflight }

    static String rules(Trial trial) {
        return switch (trial) {
            case auto -> "<script>location.replace('/existing')</script>";
            // Same apparent target as the GET. No need to identify the POST body.
            case post -> """
                    <form action="/existing" method="post">
                      <input type="hidden" name="intent" value="start">
                    </form><script>document.forms[0].submit()</script>
                    """;
            default -> SnapshotSurface.RULES_HTML;
        };
    }

    static final String FORM = """
            <!doctype html><meta name="viewport" content="width=device-width">
            <form action="/write" method="post" onchange="save()">
              <fieldset><legend>Fixture</legend>
                <label><input type="radio" name="o" value="privateA">Alpha</label>
                <label><input type="radio" name="o" value="privateB">Beta</label>
                <label hidden>Excluded</label>
              </fieldset>
              <button>Submit</button>
            </form>
            <script>
              function save() { fetch('/write', {method:'POST',body:'fixture'}); }
            </script>
            """;

    // Positive control, deliberately separate from the read-only script.
    static final String ARM_TIMER = "setTimeout(save, 800); true";
    static final String READ = """
            (() => {
              if (window !== top || location.href !== 'https://practice.invalid/existing'
                  || document.visibilityState !== 'visible' || document.readyState !== 'complete')
                return null;
              return Array.from(document.querySelectorAll('legend,label'))
                  .filter(node => node.getClientRects().length > 0)
                  .map(node => node.innerText.trim());
            })()
            """;

    static WebResourceResponse response(String html) {
        return new WebResourceResponse("text/html", "UTF-8",
                new ByteArrayInputStream(html.getBytes(StandardCharsets.UTF_8)));
    }

    private SnapshotFixture() {}
}
