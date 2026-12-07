namespace KiBunpro {
    /**
     * Command line entry point.
     */
    public class Application : Object {
        private static string? opt_base_url = null;
        private static string? opt_config_dir = null;
        private static bool opt_kindle = false;
        private static bool opt_desktop = false;
        private static int opt_width = 600;
        private static int opt_height = 800;
        private static int opt_font_size = 0;
        private static bool opt_version = false;

        private const OptionEntry[] OPTIONS = {
            { "base-url", 0, 0, OptionArg.STRING, ref opt_base_url,
                "Frontend API root (default https://api.bunpro.jp/api/frontend)", "URL" },
            { "config-dir", 0, 0, OptionArg.FILENAME, ref opt_config_dir,
                "Folder that holds settings.ini", "DIR" },
            { "kindle", 0, 0, OptionArg.NONE, ref opt_kindle,
                "Force Kindle mode (fullscreen, Kindle window title)", null },
            { "desktop", 0, 0, OptionArg.NONE, ref opt_desktop,
                "Force desktop mode even if a Kindle is detected", null },
            { "width", 0, 0, OptionArg.INT, ref opt_width,
                "Window width in desktop mode (default 600)", "PX" },
            { "height", 0, 0, OptionArg.INT, ref opt_height,
                "Window height in desktop mode (default 800)", "PX" },
            { "font-size", 0, 0, OptionArg.INT, ref opt_font_size,
                "Base font size in points", "PT" },
            { "version", 0, 0, OptionArg.NONE, ref opt_version,
                "Print the version and exit", null },
            { null }
        };

        /**
         * Picks the first non-empty value.
         *
         * @param values candidates in order of priority
         * @return the first value that is neither null nor empty, or ""
         */
        private static string first_set (string?[] values) {
            foreach (unowned string? value in values) {
                if (value != null && value.strip () != "") {
                    return value.strip ();
                }
            }
            return "";
        }

        /**
         * Parses options, loads settings and runs the GTK main loop.
         *
         * Base URL priority: --base-url, then $KIBUNPRO_BASE_URL, then
         * base_url in settings.ini, then the real Bunpro API.
         *
         * @param args command line arguments
         * @return exit status
         */
        public static int main (string[] args) {
            // First, so that threads are set up before GLib is used.
            HttpClient.global_init ();

            var context = new OptionContext ("- Bunpro grammar reviews for Kindle");
            context.add_main_entries (OPTIONS, null);
            context.add_group (Gtk.get_option_group (true));
            try {
                context.parse (ref args);
            } catch (OptionError e) {
                stderr.printf ("%s\nRun '%s --help' to see the options.\n", e.message, args[0]);
                return 1;
            }
            if (opt_version) {
                stdout.printf ("KiBunpro %s\n", VERSION);
                return 0;
            }

            Gtk.init (ref args);

            bool kindle = !opt_desktop && (opt_kindle || Platform.detect_kindle ());
            var config = new Config (opt_config_dir ?? Config.default_directory ());
            config.load ();

            int font_size = opt_font_size > 0 ? opt_font_size
                : config.font_size > 0 ? config.font_size
                : kindle ? Platform.KINDLE_FONT_SIZE : Platform.DESKTOP_FONT_SIZE;
            Ui.apply_theme (font_size);

            string base_url = first_set ({
                opt_base_url,
                Environment.get_variable ("KIBUNPRO_BASE_URL"),
                config.base_url,
                BunproApi.DEFAULT_BASE_URL
            });
            var api = new BunproApi (new HttpClient (), base_url, config.api_key);

            var window = kindle
                ? new MainWindow (config, api, Platform.KINDLE_WINDOW_TITLE, 0, 0)
                : new MainWindow (config, api, "KiBunpro", opt_width, opt_height);
            window.start ();
            Gtk.main ();
            return 0;
        }
    }
}
