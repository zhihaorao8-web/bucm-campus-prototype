package cn.bucm.campus_schedule;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.content.pm.PackageInfo;
import android.net.Uri;
import android.os.Build;
import androidx.core.content.pm.PackageInfoCompat;
import cn.bucm.campus_schedule.update.UpdateManifestVerifier;
import cn.bucm.campus_schedule.update.UpdateApkVerifier;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import java.util.HashMap;
import java.util.Map;

/** Public metadata, offline signature checks, WebView setup and built-in project links. */
final class AppChannel implements MethodChannel.MethodCallHandler {
    private final Activity activity;
    final UpdateInstaller installer;

    AppChannel(Activity activity) {
        this.activity = activity;
        installer = new UpdateInstaller(activity);
    }

    private Thread verification;

    void cancelVerification() {
        if (verification != null) verification.interrupt();
    }

    private Map<String, Object> updateIdentity() throws Exception {
        PackageInfo info = activity.getPackageManager().getPackageInfo(activity.getPackageName(),
                UpdateApkVerifier.signingFlags());
        Map<String, Object> data = new HashMap<>();
        data.put("packageName", info.packageName);
        data.put("version", info.versionName);
        data.put("code", PackageInfoCompat.getLongVersionCode(info));
        data.put("sdk", Build.VERSION.SDK_INT);
        data.put("signer", UpdateApkVerifier.signer(info));
        return data;
    }

    @Override
    public void onMethodCall(MethodCall call, MethodChannel.Result reply) {
        switch (call.method) {
            case "openInstallSettings" -> {
                if (verification != null) reply.success("unavailable");
                else installer.settings(reply);
            }
            case "verifyUpdateApk", "installUpdateApk" -> {
                boolean install = call.method.equals("installUpdateApk");
                if (!(call.arguments instanceof Map<?, ?> args) || verification != null
                        || (install && !installer.available())) {
                    reply.error("UPDATE_VERIFICATION", "无法开始安装包校验", null);
                    return;
                }
                verification = new Thread(() -> {
                    var file = UpdateApkVerifier.verifiedFile(activity.getApplicationContext(), args, install);
                    activity.runOnUiThread(() -> {
                        boolean interrupted = verification.isInterrupted();
                        verification = null;
                        if (interrupted) reply.error("UPDATE_PAUSED", "已暂停校验", null);
                        else if (install) installer.install(file, reply);
                        else reply.success(file != null);
                    });
                }, "update-verification");
                verification.start();
            }
            case "cancelUpdateVerification" -> {
                cancelVerification();
                reply.success(null);
            }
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
