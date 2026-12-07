namespace KiBunpro {
    /**
     * Callback for MainWindow.ask ().
     *
     * @param accepted true if the accept button was pressed
     */
    public delegate void ChoiceCallback (bool accepted);

    /**
     * The only window of the application. It shows one view at a time:
     * home, settings, review or a message.
     */
    public class MainWindow : Gtk.Window {
        internal Config config;
        internal BunproApi api;
        internal Gtk.Widget? current_view = null;
        /** Holds every view that is alive; only the current one is shown. */
        internal Gtk.VBox stack;
        /** View kept alive behind a message from ask (). */
        internal Gtk.Widget? held_view = null;
        internal HomeView home_view;
        internal SettingsView settings_view;
        internal ReviewView? review_view = null;
        /** Downloaded reviews and unsent answers (offline mode). */
        internal ReviewCache cache;
        internal ReviewSync sync;
        /** How often unsent answers are retried, in seconds. */
        private const uint SYNC_INTERVAL = 60;

        /**
         * @param config user settings
         * @param api Bunpro client
         * @param title window title (the Kindle needs a special one)
         * @param width window width in pixels, 0 for fullscreen
         * @param height window height in pixels, 0 for fullscreen
         */
        public MainWindow (Config config, BunproApi api, string title, int width, int height) {
            Object (type: Gtk.WindowType.TOPLEVEL);
            this.config = config;
            stack = new Gtk.VBox (false, 0);
            add (stack);
            stack.show ();
            this.api = api;
            cache = new ReviewCache (Path.get_dirname (config.path));
            sync = new ReviewSync (api, cache);
            set_title (title);
            destroy.connect (Gtk.main_quit);

            int screen_width = width > 0 ? width : get_screen ().get_width ();
            Ui.content_width = screen_width - Ui.padding * 4;
            if (width > 0 && height > 0) {
                set_default_size (width, height);
            } else {
                fullscreen ();
            }

            home_view = new HomeView (config, cache);
            home_view.exit_requested.connect (Gtk.main_quit);
            home_view.settings_requested.connect (show_settings);
            home_view.review_requested.connect (show_review);
            home_view.learn_requested.connect (show_learn);
            home_view.download_requested.connect (download_reviews);
            sync.outbox_changed.connect (() => {
                if (current_view == home_view && cache.remaining () > 0) {
                    home_view.update_pending ();
                }
            });
            // Answers given without Wi-Fi are sent as soon as it is back.
            Timeout.add_seconds (SYNC_INTERVAL, () => {
                if (cache.pending_count () > 0) {
                    sync.flush ();
                }
                return true;
            });

            settings_view = new SettingsView (config);
            settings_view.back_requested.connect (show_home);
            settings_view.saved.connect ((key) => {
                api.api_key = key;
                show_home ();
            });
            settings_view.offline_mode_changed.connect ((enabled) => {
                if (!enabled) {
                    cache.clear ();
                }
            });
        }

        /**
         * Replaces the view on screen.
         *
         * Views are switched by hiding and showing, not by removing them
         * from the window: GTK 2 widgets such as Gtk.Viewport crash when
         * they are realized a second time, which re-adding would do. The
         * view that is left is hidden if it is needed again (home,
         * settings, or the view behind a message) and destroyed otherwise.
         *
         * @param view the view to show
         */
        private void set_view (Gtk.Widget view) {
            if (current_view != null && current_view != view) {
                if (current_view == home_view || current_view == settings_view || current_view == held_view) {
                    current_view.hide ();
                } else {
                    current_view.destroy ();
                }
            }
            if (view == held_view) {
                held_view = null;
            }
            current_view = view;
            if (view.get_parent () == null) {
                stack.pack_start (view, true, true, 0);
                view.show_all ();
            } else {
                view.show ();
            }
        }

        /**
         * Shows a message with two buttons in place of the current view.
         *
         * The previous view is restored before the callback runs, so the
         * callback only needs to switch views when it wants another one.
         *
         * @param title short headline
         * @param detail explanation
         * @param accept_label text of the accept button
         * @param reject_label text of the reject button
         * @param callback receives the user's choice
         */
        public void ask (string title, string detail, string accept_label, string reject_label,
            owned ChoiceCallback callback) {
            Gtk.Widget? previous = current_view;
            held_view = previous;
            var message = new MessageView (title, detail, accept_label, reject_label, previous);
            message.answered.connect ((accepted) => {
                if (previous != null) {
                    set_view (previous);
                }
                callback (accepted);
            });
            set_view (message);
        }

        /**
         * Shows the window and starts with the internet check.
         */
        public void start () {
            show ();
            check_connection ();
        }

        /**
         * Checks the connection; on success shows home, otherwise offers
         * "Try Again" or "Exit".
         */
        private void check_connection () {
            // Centered both ways on the screen.
            var waiting = new Gtk.Label ("Checking the internet connection...");
            waiting.modify_font (Ui.font (1.2));
            waiting.set_justify (Gtk.Justification.CENTER);
            var box = new Gtk.Alignment (0.5f, 0.5f, 0, 0);
            box.set_border_width (Ui.padding * 2);
            box.add (waiting);
            set_view (box);

            api.check_connection ((online) => {
                if (online) {
                    sync.flush ();
                    show_home ();
                    return;
                }
                // Offline mode with downloaded reviews works without
                // Wi-Fi, so it starts without complaining.
                if (config.offline_mode && cache.remaining () > 0) {
                    show_home ();
                    return;
                }
                ask ("No internet connection",
                    "KiBunpro could not reach Bunpro. Check that Wi-Fi is on and connected.",
                    "Try Again", "Exit", (retry) => {
                        if (retry) {
                            check_connection ();
                        } else {
                            Gtk.main_quit ();
                        }
                    });
            });
        }

        /** Shows the home view and refreshes the due count. */
        public void show_home () {
            review_view = null;
            set_view (home_view);
            home_view.refresh (api);
        }

        /** Shows the settings view. */
        public void show_settings () {
            settings_view.reload ();
            set_view (settings_view);
        }

        /** Shows the grammar points to learn. */
        public void show_learn () {
            var learn_view = new LearnView (api, this, home_view.learn_points, config.learn_kind);
            learn_view.finished.connect (show_home);
            learn_view.study_requested.connect (show_study);
            set_view (learn_view);
            learn_view.start ();
        }

        /**
         * Replaces the downloaded reviews with a new batch from Bunpro,
         * after sending the answers still waiting.
         */
        private void download_reviews () {
            home_view.show_downloading ();
            sync.download (config.review_filter, (error) => {
                if (current_view != home_view) {
                    return;
                }
                if (error != null) {
                    home_view.show_download_error (error.message);
                    return;
                }
                home_view.refresh (api);
            });
        }

        /** Starts a review batch. */
        public void show_review () {
            review_view = new ReviewView (api, this, config.show_hints, ReviewView.Source.REVIEWS,
                config.offline_mode ? sync : null, config.review_filter);
            review_view.finished.connect (show_home);
            set_view (review_view);
            review_view.start ();
        }

        /**
         * Starts the study quiz on the grammar points just learned. It is
         * the review screen, fed from POST learn/quiz.
         */
        public void show_study (GenericArray<LearnPoint> points) {
            review_view = new ReviewView (api, this, config.show_hints, ReviewView.Source.LEARN_QUIZ);
            review_view.learn_points = points;
            review_view.finished.connect (show_home);
            set_view (review_view);
            review_view.start ();
        }
    }
}
