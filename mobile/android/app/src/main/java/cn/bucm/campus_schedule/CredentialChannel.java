package cn.bucm.campus_schedule;

import android.app.Activity;
import android.net.Uri;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import java.util.List;
import java.util.Map;
import java.util.concurrent.Executor;
import java.util.concurrent.atomic.AtomicLong;
import java.util.function.BooleanSupplier;
import java.util.function.Consumer;

/** One credential generation covers both explicit deletion and school logout. */
final class CredentialChannel implements MethodChannel.MethodCallHandler {
    private final Activity activity;
    private final Executor worker;
    private final CampusCredentialStore credentials;
    private static final AtomicLong credentialGeneration = new AtomicLong();
    private static final AtomicLong teachingGeneration = new AtomicLong();
    private volatile long recoveryForegroundGeneration;
    private volatile boolean recoveryResumed;
    private String pendingReservation;
    private BooleanSupplier pendingGuard;

    CredentialChannel(Activity activity, Executor worker) {
        this.activity = activity;
        this.worker = worker;
        credentials = CampusCredentialStore.get(activity);
    }

    void setForeground(boolean foreground) {
        recoveryResumed = foreground;
        if (!foreground) {
            recoveryForegroundGeneration++;
            pendingReservation = null;
        }
    }

    private BooleanSupplier foregroundGuard() {
        return foregroundGuard(credentialGeneration.get());
    }

    private BooleanSupplier foregroundGuard(long generation) {
        long foreground = recoveryForegroundGeneration;
        return () -> recoveryResumed && generation == credentialGeneration.get()
                && foreground == recoveryForegroundGeneration;
    }

    // Only attest to the store outcome for this generation. In particular,
    // a stale reply alone cannot tell Dart whether the write took place.
    private void staleSave(MethodChannel.Result reply, long generation, String outcome) {
        reply.error("CREDENTIAL_STALE", "登录状态已变更",
                generation == credentialGeneration.get() ? outcome : null);
    }

    void clear(Runnable onInvalidated, Consumer<Boolean> onCleared) {
        credentialGeneration.incrementAndGet();
        teachingGeneration.incrementAndGet();
        pendingReservation = null;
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
                if (!recoveryResumed) {
                    reply.error("CREDENTIAL_STALE", "登录状态已变更，未保存校园账号密码", "notStarted");
                    return;
                }
                long generation = credentialGeneration.incrementAndGet();
                teachingGeneration.incrementAndGet();
                pendingReservation = null;
                BooleanSupplier current = foregroundGuard(generation);
                final String account = call.argument("account");
                final String password = call.argument("password");
                worker.execute(() -> {
                    if (!current.getAsBoolean()) {
                        activity.runOnUiThread(() -> staleSave(reply, generation, "notStarted"));
                        return;
                    }
                    try {
                        credentials.save(account, password, current);
                        // save returns only after sync and exact record read-back.
                        activity.runOnUiThread(() -> {
                            if (current.getAsBoolean()) reply.success(null);
                            else staleSave(reply, generation, "verified");
                        });
                    } catch (Exception ignored) {
                        activity.runOnUiThread(() -> reply.error("CREDENTIAL_SAVE", "无法保存校园账号密码", null));
                    }
                });
            }
            case "clear" -> clear(() -> {}, cleared -> {
                if (cleared) reply.success(null);
                else reply.error("CREDENTIAL_CLEAR", "无法清除保存的校园账号密码", null);
            });
            case "hasSaved", "hasReadySaved" -> worker.execute(() -> {
                boolean saved = credentials.hasSaved("hasReadySaved".equals(call.method));
                activity.runOnUiThread(() -> reply.success(saved));
            });
            case "teachingConsent" -> worker.execute(() -> {
                long generation = teachingGeneration.get();
                try {
                    boolean saved = credentials.hasSaved(Boolean.TRUE.equals(call.argument("requireReady")));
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
                BooleanSupplier foreground = foregroundGuard();
                BooleanSupplier current = () -> foreground.getAsBoolean()
                        && (!teaching || consent == teachingGeneration.get());
                worker.execute(() -> {
                    CampusCredentialStore.Credentials saved = null;
                    if (current.getAsBoolean()) {
                        try {
                            saved = credentials.takeForRecovery(teaching, current);
                        } catch (Exception ignored) {
                            // Leave the official login form available on storage failure.
                        }
                    }
                    CampusCredentialStore.Credentials result = saved;
                    activity.runOnUiThread(() -> {
                        if (result == null || !current.getAsBoolean()) {
                            reply.success(null);
                            return;
                        }
                        pendingReservation = result.reservation;
                        pendingGuard = current;
                        reply.success(Map.of("account", result.account, "password", result.password,
                                "reservation", result.reservation));
                    });
                });
            }
            case "confirmRecovery", "releaseUnsubmitted" -> {
                Object reservation = call.argument("reservation");
                if (!recoveryResumed || pendingReservation == null
                        || !pendingReservation.equals(reservation)) {
                    reply.success(false);
                    return;
                }
                String pending = pendingReservation;
                pendingReservation = null;
                // Keep the original teaching grant and foreground generation through exit.
                BooleanSupplier current = pendingGuard;
                worker.execute(() -> {
                    try {
                        boolean confirmed = credentials.confirm(pending, current);
                        activity.runOnUiThread(() -> reply.success(confirmed && current.getAsBoolean()));
                    } catch (Exception ignored) {
                        activity.runOnUiThread(() -> reply.success(false));
                    }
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
