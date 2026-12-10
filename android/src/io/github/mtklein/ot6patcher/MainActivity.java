package io.github.mtklein.ot6patcher;

import android.app.Activity;
import android.content.Intent;
import android.content.SharedPreferences;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.View;
import android.view.WindowInsets;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import java.text.DateFormat;
import java.util.Date;

/**
 * Setup is one step: the player chooses the folder their FF3 (USA) ROM is
 * in; the app finds the ROM there by CRC32 and writes OT6.sfc beside it.
 * Picking the ROM file itself is the fallback.  Later: shows what was
 * written and offers to write it again.  Opening it writes OT6.sfc once when
 * it isn't known to be this version, as the update broadcast would have
 * (Android skips that broadcast for an app it has stopped or put to sleep).
 */
public final class MainActivity extends Activity {
    private static final int PICK_ROM = 1, PICK_FOLDER = 2;

    private LinearLayout box;
    // Static, so an activity recreated by a rotation sees work still running
    // and its outcome; `shown` is the activity on screen (UI thread only).
    private static volatile boolean busy;
    private static volatile String note;   // a picked file's check, shown above the state
    private static MainActivity shown;
    // This opening has had its one automatic write (kept across a rotation).
    private boolean autoTried;

    @Override
    protected void onCreate(Bundle saved) {
        super.onCreate(saved);
        // a rotation keeps this opening; state restored after an update does not
        autoTried = saved != null && saved.getBoolean("autoTried", false)
                && Patcher.version(this).equals(saved.getString("autoTriedVersion"));
        ScrollView scroll = new ScrollView(this);
        box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        int pad = dp(16);
        box.setPadding(pad, pad, pad, pad);
        scroll.addView(box);
        scroll.setOnApplyWindowInsetsListener(new View.OnApplyWindowInsetsListener() {
            @Override @SuppressWarnings("deprecation")
            public WindowInsets onApplyWindowInsets(View v, WindowInsets in) {
                v.setPadding(in.getSystemWindowInsetLeft(), in.getSystemWindowInsetTop(),
                        in.getSystemWindowInsetRight(), in.getSystemWindowInsetBottom());
                return in;
            }
        });
        setContentView(scroll);
    }

    @Override
    protected void onResume() {
        super.onResume();
        shown = this;
        render();
        writeOnOpen();
    }

    @Override
    protected void onSaveInstanceState(Bundle out) {
        super.onSaveInstanceState(out);
        out.putBoolean("autoTried", autoTried);
        out.putString("autoTriedVersion", Patcher.version(this));
    }

    /**
     * Once per opening, writes OT6.sfc if it isn't known to be this version
     * and the folder is still granted: the same write as the button.  A
     * failure is shown with the button; it is not retried until next time.
     */
    private void writeOnOpen() {
        String tree = Patcher.prefs(this).getString("tree", null);
        boolean go = Freshness.writeOnOpen(autoTried, busy, tree != null,
                tree != null && Patcher.hasTreeAccess(this, Uri.parse(tree)),
                Patcher.current(this));
        autoTried = true;
        if (go) write(true);
    }

    @Override
    protected void onPause() {
        if (shown == this) shown = null;
        super.onPause();
    }

    private int dp(int x) {
        return (int) (x * getResources().getDisplayMetrics().density + 0.5f);
    }

