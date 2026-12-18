package cn.bucm.campus_schedule;

import android.app.Activity;
import android.net.Uri;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import java.util.List;
import java.util.Map;
import java.util.concurrent.Executor;
import java.util.concurrent.atomic.AtomicLong;
import java.util.function.Consumer;

/** One credential generation covers both explicit deletion and school logout. */
final class CredentialChannel implements MethodChannel.MethodCallHandler {
    private final Activity activity;
    private final Executor worker;
    private final CampusCredentialStore credentials;
    private final AtomicLong credentialGeneration = new AtomicLong();
    private final AtomicLong teachingGeneration = new AtomicLong();
    private volatile long recoveryForegroundGeneration;
    private boolean recoveryResumed;

    CredentialChannel(Activity activity, Executor worker) {
        this.activity = activity;
        this.worker = worker;
        credentials = new CampusCredentialStore(activity);
    }

    void setForeground(boolean foreground) {
        recoveryResumed = foreground;
        if (!foreground) recoveryForegroundGeneration++;
    }

    void clear(Runnable onInvalidated, Consumer<Boolean> onCleared) {
        credentialGeneration.incrementAndGet();
        teachingGeneration.incrementAndGet();
        onInvalidated.run();
        worker.execute(() -> {
            boolean cleared;
            try {
                credentials.clear();
                cleared = true;
            } catch (Exception ignored) {
                cleared = false;
            }
            boolean result = cleared;
            activity.runOnUiThread(() -> onCleared.accept(result));
        });
    }

    @Override
    public void onMethodCall(MethodCall call, MethodChannel.Result reply) {
        switch (call.method) {
            case "save" -> {
                teachingGeneration.incrementAndGet();
                final long generation = credentialGeneration.get();
                final String account = call.argument("account");
                final String password = call.argument("password");
                worker.execute(() -> {
                    if (generation != credentialGeneration.get()) {
                        activity.runOnUiThread(() -> reply.error("CREDENTIAL_STALE", "登录状态已变更，未保存校园账号密码", null));
                        return;
                    }
                    try {
                        credentials.save(account, password);
                        if (generation != credentialGeneration.get()) {
                            try {
                                credentials.clear();
                            } catch (Exception ignored) {
                            }
                            activity.runOnUiThread(() -> reply.error("CREDENTIAL_STALE", "登录状态已变更，未保存校园账号密码", null));
                            return;
                        }
                        activity.runOnUiThread(() -> reply.success(null));
                    } catch (Exception ignored) {
                        activity.runOnUiThread(() -> reply.error("CREDENTIAL_SAVE", "无法保存校园账号密码", null));
                    }
                });
            }
            case "clear" -> clear(() -> {}, cleared -> {
                if (cleared) reply.success(null);
                else reply.error("CREDENTIAL_CLEAR", "无法清除保存的校园账号密码", null);
            });
            case "hasSaved" -> worker.execute(() -> {
                boolean saved = credentials.hasSaved();
                activity.runOnUiThread(() -> reply.success(saved));
            });
            case "teachingConsent" -> worker.execute(() -> {
                long generation = teachingGeneration.get();
                try {
                    boolean saved = credentials.hasSaved();
                    boolean enabled = saved && credentials.teachingEnabled();
                    activity.runOnUiThread(() -> reply.success(generation == teachingGeneration.get()
                            ? Map.of("hasSaved", saved, "enabled", enabled, "generation", generation)
                            : null));
                } catch (Exception ignored) {
                    activity.runOnUiThread(() -> reply.success(null));
                }
            });
            case "setTeachingConsent" -> {
                Object enabled = call.argument("enabled");
                long generation = teachingGeneration.get();
                if (!(enabled instanceof Boolean) || !matchesGeneration(call, generation)
                        || (Boolean.TRUE.equals(enabled) && !recoveryResumed)) {
                    reply.success(false);
                    return;
                }
                final long next = teachingGeneration.incrementAndGet();
                final long foreground = recoveryForegroundGeneration;
                worker.execute(() -> {
                    boolean updated = false;
                    try {
                        if (next == teachingGeneration.get()
                                && (!(Boolean) enabled || foreground == recoveryForegroundGeneration)) {
                            updated = credentials.setTeachingEnabled((Boolean) enabled);
                        }
                    } catch (Exception ignored) {
                        // Surface a failed change without exporting storage errors.
                    }
                    boolean success = updated;
                    activity.runOnUiThread(() -> reply.success(success && next == teachingGeneration.get()));
                });
            }
            case "takeForRecovery" -> {
                final Object address = call.argument("address");
                final Object target = call.argument("target");
                final long consent = teachingGeneration.get();
                final boolean teaching = "teachingQuery".equals(target);
                boolean allowed = teaching
                        ? matchesGeneration(call, consent) && TeachingConsent.allows(address, call.argument("purpose"))
                        : allowsCredentialRecovery(address, target);
                if (!recoveryResumed || !allowed) {
                    reply.success(null);
                    return;
                }
                final long generation = credentialGeneration.get();
                final long foregroundGeneration = recoveryForegroundGeneration;
                worker.execute(() -> {
                    CampusCredentialStore.Credentials saved = null;
                    if (generation == credentialGeneration.get()
                            && (!teaching || consent == teachingGeneration.get())
                            && foregroundGeneration == recoveryForegroundGeneration) {
                        try {
                            saved = credentials.read(teaching);
                        } catch (Exception ignored) {
                            // Leave the official login form available on storage failure.
                        }
                    }
                    CampusCredentialStore.Credentials result = saved;
                    activity.runOnUiThread(() -> {
                        if (result == null || !recoveryResumed
                                || (teaching && consent != teachingGeneration.get())
                                || foregroundGeneration != recoveryForegroundGeneration
                                || generation != credentialGeneration.get()) {
                            reply.success(null);
                            return;
                        }
                        reply.success(Map.of("account", result.account, "password", result.password));
                    });
                });
            }
            default -> reply.notImplemented();
        }
    }

    private static boolean matchesGeneration(MethodCall call, long generation) {
        Object value = call.argument("generation");
        return (value instanceof Integer || value instanceof Long)
                && ((Number) value).longValue() == generation;
    }

    private static boolean allowsCredentialRecovery(Object address, Object target) {
        final String serviceHost;
        if ("classroom".equals(target)) {
            serviceHost = "qhz.bucm.edu.cn";
        } else if ("library".equals(target)) {
            serviceHost = "kjyy.bucm.edu.cn";
        } else {
            return false;
        }
        if (!(address instanceof String)) return false;
        Uri cas = Uri.parse((String) address);
        if (!isExactHttpsHost(cas, "cas.bucm.edu.cn")) return false;
        String path = cas.getPath();
        if (path == null || !path.matches("^/+cas/+login/?$")) return false;
        List<String> services = cas.getQueryParameters("service");
        return services.size() == 1 && isExactHttpsHost(Uri.parse(services.get(0)), serviceHost);
    }

    private static boolean isExactHttpsHost(Uri uri, String host) {
        String authority = uri.getEncodedAuthority();
        return "https".equals(uri.getScheme()) && authority != null
                && (host.equalsIgnoreCase(authority) || (host + ":443").equalsIgnoreCase(authority));
    }
}
