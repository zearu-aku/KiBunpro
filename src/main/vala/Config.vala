namespace KiBunpro {
    /**
     * User settings, stored in an INI file (settings.ini).
     *
     * On the desktop the file lives in ~/.config/kibunpro; on the Kindle the
     * launcher points --config-dir to the extension folder, so the file can
     * also be edited over USB.
     */
    public class Config : Object {
        private const string GROUP = "bunpro";
        private const string UI_GROUP = "ui";

        /** Bunpro API token. */
        public string api_key = "";
        /** Frontend API root; empty means the default. */
        public string base_url = "";
        /** Base font size in points; 0 means the platform default. */
        public int font_size = 0;
        /** Whether the review screen shows the Hints button. */
        public bool show_hints = true;
        /**
         * Whether reviews are done from a downloaded copy, so that they
         * work without Wi-Fi (see ReviewCache).
         */
        public bool offline_mode = true;
        /** Which reviews Review starts (the menu next to it). */
        public ReviewFilter review_filter = ReviewFilter.ALL;
        /** What Learn teaches (the menu next to it). */
        public LearnKind learn_kind = LearnKind.GRAMMAR;

        /** Full path of the settings file. */
        public string path;

        /**
         * @param directory folder that holds settings.ini
         */
        public Config (string directory) {
            path = Path.build_filename (directory, "settings.ini");
        }

        /**
         * Returns the default settings folder for the desktop.
         *
         * @return $KIBUNPRO_CONFIG_DIR if set, else ~/.config/kibunpro
         */
        public static string default_directory () {
            string? from_env = Environment.get_variable ("KIBUNPRO_CONFIG_DIR");
            if (from_env != null && from_env != "") {
                return from_env;
            }
            return Path.build_filename (Environment.get_user_config_dir (), "kibunpro");
        }

        /**
         * Loads the settings file. A missing or broken file leaves the
         * defaults in place.
         */
        public void load () {
            var file = new KeyFile ();
            try {
                file.load_from_file (path, KeyFileFlags.NONE);
            } catch (Error e) {
                if (!(e is FileError.NOENT)) {
                    warning ("Could not read %s: %s", path, e.message);
                }
                return;
            }
            api_key = read_string (file, GROUP, "api_key");
            base_url = read_string (file, GROUP, "base_url");
            try {
                if (file.has_group (UI_GROUP) && file.has_key (UI_GROUP, "font_size")) {
                    font_size = file.get_integer (UI_GROUP, "font_size");
                }
            } catch (Error e) {
                warning ("Invalid font_size in %s: %s", path, e.message);
            }
            try {
                if (file.has_group (UI_GROUP) && file.has_key (UI_GROUP, "show_hints")) {
                    show_hints = file.get_boolean (UI_GROUP, "show_hints");
                }
            } catch (Error e) {
                warning ("Invalid show_hints in %s: %s", path, e.message);
            }
            try {
                if (file.has_group (UI_GROUP) && file.has_key (UI_GROUP, "offline_mode")) {
                    offline_mode = file.get_boolean (UI_GROUP, "offline_mode");
                }
            } catch (Error e) {
                warning ("Invalid offline_mode in %s: %s", path, e.message);
            }
            review_filter = ReviewFilter.from_key (read_string (file, UI_GROUP, "review_filter"));
            learn_kind = LearnKind.from_key (read_string (file, UI_GROUP, "learn_kind"));
        }

        /**
         * Reads a key, returning "" if it does not exist.
         *
         * @param file loaded key file
         * @param group group name
         * @param key key name
         * @return the trimmed value or ""
         */
        private static string read_string (KeyFile file, string group, string key) {
            try {
                return file.has_group (group) && file.has_key (group, key)
                    ? file.get_string (group, key).strip ()
                    : "";
            } catch (Error e) {
                return "";
            }
        }

        /**
         * Writes the settings file, creating its folder if needed. The file
         * is made readable by the owner only because it holds the API key.
         *
         * @throws Error if the folder or file cannot be written
         */
        public void save () throws Error {
            var file = new KeyFile ();
            file.set_string (GROUP, "api_key", api_key);
            if (base_url != "") {
                file.set_string (GROUP, "base_url", base_url);
            }
            if (font_size > 0) {
                file.set_integer (UI_GROUP, "font_size", font_size);
            }
            file.set_boolean (UI_GROUP, "show_hints", show_hints);
            file.set_boolean (UI_GROUP, "offline_mode", offline_mode);
            file.set_string (UI_GROUP, "review_filter", review_filter.to_key ());
            file.set_string (UI_GROUP, "learn_kind", learn_kind.deck_type ());
            DirUtils.create_with_parents (Path.get_dirname (path), 0700);
            FileUtils.set_contents (path, file.to_data ());
            FileUtils.chmod (path, 0600);
        }
    }
}
