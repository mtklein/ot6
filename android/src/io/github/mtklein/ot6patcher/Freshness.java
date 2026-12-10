package io.github.mtklein.ot6patcher;

/**
 * Whether OT6.sfc is known to be this app's version, and whether opening the
 * app should write it.  Plain Java, so android/test/BpsTest.java runs it on
 * the host.  Android does not deliver the update broadcast that normally
 * rewrites OT6.sfc to an app it has stopped or put to sleep, so the screen
 * makes up for a missed one when it opens.
 */
public final class Freshness {
    private Freshness() {}

    /**
     * OT6.sfc is this version only when the last recorded write was this
     * version's and succeeded.  The screen says "not known" otherwise.
     */
    public static boolean current(String lastMessage, String lastVersion, boolean lastOk,
                                  String version) {
        return lastMessage != null && version.equals(lastVersion) && lastOk;
    }

    /**
     * Write OT6.sfc on opening: at most once per opening, never while other
     * work runs, and only when a folder is chosen, still granted, and OT6.sfc
     * is not known to be current.  After a failed attempt the screen shows
     * the failure and the button; nothing tries again until the next opening.
     */
    public static boolean writeOnOpen(boolean triedThisOpening, boolean busy, boolean hasFolder,
                                      boolean hasAccess, boolean current) {
        return !triedThisOpening && !busy && hasFolder && hasAccess && !current;
    }
}
