package cn.bucm.campus_schedule;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.content.pm.Signature;
import android.net.Uri;
import android.os.Build;
import androidx.core.content.pm.PackageInfoCompat;
import cn.bucm.campus_schedule.update.UpdateManifestVerifier;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import java.util.HashMap;
import java.security.MessageDigest;
import java.util.Map;

/** Public metadata, offline signature checks, WebView setup and built-in project links. */
final class AppChannel implements MethodChannel.MethodCallHandler {
    private final Activity activity;

    AppChannel(Activity activity) {
        this.activity = activity;
    }

    @SuppressWarnings("deprecation")
    private Map<String, Object> updateIdentity() throws Exception {
        boolean modern = Build.VERSION.SDK_INT >= 28;
        PackageInfo info = activity.getPackageManager().getPackageInfo(activity.getPackageName(),
                modern ? PackageManager.GET_SIGNING_CERTIFICATES : PackageManager.GET_SIGNATURES);
        Signature[] signatures = modern ? info.signingInfo.getApkContentsSigners() : info.signatures;
        if (signatures == null || signatures.length != 1) throw new IllegalStateException();
        byte[] digest = MessageDigest.getInstance("SHA-256").digest(signatures[0].toByteArray());
        StringBuilder hex = new StringBuilder();
        for (byte b : digest) hex.append(Integer.toHexString((b & 255) + 256).substring(1));
        Map<String, Object> data = new HashMap<>();
        data.put("packageName", info.packageName);
        data.put("version", info.versionName);
        data.put("code", PackageInfoCompat.getLongVersionCode(info));
        data.put("sdk", Build.VERSION.SDK_INT);
        data.put("signer", hex.toString());
        return data;
    }

    @Override
    public void onMethodCall(MethodCall call, MethodChannel.Result reply) {
        switch (call.method) {
            case "updateIdentity" -> {
                try {
                    reply.success(updateIdentity());
                } catch (Exception failure) {
                    reply.error("UPDATE_IDENTITY", "无法核对应用身份", null);
                }
            }
            case "validateUpdateKey" -> reply.success(call.arguments instanceof String key
                    && UpdateManifestVerifier.validKey(key));
            case "openUpdatePage" -> {
                if (!(call.arguments instanceof String url)
                        || !(url.equals("https://github.com/zhihaorao8-web/bucm-campus-prototype/releases")
                        || url.matches("https://cnb[.]cool/xiaoxinger/(releases/-/releases/tag/v[0-9]{1,9}([.][0-9]{1,9}){1,2}"
                                + "|update-test/-/releases/tag/v[0-9]{1,9}([.][0-9]{1,9}){1,2}-test)"))) {
                    reply.error("UNTRUSTED_LINK", "未知更新地址", null);
                    return;
                }
                try {
                    activity.startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url))
                            .addCategory(Intent.CATEGORY_BROWSABLE));
                    reply.success(null);
                } catch (ActivityNotFoundException | SecurityException failure) {
                    reply.error("NO_BROWSER", "无法打开浏览器", null);
                }
            }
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
