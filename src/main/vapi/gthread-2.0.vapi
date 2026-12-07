/*
 * Binding for the one gthread-2.0 function KiBunpro needs.
 *
 * GLib before 2.32 (the Kindle has 2.29) keeps g_thread_init () in
 * libgthread and requires it to be called before threads are used. On newer
 * GLib it is a deprecated no-op. glib.h declares it in both cases, so the
 * declaration here only tells valac about it.
 */
[CCode (cheader_filename = "glib.h")]
namespace GThreadCompat {
    /**
     * Initializes the GLib thread system.
     *
     * @param vtable must be null
     */
    [CCode (cname = "g_thread_init")]
    public void init (void* vtable);
}
