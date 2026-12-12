package cn.bucm.campus_schedule;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.content.pm.PackageInfo;
import android.net.Uri;
import android.os.Build;
import androidx.core.content.pm.PackageInfoCompat;
import cn.bucm.campus_schedule.update.UpdateManifestVerifier;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import java.util.HashMap;
import java.util.Map;

/** Public metadata, offline signature checks, WebView setup and built-in project links. */
final class AppChannel implements MethodChannel.MethodCallHandler {
    private final Activity activity;

    AppChannel(Activity activity) {
        this.activity = activity;
    }

    @Override
    public void onMethodCall(MethodCall call, MethodChannel.Result reply) {
        switch (call.method) {
            case "verifyUpdateSignature" -> reply.success(
                    call.arguments instanceof Map<?, ?> args
                    && args.get("publicKey") instanceof String key
                    && args.get("payload") instanceof byte[] payload
                    && args.get("signature") instanceof byte[] signature
                    && UpdateManifestVerifier.verify(key, payload, signature));
            case "info" -> {
                try {
                    PackageInfo info = activity.getPackageManager().getPackageInfo(activity.getPackageName(), 0);
                    Map<String, Object> data = new HashMap<>();
                    data.put("name", activity.getApplicationInfo().loadLabel(activity.getPackageManager()).toString());
                    data.put("version", info.versionName);
                    data.put("build", PackageInfoCompat.getLongVersionCode(info));
                    data.put("sdk", Build.VERSION.SDK_INT);
                    data.put("source", activity.getString(R.string.build_source_identity));
                    if (Build.VERSION.SDK_INT >= 31) {
                        int accent = activity.getResources().getColor(android.R.color.system_accent1_500, activity.getTheme());
                        data.put("accent", ((long) accent) & 0xffffffffL);
                    }
                    reply.success(data);
                } catch (Exception error) {
                    reply.error("APP_INFO", "无法读取应用信息", null);
                }
            }
            case "prepareWebView" -> {
                try {
                    WebViewPreparation.onUiThread();
                    reply.success(true);
                } catch (RuntimeException | LinkageError error) {
                    reply.error("WEBVIEW_PREPARE", "无法初始化学校网页", null);
                }
            }
            case "openProjectLink" -> {
                String target = String.valueOf(call.arguments);
                if (!target.equals("repository") && !target.equals("developer")) {
                    reply.error("UNTRUSTED_LINK", "未知项目链接", null);
                    return;
                }
                String url = "https://github.com/zhihaorao8-web"
                        + (target.equals("repository") ? "/bucm-campus-prototype" : "");
                try {
                    activity.startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
                    reply.success(null);
                } catch (ActivityNotFoundException error) {
                    reply.error("NO_BROWSER", "未找到可用浏览器，可复制地址", null);
                }
            }
            default -> reply.notImplemented();
        }
    }
}
