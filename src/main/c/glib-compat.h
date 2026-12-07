/*
 * GLib compatibility macros for the Kindle.
 *
 * The Kindle firmware ships GLib 2.29, but current valac writes C code that
 * uses a few macros added to GLib later. None of them changes what the code
 * does at runtime, so on old GLib they are defined as no-ops here. On a
 * current GLib this header changes nothing.
 *
 * Meson force-includes this file (-include) in every C file valac generates.
 */
#ifndef KIBUNPRO_GLIB_COMPAT_H
#define KIBUNPRO_GLIB_COMPAT_H

#include <glib.h>

/* g_autoptr () support (GLib 2.44); KiBunpro's C code never uses it. */
#ifndef G_DEFINE_AUTOPTR_CLEANUP_FUNC
#define G_DEFINE_AUTOPTR_CLEANUP_FUNC(TypeName, func)
#endif
#ifndef G_DEFINE_AUTO_CLEANUP_CLEAR_FUNC
#define G_DEFINE_AUTO_CLEANUP_CLEAR_FUNC(TypeName, func)
#endif
#ifndef G_DEFINE_AUTO_CLEANUP_FREE_FUNC
#define G_DEFINE_AUTO_CLEANUP_FREE_FUNC(TypeName, func, none)
#endif

/* Compiler hints (GLib 2.58 and 2.60). */
#ifndef G_GNUC_NO_INLINE
#define G_GNUC_NO_INLINE __attribute__ ((noinline))
#endif
#ifndef G_GNUC_FALLTHROUGH
#define G_GNUC_FALLTHROUGH
#endif

/* GKeyFile became reference counted in GLib 2.32. */
#if !GLIB_CHECK_VERSION (2, 32, 0)
#define g_key_file_unref g_key_file_free
#endif

#endif /* KIBUNPRO_GLIB_COMPAT_H */
