package io.github.jhj1848.falcon;

import android.app.Activity;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageInstaller;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;

import java.io.File;
import java.io.FileInputStream;
import java.io.OutputStream;
import java.lang.ref.WeakReference;
import java.security.MessageDigest;
import java.util.UUID;

/** Sideload channel only. Invoked with AndroidRuntime.getActivity() after a user click. */
public final class FalconInstaller {
    private static volatile String state = "idle";
    private static volatile int progress;
    private static WeakReference<Activity> owner = new WeakReference<>(null);
    private static File archive;
    private static String digest;
    private static int target;
    private static BroadcastReceiver receiver;

    private FalconInstaller() {}
    public static String status() { return state; }
    public static int percent() { return progress; }

    public static synchronized void begin(Activity activity, String path, String sha, int build) {
        if ("staging".equals(state) || "waiting".equals(state)) return;
        progress = 0;
        try {
            File dir = new File(activity.getFilesDir(), "delivery").getCanonicalFile();
            File file = new File(path).getCanonicalFile();
            if (!sha.matches("[0-9a-f]{64}") || !file.getParentFile().equals(dir)
                    || !file.getName().equals(sha + ".pkg") || !file.isFile()
                    || file.length() < 1 || file.length() > 2147483648L) {
                state = "digest";
                return;
            }
            owner = new WeakReference<>(activity);
            archive = file;
            digest = sha;
            target = build;
            if (Build.VERSION.SDK_INT >= 26 && !activity.getPackageManager().canRequestPackageInstalls()) {
                state = "permission";
                activity.runOnUiThread(() -> {
                    try {
                        activity.startActivity(new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:" + activity.getPackageName())));
                    } catch (RuntimeException failure) { state = "denied"; }
                });
                return;
            }
            start(activity);
        } catch (Exception failure) { state = "write"; }
    }

    public static synchronized void resumeInstall() {
        if (!"permission".equals(state)) return;
        Activity activity = owner.get();
        if (activity == null || (Build.VERSION.SDK_INT >= 26
                && !activity.getPackageManager().canRequestPackageInstalls())) {
            state = "denied";
            return;
        }
        start(activity);
    }

    private static void start(Activity activity) {
        state = "staging";
        new Thread(() -> install(activity.getApplicationContext()), "FalconPackage").start();
    }

    private static synchronized void finish(Context context, String result) {
        if (receiver != null) {
            try { context.unregisterReceiver(receiver); } catch (IllegalArgumentException ignored) {}
            receiver = null;
        }
        state = result;
    }

    private static PendingIntent callback(Context context, int session) {
        final String action = context.getPackageName() + ".INSTALL." + UUID.randomUUID();
        receiver = new BroadcastReceiver() {
            @Override public void onReceive(Context here, Intent result) {
                if (!action.equals(result.getAction())
                        || result.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1) != session) return;
                int code = result.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE);
                switch (code) {
                    case PackageInstaller.STATUS_PENDING_USER_ACTION:
                        Intent confirm = result.getParcelableExtra(Intent.EXTRA_INTENT);
                        Activity activity = owner.get();
                        if (activity == null || confirm == null) { finish(here, "denied"); return; }
                        // The operating system owns the final install consent dialog.
                        try { activity.startActivity(confirm); }
                        catch (RuntimeException failure) { finish(here, "denied"); }
                        break;
                    case PackageInstaller.STATUS_SUCCESS: finish(here, "installed"); break;
                    case PackageInstaller.STATUS_FAILURE_CONFLICT: finish(here, "conflict"); break;
                    case PackageInstaller.STATUS_FAILURE_STORAGE: finish(here, "space"); break;
                    case PackageInstaller.STATUS_FAILURE_ABORTED: finish(here, "cancelled"); break;
                    case PackageInstaller.STATUS_FAILURE_BLOCKED: finish(here, "denied"); break;
                    default: finish(here, "install");
                }
            }
        };
        android.content.IntentFilter filter = new android.content.IntentFilter(action);
        if (Build.VERSION.SDK_INT >= 33)
            context.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED);
        else context.registerReceiver(receiver, filter);
        // Session.commit must be allowed to supply EXTRA_STATUS on modern Android.
        int flags = PendingIntent.FLAG_CANCEL_CURRENT;
        if (Build.VERSION.SDK_INT >= 31) flags |= PendingIntent.FLAG_MUTABLE;
        return PendingIntent.getBroadcast(context, session,
                new Intent(action).setPackage(context.getPackageName()), flags);
    }

    private static void install(Context context) {
        PackageManager pm = context.getPackageManager();
        PackageInstaller installer = pm.getPackageInstaller();
        int id = -1;
        boolean committed = false;
        try {
            if (target <= pm.getPackageInfo(context.getPackageName(), 0).versionCode) {
                finish(context, "version");
                return;
            }
            long bytes = archive.length();
            PackageInstaller.SessionParams params =
                    new PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL);
            params.setAppPackageName(context.getPackageName());
            params.setSize(bytes);
            if (Build.VERSION.SDK_INT >= 31)
                params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_REQUIRED);
            id = installer.createSession(params);
            try (PackageInstaller.Session session = installer.openSession(id)) {
                MessageDigest hash = MessageDigest.getInstance("SHA-256");
                try (FileInputStream src = new FileInputStream(archive);
                        OutputStream dest = session.openWrite("base.apk", 0, bytes)) {
                    byte[] buf = new byte[128 * 1024];
                    long count = 0;
                    int n;
                    while ((n = src.read(buf)) != -1) {
                        dest.write(buf, 0, n);
                        hash.update(buf, 0, n);
                        count += n;
                        progress = (int)(100L * count / bytes);
                    }
                    session.fsync(dest);
                }
                StringBuilder actual = new StringBuilder();
                for (byte b : hash.digest()) {
                    actual.append(Character.forDigit((b & 0xff) >>> 4, 16));
                    actual.append(Character.forDigit(b & 15, 16));
                }
                if (!digest.equals(actual.toString())) {
                    finish(context, "digest");
                    return;
                }
                PendingIntent intent = callback(context, id);
                state = "waiting";
                session.commit(intent.getIntentSender());
                committed = true;
            }
        } catch (SecurityException blocked) { finish(context, "denied"); }
        catch (Exception failure) { finish(context, "install"); }
        finally {
            if (!committed && id >= 0) {
                try { installer.abandonSession(id); } catch (RuntimeException ignored) {}
            }
        }
    }
}
