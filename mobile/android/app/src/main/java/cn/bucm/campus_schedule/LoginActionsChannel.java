package cn.bucm.campus_schedule;

import android.Manifest;
import android.app.Activity;
import android.content.pm.PackageManager;
import android.os.Build;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import java.util.concurrent.Executor;

/** A pending image belongs only to the activity requesting legacy gallery access. */
final class LoginActionsChannel implements MethodChannel.MethodCallHandler {
    private static final int REQUEST_CODE_SAVE_QR = 4102;
    private final Activity activity;
    private final Executor worker;
    private byte[] pendingQrBytes;
    private MethodChannel.Result pendingQrReply;

    LoginActionsChannel(Activity activity, Executor worker) {
        this.activity = activity;
        this.worker = worker;
    }

    @Override
    public void onMethodCall(MethodCall call, MethodChannel.Result reply) {
        switch (call.method) {
            case "saveQrImage" -> {
                Object rawBytes = call.argument("bytes");
                byte[] bytes = rawBytes instanceof byte[] ? (byte[]) rawBytes : null;
                try {
                    CampusLoginActions.validatePng(bytes);
                } catch (IllegalArgumentException ignored) {
                    reply.error("QR_INVALID", "当前二维码无效，请刷新后重试", null);
                    return;
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q
                        || activity.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE)
                                == PackageManager.PERMISSION_GRANTED) {
                    saveQrToGallery(bytes, reply);
                } else if (pendingQrReply != null) {
                    reply.error("QR_SAVE_BUSY", "正在保存二维码，请稍候", null);
                } else {
                    pendingQrBytes = bytes;
                    pendingQrReply = reply;
                    activity.requestPermissions(
                        new String[] {Manifest.permission.WRITE_EXTERNAL_STORAGE},
                        REQUEST_CODE_SAVE_QR
                    );
                }
            }
            case "availableScanClients" ->
                reply.success(CampusLoginActions.availableScanClients(activity.getPackageManager()));
            case "launchScanClient" -> {
                Object rawClient = call.argument("client");
                String client = rawClient instanceof String ? (String) rawClient : null;
                try {
                    reply.success(CampusLoginActions.launchScanClient(activity, client));
                } catch (IllegalArgumentException ignored) {
                    reply.error("UNTRUSTED_CLIENT", "不支持拉起该应用", null);
                }
            }
            default -> reply.notImplemented();
        }
    }

    private void saveQrToGallery(byte[] bytes, MethodChannel.Result reply) {
        worker.execute(() -> {
            try {
                CampusLoginActions.savePng(activity, bytes);
                activity.runOnUiThread(() -> reply.success(true));
            } catch (Exception ignored) {
                activity.runOnUiThread(() -> reply.error("QR_SAVE_FAILED", "无法保存二维码到系统相册", null));
            }
        });
    }

    void discardPendingQr() {
        pendingQrBytes = null;
        pendingQrReply = null;
    }

    void onPermissionResult(int requestCode, int[] grantResults) {
        if (requestCode != REQUEST_CODE_SAVE_QR) {
            return;
        }
        final byte[] bytes = pendingQrBytes;
        final MethodChannel.Result reply = pendingQrReply;
        discardPendingQr();
        if (reply == null) {
            return;
        }
        boolean granted = grantResults.length > 0
                && grantResults[0] == PackageManager.PERMISSION_GRANTED
                && activity.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE)
                        == PackageManager.PERMISSION_GRANTED;
        if (!granted || bytes == null) {
            reply.error(
                "QR_PERMISSION_DENIED",
                "未获得相册写入权限，无法保存二维码；也可使用另一台设备直接扫码。",
                null
            );
            return;
        }
        saveQrToGallery(bytes, reply);
    }
}
