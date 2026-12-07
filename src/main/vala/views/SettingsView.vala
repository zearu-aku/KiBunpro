namespace KiBunpro {
    /**
     * Settings screen with the API key text field.
     */
    public class SettingsView : Gtk.VBox {
        /** Leave without saving. */
        public signal void back_requested ();
        /**
         * The key was saved.
         *
         * @param api_key the new key
         */
        public signal void saved (string api_key);
        /**
         * Offline mode was turned on or off (already saved).
         *
         * @param enabled the new value
         */
        public signal void offline_mode_changed (bool enabled);

        internal Config config;
        internal Gtk.Entry key_entry;
        internal KindleEntry key_field;
        internal Gtk.Label status_label;

        /**
         * @param config settings to read and write
         */
        public SettingsView (Config config) {
            // Same outer padding as the other views, so the top bars match;
            // the content below gets its own extra inset.
            Object (homogeneous: false, spacing: Ui.padding);
            set_border_width (Ui.padding);
            this.config = config;

            var back_button = Ui.button ("Back");
            var save_button = Ui.button ("Save", 1.0, ButtonStyle.PRIMARY);
            back_button.clicked.connect (() => back_requested ());
            save_button.clicked.connect (save);

            var key_label = Ui.wrapping_label ("<b>Bunpro API key</b>", 1.1);
            var help_label = Ui.wrapping_label (Markup.escape_text (
                "Find it on bunpro.jp under Settings > API. It is stored in " + config.path), 0.9);

            key_field = new KindleEntry (1.2);
            key_entry = key_field.entry;
            key_entry.set_visibility (false);
            key_entry.activate.connect (save);

            var show_toggle = new KindleCheck ("Show key");
            show_toggle.changed.connect (() => key_entry.set_visibility (show_toggle.checked));

            status_label = Ui.wrapping_label ("", 1.0);

            var content = new Gtk.VBox (false, Ui.em / 4);
            content.set_border_width (Ui.padding);
            content.pack_start (key_label, false, false, 0);
            content.pack_start (help_label, false, false, 0);
            content.pack_start (key_field, false, false, 0);
            var toggle_row = new Gtk.HBox (false, 0);
            toggle_row.pack_start (show_toggle, false, false, 0);
            content.pack_start (toggle_row, false, false, 0);
            content.pack_start (Ui.rule ("#BBBBBB"), false, false, Ui.em / 4);
            content.pack_start (switch_row ("Hints", "Show the Hints button while reviewing.",
                config.show_hints, (active) => {
                    config.show_hints = active;
                    save_config ();
                }), false, false, 0);
            content.pack_start (Ui.rule ("#BBBBBB"), false, false, Ui.em / 4);
            content.pack_start (switch_row ("Offline mode",
                "Do reviews from downloaded copies, with or without Wi-Fi. "
                + "Answers are sent to Bunpro when Wi-Fi is back. "
                + "Turning it off deletes the downloaded reviews.",
                config.offline_mode, (active) => {
                    config.offline_mode = active;
                    save_config ();
                    offline_mode_changed (active);
                }), false, false, 0);
            content.pack_start (Ui.rule ("#BBBBBB"), false, false, Ui.em / 4);
            content.pack_start (status_label, false, false, 0);

            pack_start (Ui.top_bar (back_button, "Settings", save_button), false, false, 0);
            pack_start (content, false, false, 0);
            pack_start (new Gtk.Label (""), true, true, 0);
            pack_start (new OnScreenKeyboard (key_entry, OnScreenKeyboard.Layout.LATIN), false, false, 0);
        }

        /**
         * Builds a row laid out like a Kindle settings row: a bold heading
         * and a description on the left, a switch on the right. Changes
         * apply at once.
         *
         * @param heading bold title
         * @param description plain text under the title
         * @param active initial state of the switch
         * @param changed receives the new state
         * @return the row
         */
        private Gtk.Widget switch_row (string heading, string description, bool active,
            owned SwitchCallback changed) {
            var title = Ui.wrapping_label ("<b>%s</b>".printf (Markup.escape_text (heading)), 1.1);
            var detail = Ui.wrapping_label (Markup.escape_text (description), 0.9);
            int text_width = Ui.content_width - Ui.em * 2;
            title.set_size_request (text_width, -1);
            detail.set_size_request (text_width, -1);
            var text = new Gtk.VBox (false, 0);
            text.pack_start (title, false, false, 0);
            text.pack_start (detail, false, false, 0);

            var toggle = new KindleSwitch (active);
            toggle.changed.connect (() => changed (toggle.active));
            var toggle_holder = new Gtk.Alignment (1.0f, 0.5f, 0, 0);
            toggle_holder.add (toggle);

            var row = new Gtk.HBox (false, Ui.padding);
            row.pack_start (text, true, true, 0);
            row.pack_start (toggle_holder, false, false, 0);
            return row;
        }

        /**
         * Writes the settings file, showing any error in the view.
         *
         * @return true on success
         */
        private bool save_config () {
            try {
                config.save ();
            } catch (Error e) {
                status_label.set_text ("Could not save: " + e.message);
                return false;
            }
            status_label.set_text ("");
            return true;
        }

        /**
         * Shows the stored key in the field. Call before showing the view.
         */
        public void reload () {
            key_entry.set_text (config.api_key);
            key_entry.set_position (-1);
            status_label.set_text ("");
        }

        /**
         * Saves the key to the settings file and emits saved ().
         */
        private void save () {
            config.api_key = key_entry.get_text ().strip ();
            try {
                config.save ();
            } catch (Error e) {
                status_label.set_text ("Could not save: " + e.message);
                return;
            }
            saved (config.api_key);
        }
    }

    /**
     * Receives the new state of a settings switch.
     *
     * @param active true when switched on
     */
    public delegate void SwitchCallback (bool active);
}
