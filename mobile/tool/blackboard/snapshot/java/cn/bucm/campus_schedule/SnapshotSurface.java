package cn.bucm.campus_schedule;

import android.app.Activity;
import android.view.ViewGroup;
import android.webkit.WebView;
import android.widget.Button;
import android.widget.LinearLayout;
import java.util.Objects;

/**
 * Minimal native Android container for isolated Blackboard snapshot testing.
 * Keeps no static view references; the caller owns enabling, detaching, and
 * destroying the WebView.
 */
public final class SnapshotSurface {
  /**
   * Script-free synthetic rules page with a single full-viewport centered
   * same-window link.
   */
  public static final String RULES_HTML = """
      <!doctype html>
      <html lang="en">
      <head>
      <meta charset="utf-8">
      <meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
      <style>
      html,body{margin:0;width:100%;height:100%;}
      #resume{display:flex;align-items:center;justify-content:center;width:100%;min-height:100vh;min-height:100dvh;box-sizing:border-box;padding:env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left);font:600 24px/1.2 sans-serif;text-align:center;}
      </style>
      </head>
      <body>
      <a id="resume" href="/existing">Resume fixture</a>
      </body>
      </html>
      """;

  private static final float MIN_TAP_DP = 48f;

  private SnapshotSurface() {}

  @SuppressWarnings("deprecation")
  public static Button attach(Activity activity, WebView web, Runnable read) {
    Objects.requireNonNull(activity, "activity");
    Objects.requireNonNull(web, "web");

    LinearLayout root = new LinearLayout(activity);
    root.setOrientation(LinearLayout.VERTICAL);
    root.setLayoutParams(
        new ViewGroup.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT));
    root.setOnApplyWindowInsetsListener(
        (view, insets) -> {
          view.setPadding(
              insets.getSystemWindowInsetLeft(),
              insets.getSystemWindowInsetTop(),
              insets.getSystemWindowInsetRight(),
              insets.getSystemWindowInsetBottom());
          return insets;
        });

    Button button = new Button(activity);
    button.setText("Copy fixture");
    button.setAllCaps(false);
    int minTapPx =
        Math.max(1, Math.round(MIN_TAP_DP * activity.getResources().getDisplayMetrics().density));
    button.setMinimumHeight(minTapPx);
    button.setMinHeight(minTapPx);
    button.setEnabled(false);
    button.setOnClickListener(
        view -> {
          if (read != null) {
            read.run();
          }
        });
    root.addView(
        button,
        new LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.WRAP_CONTENT));

    if (web.getParent() instanceof ViewGroup parent) {
      parent.removeView(web);
    }
    root.addView(
        web,
        new LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            0,
            1f));

    activity.setContentView(root);
    root.requestApplyInsets();
    return button;
  }
}
