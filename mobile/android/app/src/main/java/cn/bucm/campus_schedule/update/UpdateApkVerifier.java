package cn.bucm.campus_schedule.update;

import android.content.Context;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.content.pm.Signature;
import android.os.Build;
import androidx.core.content.pm.PackageInfoCompat;
import java.io.File;
import java.io.FileInputStream;
import java.security.NoSuchAlgorithmException;
import java.security.MessageDigest;
import java.util.Map;

/** Resolve and verify private files without accepting caller-supplied paths. */
public final class UpdateApkVerifier {
    private UpdateApkVerifier() {}

    @SuppressWarnings("deprecation")
    public static int signingFlags() {
        return Build.VERSION.SDK_INT >= 28
                ? PackageManager.GET_SIGNING_CERTIFICATES : PackageManager.GET_SIGNATURES;
    }

    @SuppressWarnings("deprecation")
    public static String signer(PackageInfo info) throws NoSuchAlgorithmException {
        Signature[] signatures = Build.VERSION.SDK_INT >= 28
                ? info.signingInfo.getApkContentsSigners() : info.signatures;
        if (signatures == null || signatures.length != 1) throw new IllegalStateException();
        return hex(MessageDigest.getInstance("SHA-256").digest(signatures[0].toByteArray()));
    }

    private static String hex(byte[] digest) {
        StringBuilder value = new StringBuilder();
        for (byte b : digest) value.append(Integer.toHexString((b & 255) + 256).substring(1));
        return value.toString();
    }

    public static File verifiedFile(Context context, Map<?, ?> args, boolean install) {
        if (!(args.get("sha256") instanceof String sha) || !sha.matches("[a-f0-9]{64}")
                || !(args.get("environment") instanceof String env)
                || !(env.equals("production") || env.equals("test"))
                || !(args.get("build") instanceof String build)
                || !(build.equals("debug") || build.equals("release"))
                || !(args.get("size") instanceof Integer size) || size <= 0 || size > 1073741824
                || !(args.get("code") instanceof Integer code) || code <= 0
                || !(args.get("minSdk") instanceof Integer sdk) || sdk > Build.VERSION.SDK_INT
                || !(args.get("version") instanceof String version)) return null;
        try {
            File root = context.getCacheDir().getCanonicalFile();
            File file = new File(root, "app-updates-v1/" + env + "-" + build + "/" + sha
                    + (install ? ".apk" : ".part.apk"));
            if (!file.equals(file.getCanonicalFile()) || !file.isFile() || file.length() != size) {
                return null;
            }
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            try (FileInputStream input = new FileInputStream(file)) {
                byte[] buffer = new byte[65536];
                int count, total = 0;
                while ((count = input.read(buffer)) != -1) {
                    total += count;
                    if (Thread.currentThread().isInterrupted() || total > size) return null;
                    digest.update(buffer, 0, count);
                }
                if (total != size || !sha.equals(hex(digest.digest()))) return null;
            }
            PackageManager pm = context.getPackageManager();
            PackageInfo apk = pm.getPackageArchiveInfo(file.getPath(), signingFlags());
            if (apk == null || apk.applicationInfo == null || Thread.currentThread().isInterrupted()) {
                return null;
            }
            PackageInfo installed = pm.getPackageInfo(context.getPackageName(), signingFlags());
            String certificate = signer(apk);
            boolean debug = (apk.applicationInfo.flags & ApplicationInfo.FLAG_DEBUGGABLE) != 0;
            if (install && (PackageInfoCompat.getLongVersionCode(installed) >= code
                    || debug != ((context.getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) != 0))) {
                return null;
            }
            return installed.packageName.equals(apk.packageName)
                    && version.equals(apk.versionName)
                    && PackageInfoCompat.getLongVersionCode(apk) == code
                    && apk.applicationInfo.minSdkVersion == sdk
                    && debug == build.equals("debug")
                    && certificate.equals(args.get("signer"))
                    && certificate.equals(signer(installed)) ? file : null;
        } catch (Exception invalid) {
            return null;
        }
    }
}