    private void text(String s, float size) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextSize(size);
        t.setPadding(0, 0, 0, dp(12));
        box.addView(t);
    }

    private void button(String label, View.OnClickListener onClick) {
        Button b = new Button(this);
        b.setText(label);
        b.setEnabled(!busy);
        b.setOnClickListener(onClick);
        box.addView(b);
    }

    private final View.OnClickListener pickRom = new View.OnClickListener() {
        @Override public void onClick(View v) {
            Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT);
            i.addCategory(Intent.CATEGORY_OPENABLE);
            i.setType("*/*");
            i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION
                    | Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION);
            startActivityForResult(i, PICK_ROM);
        }
    };

    private final View.OnClickListener pickFolder = new View.OnClickListener() {
        @Override public void onClick(View v) {
            Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT_TREE);
            i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION
                    | Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                    | Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION);
            startActivityForResult(i, PICK_FOLDER);
        }
    };

    private final View.OnClickListener writeAgain = new View.OnClickListener() {
        @Override public void onClick(View v) { write(false); }
    };

    private void render() {
        box.removeAllViews();
        SharedPreferences p = Patcher.prefs(this);
        String v = Patcher.version(this);
        text(getApplicationInfo().loadLabel(getPackageManager()) + " v" + v, 22);
        if (busy) text("Working…", 16);
        if (note != null) text(note, 16);
        String tree = p.getString("tree", null);
        if (tree == null) {
            text("This app makes OT6.sfc from your own Final Fantasy III (USA) v1.0 ROM,"
                    + " in the same folder, and rewrites it after every update, keeping the"
                    + " name so your saves carry over. Your ROM is only read, never changed."
                    + "\n\nChoose the folder your ROM is in (for RetroArch, one its playlist"
                    + " scans); the app finds the ROM there.", 16);
            button("Choose ROM folder", pickFolder);
            return;
        }
        Uri treeUri = Uri.parse(tree);
        StringBuilder s = new StringBuilder();
        s.append("Folder: ").append(Patcher.nameOf(this, treeUri, true))
         .append("\nROM: ").append(p.getString("sourceName", "not found yet"))
         .append("\nThis app carries OT6 v").append(v).append('.');
        if (!Patcher.hasTreeAccess(this, treeUri))
            s.append("\n\nThe app no longer has access to this folder; choose it again.");
        String last = p.getString("lastMessage", null);
        if (last != null)
            s.append("\n\nLast write (")
             .append(DateFormat.getDateTimeInstance().format(new Date(p.getLong("lastTime", 0))))
             .append("):\n").append(last);
        if (!Patcher.current(this))
            s.append("\n\nOT6.sfc is not known to be v").append(v).append(" yet.");
        text(s.toString(), 16);
        button("Write OT6.sfc again", writeAgain);
        button("Choose another folder", pickFolder);
        button("Pick the ROM file instead", pickRom);
    }

    private void background(final Runnable work) {
        if (busy) return;
        busy = true;
        render();
        final Handler ui = new Handler(Looper.getMainLooper());
        new Thread(new Runnable() {
            @Override public void run() {
                try {
                    work.run();
                } catch (Throwable t) {   // never a crash, and never silent
                    android.util.Log.e(Patcher.TAG, "work failed", t);
                    note = "OT6 Patcher could not finish that: " + t + ". Try again.";
                } finally {
                    ui.post(new Runnable() {
                        @Override public void run() {
                            busy = false;
                            if (shown != null) shown.render();
                        }
                    });
                }
            }
        }, "ot6-work").start();
    }

    /** The write, in the background; on opening, only if still needed then. */
    private void write(final boolean onOpening) {
        note = null;
        final android.content.Context app = getApplicationContext();
        background(new Runnable() {
            @Override public void run() {
                if (onOpening) Patcher.writeIfStale(app);
                else Patcher.write(app);
            }
        });
    }

    /** Takes a persistable grant; on failure says so and returns false. */
    private boolean keep(Uri uri, int flags) {
        try {
            getContentResolver().takePersistableUriPermission(uri, flags);
            return true;
        } catch (RuntimeException e) {
            note = "Android would not let OT6 Patcher keep access to that choice (" + e
                    + "). Try again, or choose a different place.";
            render();
            return false;
        }
    }

    @Override
    protected void onActivityResult(int request, int result, Intent data) {
        if (result != RESULT_OK || data == null || data.getData() == null) return;
        final Uri uri = data.getData();
        if (request == PICK_FOLDER) {
            if (!keep(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION
                    | Intent.FLAG_GRANT_WRITE_URI_PERMISSION)) return;
            // a new folder: find the ROM in it afresh
            Patcher.prefs(this).edit().putString("tree", uri.toString())
                    .remove("source").remove("sourceName").apply();
            Patcher.keepOnlyCurrentGrants(this);
            write(false);
        } else if (request == PICK_ROM) {
            if (!keep(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)) return;
            final String name = Patcher.nameOf(this, uri, false);
            final android.content.Context app = getApplicationContext();
            note = null;
            background(new Runnable() {
                @Override public void run() { useRomFile(app, uri, name); }
            });
        }
    }

    /** The fallback: a ROM picked by hand, kept only if it is the one the patch expects. */
    private static void useRomFile(android.content.Context c, Uri uri, String name) {
        boolean kept = false;
        try {
            if (RomScan.isOutput(name)) {
                note = name + " is the file OT6 Patcher writes, not a ROM it can read from."
                        + " Pick your Final Fantasy III ROM.";
                return;
            }
            Bps.Info info = Bps.read(Patcher.bundledPatch(c));
            Bps.source(Patcher.readAll(c.getContentResolver(), uri), info);
            Patcher.prefs(c).edit().putString("source", uri.toString())
                    .putString("sourceName", name).apply();
            kept = true;
            Patcher.keepOnlyCurrentGrants(c);
            Patcher.write(c);
        } catch (Bps.BpsException e) {
            note = name + " can't be used: " + e.getMessage() + ".";
        } catch (Exception e) {
            note = name + " could not be read: " + e;
        } finally {
            if (!kept && !uri.toString().equals(Patcher.prefs(c).getString("source", null))) {
                try {
                    c.getContentResolver().releasePersistableUriPermission(uri,
                            Intent.FLAG_GRANT_READ_URI_PERMISSION);
                } catch (RuntimeException ignored) {
                    // never held
                }
            }
        }
    }
}
