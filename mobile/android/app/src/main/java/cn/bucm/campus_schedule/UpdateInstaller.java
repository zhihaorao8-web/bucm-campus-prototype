package cn.bucm.campus_schedule;

import android.app.Activity;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.net.Uri;
import android.provider.Settings;
import androidx.core.content.FileProvider;
import io.flutter.plugin.common.MethodChannel;
import java.io.File;
import java.util.List;

/** One explicit foreground handoff. A settings result can never start an install. */
@SuppressWarnings("deprecation")
final class UpdateInstaller {
    private static final int SETTINGS = 0x5A01;
    private static final int INSTALL = 0x5A02;
    private final Activity activity;
    private int request;
    private MethodChannel.Result pending;
    private Uri grant;
    private boolean foreground;

    UpdateInstaller(Activity activity) {
        this.activity = activity;
    }

    void foreground(boolean active) {
        foreground = active;
    }

    boolean available() {
        return foreground && pending == null && !activity.isFinishing() && !activity.isDestroyed();
    }

    void settings(MethodChannel.Result reply) {
        try {
            if (!available()) {
                reply.success("unavailable");
            } else if (activity.getPackageManager().canRequestPackageInstalls()) {
                reply.success("authorized");
            } else {
                launch(new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.fromParts("package", activity.getPackageName(), null)), SETTINGS, reply);
            }
        } catch (RuntimeException failure) {
            finishLaunchFailure(reply);
        }
    }

    void install(File verified, MethodChannel.Result reply) {
        try {
            if (!available()) {
                reply.success("cancelled");
            } else if (verified == null) {
                reply.success("invalid");
            } else if (!activity.getPackageManager().canRequestPackageInstalls()) {
                reply.success("needsPermission");
            } else {
                grant = FileProvider.getUriForFile(activity, activity.getPackageName() + ".updates", verified);
                Intent intent = new Intent(Intent.ACTION_INSTALL_PACKAGE)
                        .setDataAndType(grant, "application/vnd.android.package-archive")
                        .putExtra(Intent.EXTRA_RETURN_RESULT, true)
                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                launch(intent, INSTALL, reply);
            }
        } catch (RuntimeException failure) {
            finishLaunchFailure(reply);
        }
    }

    private void launch(Intent intent, int code, MethodChannel.Result reply) {
        List<ResolveInfo> handlers = activity.getPackageManager().queryIntentActivities(intent,
                PackageManager.MATCH_DEFAULT_ONLY | PackageManager.MATCH_SYSTEM_ONLY);
        if (handlers.isEmpty()) {
            finishLaunchFailure(reply);
            return;
        }
        var target = handlers.get(0).activityInfo;
        intent.setClassName(target.packageName, target.name);
        pending = reply;
        request = code;
        activity.startActivityForResult(intent, code);
    }

    private void clear() {
        pending = null;
        request = 0;
        if (grant != null) {
            activity.revokeUriPermission(grant, Intent.FLAG_GRANT_READ_URI_PERMISSION);
            grant = null;
        }
    }

    private void finishLaunchFailure(MethodChannel.Result reply) {
        clear();
        reply.success("unavailable");
    }

    boolean result(int code, int result) {
        if (pending == null || request != code) return false;
        MethodChannel.Result reply = pending;
        clear();
        if (code == SETTINGS) {
            try {
                reply.success(activity.getPackageManager().canRequestPackageInstalls() ? "authorized" : "denied");
            } catch (RuntimeException failure) {
                reply.success("unavailable");
            }
        } else {
            // Self-replacement normally kills this process. Never claim an upgrade
            // on the strength of an Activity result; read installed identity on startup.
            reply.success(result == Activity.RESULT_CANCELED ? "cancelled" : "unavailable");
        }
        return true;
    }
}
