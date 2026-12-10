package io.github.mtklein.ot6patcher;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.util.Log;

/**
 * After every update of this app (MY_PACKAGE_REPLACED), writes the new OT6.sfc,
 * silently: the result is in the app's settings and logcat, shown when it's next opened.
 * Android does not deliver the broadcast to an app it has stopped or put to
 * sleep; then MainActivity writes OT6.sfc when it next opens.
 */
public final class UpdateReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        if (!Intent.ACTION_MY_PACKAGE_REPLACED.equals(intent.getAction())) return;
        final Context c = context.getApplicationContext();
        final PendingResult pending = goAsync();
        try {
            Log.i(Patcher.TAG, "MY_PACKAGE_REPLACED: writing OT6.sfc for v" + Patcher.version(c));
            new Thread(new Runnable() {
                @Override public void run() {
                    try {
                        Patcher.write(c);
                    } catch (Throwable t) {   // write records its own; this is the last resort
                        Patcher.recordFailure(c, t);
                    } finally {
                        pending.finish();
                    }
                }
            }, "ot6-update").start();
        } catch (Throwable t) {   // the thread never started
            Patcher.recordFailure(c, t);
            pending.finish();
        }
    }
}
