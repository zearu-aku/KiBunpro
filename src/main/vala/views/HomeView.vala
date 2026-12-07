namespace KiBunpro {
    /**
     * Start screen: Exit and Settings at the top, Learn and Review below.
     *
     * As on the Bunpro dashboard, Learn and Review each have a small menu
     * button (▾) on their right. The Learn menu picks grammar or
     * vocabulary; the Review menu picks all reviews, grammar only or vocab
     * only. Each option shows its count, and the choice is kept in the
     * settings and shown under the button's name.
     */
    public class HomeView : Gtk.VBox {
        /** The user pressed Exit. */
        public signal void exit_requested ();
        /** The user pressed Settings. */
        public signal void settings_requested ();
        /** The user pressed Review. */
        public signal void review_requested ();
        /** The user pressed Learn. */
        public signal void learn_requested ();
        /** The user pressed Download reviews. */
        public signal void download_requested ();

        internal Gtk.Button learn_button;
        internal Gtk.Label learn_title;
        /** Number of items to learn, on the right of Learn. */
        internal Gtk.Label learn_count;
        internal Gtk.Button review_button;
        internal Gtk.Label review_title;
        /** Number of due reviews, on the right of the Review button. */
        internal Gtk.Label review_count;
        /** The options of the Learn menu; hidden until ▾ is pressed. */
        internal Gtk.VBox learn_menu;
        /** The options of the Review menu; hidden until ▾ is pressed. */
        internal Gtk.VBox review_menu;
        /** Count labels of the menu options, by LearnKind / ReviewFilter. */
        internal Gtk.Label[] learn_option_counts = {};
        internal Gtk.Label[] review_option_counts = {};
        internal Gtk.Label[] learn_option_titles = {};
        internal Gtk.Label[] review_option_titles = {};
        /** Centered status line under the buttons. */
        internal ReadingLabel status_label;
        /** Shown in offline mode; replaces the cached reviews. */
        internal Gtk.Button download_button;
        /** Incremented on every refresh so late answers are ignored. */
        internal uint refresh_generation = 0;
        internal Config config;
        internal ReviewCache cache;

        /** Items to learn from the last refresh, null if not loaded. */
        internal GenericArray<LearnPoint>? grammar_points = null;
        internal GenericArray<LearnPoint>? vocab_points = null;
        /** Due counts from the last refresh, null if not loaded. */
        internal DueCounts? due = null;
        /** Cached reviews in offline mode, 0 if none. */
        internal int cached = 0;

        /**
         * Items to learn for the chosen kind, handed to the learn screen so
         * that it does not download them again; null if not loaded.
         */
        public GenericArray<LearnPoint>? learn_points {
            get {
                return config.learn_kind == LearnKind.VOCAB ? vocab_points : grammar_points;
            }
        }

        /**
         * @param config settings (offline mode and the menu choices)
         * @param cache downloaded reviews, used in offline mode
         */
        public HomeView (Config config, ReviewCache cache) {
            Object (homogeneous: false, spacing: Ui.padding);
            set_border_width (Ui.padding);
            this.config = config;
            this.cache = cache;

            var exit_button = Ui.button ("Exit");
            var settings_button = Ui.button ("Settings");
            exit_button.clicked.connect (() => exit_requested ());
            settings_button.clicked.connect (() => settings_requested ());

            // Buttons like the ones in the Kindle's alerts: centered, a
            // fixed share of the width, with their height set by the text.
            // Each shows its name (and the menu choice under it) on the
            // left and its count on the right.
            int button_width = Ui.content_width / 2;
            int arrow_width = Ui.em * 2;

            learn_title = Ui.plain_label ("", 1.2);
            learn_count = Ui.plain_label ("", 1.2);
            learn_button = Ui.split_button (learn_title, learn_count, ButtonStyle.SECONDARY, true);
            learn_button.set_sensitive (false);
            Ui.set_min_width (learn_button, button_width - arrow_width - Ui.padding);
            learn_button.clicked.connect (() => learn_requested ());
            var learn_arrow = Ui.button ("▾", 1.2, ButtonStyle.SECONDARY);
            Ui.set_min_width (learn_arrow, arrow_width);

            review_title = Ui.plain_label ("", 1.2);
            review_count = Ui.plain_label ("", 1.2);
            review_button = Ui.split_button (review_title, review_count, ButtonStyle.PRIMARY, true);
            Ui.set_min_width (review_button, button_width - arrow_width - Ui.padding);
            review_button.clicked.connect (() => review_requested ());
            var review_arrow = Ui.button ("▾", 1.2, ButtonStyle.PRIMARY);
            Ui.set_min_width (review_arrow, arrow_width);

            learn_menu = new Gtk.VBox (true, Ui.padding);
            learn_option (LearnKind.GRAMMAR);
            learn_option (LearnKind.VOCAB);
            review_menu = new Gtk.VBox (true, Ui.padding);
            review_option (ReviewFilter.ALL);
            review_option (ReviewFilter.GRAMMAR);
            review_option (ReviewFilter.VOCAB);
            // Shown by the ▾ buttons; their content must be shown now,
            // because show_all () will not reach it.
            foreach (Gtk.VBox menu in new Gtk.VBox[] { learn_menu, review_menu }) {
                menu.show_all ();
                menu.hide ();
                menu.set_no_show_all (true);
            }
            learn_arrow.clicked.connect (() => toggle_menu (learn_menu));
            review_arrow.clicked.connect (() => toggle_menu (review_menu));

            download_button = Ui.button ("Download reviews", 1.2, ButtonStyle.SECONDARY);
            Ui.set_min_width (download_button, button_width);
            download_button.show_all ();
            download_button.set_no_show_all (true);
            download_button.clicked.connect (() => download_requested ());

            // A ReadingLabel because it centers single lines too (a plain
            // wrapping label in GTK 2 draws them at the left).
            status_label = new ReadingLabel (1.0, 0.8);

            var buttons = new Gtk.VBox (false, Ui.padding * 2);
            buttons.pack_start (action_row (learn_button, learn_arrow), false, false, 0);
            buttons.pack_start (learn_menu, false, false, 0);
            buttons.pack_start (action_row (review_button, review_arrow), false, false, 0);
            buttons.pack_start (review_menu, false, false, 0);
            buttons.pack_start (download_button, false, false, 0);
            var centered_buttons = new Gtk.Alignment (0.5f, 0.5f, 0, 0);
            centered_buttons.add (buttons);

            pack_start (Ui.top_bar (exit_button, "KiBunpro", settings_button), false, false, 0);
            pack_start (new Gtk.Label (""), true, true, 0);
            pack_start (centered_buttons, false, false, 0);
            pack_start (status_label, false, false, Ui.padding);
            pack_start (new Gtk.Label (""), true, true, 0);
            update_titles ();
        }

        /**
         * A main button with its ▾ button on the right, the same height.
         *
         * @param main the action
         * @param arrow the menu button
         * @return the row
         */
        private static Gtk.Widget action_row (Gtk.Widget main, Gtk.Widget arrow) {
            var row = new Gtk.HBox (false, Ui.padding);
            row.pack_start (main, true, true, 0);
            row.pack_start (arrow, false, false, 0);
            return row;
        }

        /**
         * Adds an option to the Learn menu.
         *
         * @param kind what the option teaches
         */
        private void learn_option (LearnKind kind) {
            var title = Ui.plain_label ("", 1.1);
            var count = Ui.plain_label ("", 1.1);
            var option = Ui.split_button (title, count, ButtonStyle.SECONDARY, true);
            option.clicked.connect (() => {
                config.learn_kind = kind;
                choice_made (learn_menu);
            });
            learn_option_titles += title;
            learn_option_counts += count;
            learn_menu.pack_start (option, false, false, 0);
        }

        /**
         * Adds an option to the Review menu.
         *
         * @param filter which reviews the option starts
         */
        private void review_option (ReviewFilter filter) {
            var title = Ui.plain_label ("", 1.1);
            var count = Ui.plain_label ("", 1.1);
            var option = Ui.split_button (title, count, ButtonStyle.SECONDARY, true);
            option.clicked.connect (() => {
                config.review_filter = filter;
                choice_made (review_menu);
            });
            review_option_titles += title;
            review_option_counts += count;
            review_menu.pack_start (option, false, false, 0);
        }

        /**
         * Opens a menu, closing the other one, or closes it if it is open.
         *
         * @param menu the menu
         */
        private void toggle_menu (Gtk.Widget menu) {
            bool open = !menu.get_visible ();
            learn_menu.hide ();
            review_menu.hide ();
            menu.set_visible (open);
        }

        /**
         * Saves a menu choice, closes the menu and updates the buttons.
         *
         * @param menu the menu the choice was made in
         */
        private void choice_made (Gtk.Widget menu) {
            menu.hide ();
            try {
                config.save ();
            } catch (Error e) {
                warning ("Could not save the menu choice: %s", e.message);
            }
            update_titles ();
            update_learn ();
            update_review ();
        }

        /**
         * Writes the button names with the current choice under them, and
         * marks the chosen option of each menu with a check mark.
         */
        private void update_titles () {
            learn_title.set_markup ("Learn\n<span size=\"small\">%s</span>".printf (
                Markup.escape_text (config.learn_kind.label ())));
            review_title.set_markup ("Review\n<span size=\"small\">%s</span>".printf (
                Markup.escape_text (config.review_filter.label ())));
            LearnKind[] kinds = { LearnKind.GRAMMAR, LearnKind.VOCAB };
            for (int i = 0; i < kinds.length; i++) {
                learn_option_titles[i].set_text ((kinds[i] == config.learn_kind ? "✓ " : "    ")
                    + kinds[i].label ());
            }
            ReviewFilter[] filters = { ReviewFilter.ALL, ReviewFilter.GRAMMAR, ReviewFilter.VOCAB };
            for (int i = 0; i < filters.length; i++) {
                review_option_titles[i].set_text ((filters[i] == config.review_filter ? "✓ " : "    ")
                    + filters[i].label ());
            }
        }

        /**
         * Shows the learn counts and enables Learn when the chosen kind has
         * something to learn.
         */
        private void update_learn () {
            GenericArray<LearnPoint>?[] lists = { grammar_points, vocab_points };
            for (int i = 0; i < lists.length; i++) {
                learn_option_counts[i].set_text (lists[i] != null ? lists[i].length.to_string () : "");
            }
            GenericArray<LearnPoint>? chosen = learn_points;
            learn_count.set_text (chosen != null ? chosen.length.to_string () : "");
            learn_button.set_sensitive (chosen != null && chosen.length > 0);
        }

        /**
         * Shows the review counts and enables Review when there is
         * something to review: the downloaded reviews in offline mode,
         * otherwise the due count of the chosen filter.
         */
        private void update_review () {
            ReviewFilter[] filters = { ReviewFilter.ALL, ReviewFilter.GRAMMAR, ReviewFilter.VOCAB };
            for (int i = 0; i < filters.length; i++) {
                review_option_counts[i].set_text (due != null ? due.for_filter (filters[i]).to_string () : "");
            }
            if (cached > 0) {
                review_count.set_text (cached.to_string ());
                review_button.set_sensitive (true);
                return;
            }
            int count = due != null ? due.for_filter (config.review_filter) : 0;
            review_count.set_text (due != null ? count.to_string () : "");
            review_button.set_sensitive (count > 0);
        }

        /**
         * Reloads the due reviews and the items to learn.
         *
         * Each button is disabled until its count is known, and stays
         * disabled when the count is 0 or the request fails.
         *
         * @param api client used to fetch the counts
         */
        public void refresh (BunproApi api) {
            uint generation = ++refresh_generation;
            grammar_points = null;
            vocab_points = null;
            due = null;
            learn_menu.hide ();
            review_menu.hide ();
            update_titles ();
            update_learn ();
            update_review ();
            review_count.set_text ("...");
            learn_count.set_text ("...");
            download_button.set_visible (config.offline_mode);
            download_button.set_sensitive (true);

            if (!api.has_api_key ()) {
                review_count.set_text ("");
                learn_count.set_text ("");
                download_button.set_sensitive (false);
                set_status ("Add your Bunpro API key in Settings to start.");
                return;
            }
            // Both kinds are loaded, so that the menu shows both counts and
            // switching needs no request.
            LearnKind[] kinds = { LearnKind.GRAMMAR, LearnKind.VOCAB };
            foreach (LearnKind kind in kinds) {
                api.fetch_learn (kind, (points, error) => {
                    if (generation != refresh_generation) {
                        return;
                    }
                    GenericArray<LearnPoint> loaded = points ?? new GenericArray<LearnPoint> ();
                    if (error != null) {
                        warning ("Could not load the %s to learn: %s", kind.deck_type (), error.message);
                    }
                    if (kind == LearnKind.VOCAB) {
                        vocab_points = loaded;
                    } else {
                        grammar_points = loaded;
                    }
                    update_learn ();
                });
            }
            // In offline mode the reviews come from the downloaded copy, so
            // its count is shown and Bunpro is not asked for it.
            cached = config.offline_mode ? cache.remaining () : 0;
            if (cached > 0) {
                update_review ();
                update_pending ();
                return;
            }
            set_status ("Loading due reviews...");
            api.fetch_due ((counts, error) => {
                if (generation != refresh_generation) {
                    return;
                }
                if (error != null) {
                    review_count.set_text ("");
                    set_status (error.message);
                    return;
                }
                due = counts;
                update_review ();
                set_status (counts.for_filter (config.review_filter) > 0 ? "" : "Nothing to review right now.");
            });
        }

        /**
         * Shows how many answers given offline still have to be sent, or
         * nothing when there are none.
         */
        public void update_pending () {
            int pending = cache.pending_count ();
            // A local string: valac frees a printf result inside a ternary
            // before it is used.
            string text = "";
            if (pending == 1) {
                text = "1 answer waiting to be sent to Bunpro.";
            } else if (pending > 1) {
                text = "%d answers waiting to be sent to Bunpro.".printf (pending);
            }
            set_status (text);
        }

        /**
         * Shows that a download is running, and blocks the buttons that
         * would use the reviews.
         */
        public void show_downloading () {
            refresh_generation++;
            download_button.set_sensitive (false);
            review_button.set_sensitive (false);
            set_status ("Downloading reviews...");
        }

        /**
         * Shows why a download failed, keeping the old reviews usable.
         *
         * @param message the error
         */
        public void show_download_error (string message) {
            download_button.set_sensitive (true);
            cached = cache.remaining ();
            review_button.set_sensitive (cached > 0);
            review_count.set_text (cached > 0 ? cached.to_string () : "");
            set_status ("Could not download reviews. " + message);
        }

        /**
         * Shows plain text under the buttons, centered.
         *
         * @param text the message, "" for none
         */
        internal void set_status (string text) {
            status_label.set_markup (Markup.escape_text (text));
        }
    }
}
