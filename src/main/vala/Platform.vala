/**
 * Differences between running on a Kindle and on a desktop computer.
 */
namespace KiBunpro.Platform {
    /**
     * Window title understood by the Kindle window manager.
     *
     * The Kindle WM places windows according to a title of the form
     * L:<layer>_N:<name>_ID:<id>_PC:<flags>. This is the format used by the
     * KindleModding GTK tutorial: an application-layer window that covers
     * the screen.
     */
    public const string KINDLE_WINDOW_TITLE = "L:A_N:application_ID:io.github.kibunpro_PC:T";

    /** Default base font size in points on the Kindle. */
    public const int KINDLE_FONT_SIZE = 9;

    /** Default base font size in points on the desktop. */
    public const int DESKTOP_FONT_SIZE = 12;

    /**
     * Detects a Kindle by looking for the lipc tools of its firmware.
     *
     * @return true when running on a Kindle
     */
    public bool detect_kindle () {
        return FileUtils.test ("/usr/bin/lipc-get-prop", FileTest.EXISTS);
    }
}
