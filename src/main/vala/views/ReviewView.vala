namespace KiBunpro {
    /**
     * Review screen: asks the questions of a session in the order given by
     * ReviewQueue (attempts first, then wrap-ups) and sends the result of
     * each answer to Bunpro. The top right shows the score of the current
     * round.
     *
     * Per submitted answer (see AnswerChecker.check):
     * - CORRECT (case A): send correct=true, then show the next question.
     * - RETRY (case B, an ``alternate_answers`` key): show the English
     *   hint and let the user edit the answer and try again.
     * - INCORRECT (case C, a ``wrong_answers`` key or anything else): send
     *   correct=false, show the explanation if there is one, lock the
     *   answer field and wait for "Continue". In the wrap-up round the
     *   expected answer is shown too.
     */
    public class ReviewView : Gtk.VBox {
        /** Where the questions come from. */
        public enum Source {
            /** Due reviews (GET reviews/quiz_index). */
            REVIEWS,
            /** The study quiz after Learn (POST learn/quiz). */
            LEARN_QUIZ
        }

        /** The batch is done, or the user pressed Finish. */
        public signal void finished ();

        /** What the Hint button shows, in cycle order. */
        internal enum HintStage {
            HIDDEN,
            NUANCE,
            NUANCE_TRANSLATION,
            MEANING,
            TRANSLATION
        }

        private const int HINT_STAGE_COUNT = 5;
        /**
         * Hints and feedback wrap narrower than the question, so that they
         * read as centered under it.
         */
        private const double HINT_WIDTH_SHARE = 0.8;

        internal BunproApi api;
        internal unowned MainWindow main_window;
        internal Source source;
        /**
         * Set in offline mode: the reviews come from its cache, and
         * answers go to its outbox instead of straight to Bunpro.
         */
        internal ReviewSync? sync = null;
        /** For LEARN_QUIZ: the grammar points the quiz is about. */
        public GenericArray<LearnPoint>? learn_points = null;
        internal ReviewSession? session = null;
        /** Order of the questions; null until the session is loaded. */
        internal ReviewQueue? queue = null;
        internal HintStage hint_stage = HintStage.HIDDEN;
        /** True after a miss, while the expected answer is shown. */
        internal bool waiting_for_next = false;
        /** True while a request is in flight. */
        internal bool busy = false;
        /** True once finished () has been emitted; late callbacks stop. */
        internal bool closed = false;
        /** Explanation to show after a miss is saved. */
        internal string pending_feedback = "";

        internal Gtk.Label score_label;
        internal ReadingLabel question_label;
        internal Gtk.Button hint_button;
        /** The dots of the Hints button. */
        internal Gtk.Label hint_dots;
        internal ReadingLabel hint_label;
        internal ReadingLabel feedback_label;
        internal KindleEntry answer_field;
        internal Gtk.Entry answer_entry;
        internal Gtk.Button submit_button;
        internal OnScreenKeyboard keyboard;
        /** Rows shown for typed answers; hidden for flashcards. */
        internal Gtk.Widget answer_row_widget;
        internal Gtk.Widget? hint_row_widget = null;
        /** "Show Answer", shown on the front of a flashcard. */
        internal Gtk.Widget reveal_row;
        /** Again / Hard / Good / Easy, shown once a flashcard is turned. */
        internal Gtk.Widget grade_row;
        /** Which reviews to load (Source.REVIEWS). */
        internal ReviewFilter filter = ReviewFilter.ALL;

        /**
         * @param api client used to load the batch and send results
         * @param window main window, used to show error messages
         * @param show_hints whether to show the Hints button (a setting)
         * @param source where the questions come from
         * @param sync offline mode's cache and sender, null to work online
         * @param filter which reviews to load, for Source.REVIEWS
         */
        public ReviewView (BunproApi api, MainWindow window, bool show_hints, Source source = Source.REVIEWS,
            ReviewSync? sync = null, ReviewFilter filter = ReviewFilter.ALL) {
            Object (homogeneous: false, spacing: Ui.padding);
            this.source = source;
            this.sync = sync;
            this.filter = filter;
            set_border_width (Ui.padding);
            this.api = api;
            this.main_window = window;

            var finish_button = Ui.button ("Finish");
            finish_button.clicked.connect (finish);
            score_label = new Gtk.Label ("");
            score_label.modify_font (Ui.font (1.0));

            question_label = new ReadingLabel (1.6);
            question_label.set_markup ("Loading reviews...");

            // Dots and "Hints" are separate labels, each centered
            // vertically, because the dots use a larger font.
            hint_dots = Ui.plain_label ("", 1.0);
            hint_dots.set_markup (hint_dots_markup ());
            hint_button = Ui.split_button (hint_dots, Ui.plain_label ("Hints"), ButtonStyle.SECONDARY, false);
            hint_button.clicked.connect (next_hint);

            // Shown only when they have content, so that empty labels do
            // not push the question off center.
            hint_label = new ReadingLabel (1.1, HINT_WIDTH_SHARE);
            hint_label.set_no_show_all (true);
            hint_label.label.show ();
            feedback_label = new ReadingLabel (1.1, HINT_WIDTH_SHARE);
            feedback_label.set_no_show_all (true);
            feedback_label.label.show ();

            answer_field = new KindleEntry (1.6);
            answer_entry = answer_field.entry;
            answer_entry.activate.connect (submit);

            submit_button = Ui.button ("Submit", 1.2, ButtonStyle.PRIMARY);
            submit_button.clicked.connect (submit);

            var answer_row = new Gtk.HBox (false, Ui.padding);
            answer_row.pack_start (answer_field, true, true, 0);
            answer_row.pack_start (submit_button, false, false, 0);

            var hint_row = new Gtk.HBox (false, Ui.padding);
            hint_row.pack_start (hint_button, false, false, 0);

            keyboard = new OnScreenKeyboard (answer_entry, OnScreenKeyboard.Layout.KANA);
            answer_row_widget = answer_row;
            if (show_hints) {
                hint_row_widget = hint_row;
            }

            // Flashcards: reveal the answer, then grade it as on Bunpro.
            var reveal_button = Ui.button ("Show Answer", 1.2, ButtonStyle.PRIMARY);
            reveal_button.clicked.connect (reveal_flashcard);
            var reveal_box = new Gtk.HBox (false, 0);
            reveal_box.pack_start (reveal_button, true, true, 0);
            reveal_row = reveal_box;
            var grades = new Gtk.HBox (true, Ui.padding);
            string[] grade_names = { "Again", "Hard", "Good", "Easy" };
            foreach (unowned string name in grade_names) {
                string grade = name.down ();
                var grade_button = Ui.button (name, 1.2,
                    grade == "good" ? ButtonStyle.PRIMARY : ButtonStyle.SECONDARY);
                grade_button.clicked.connect (() => grade_flashcard (grade));
                grades.pack_start (grade_button, true, true, 0);
            }
            grade_row = grades;
            reveal_row.set_no_show_all (true);
            grade_row.set_no_show_all (true);
            reveal_button.show_all ();
            grades.foreach ((child) => child.show_all ());

            // The question, its hints and the feedback form one block that
            // is centered vertically between the top bar and the Hints row.
            // All three are centered horizontally, so they share one axis.
            var question_box = new Gtk.VBox (false, Ui.padding);
            question_box.pack_start (question_label, false, false, 0);
            question_box.pack_start (hint_label, false, false, 0);
            question_box.pack_start (feedback_label, false, false, 0);

            pack_start (Ui.top_bar (finish_button, "", score_label), false, false, 0);
            pack_start (question_area (question_box), true, true, 0);
            if (show_hints) {
                pack_start (hint_row, false, false, 0);
            }
            pack_start (answer_row, false, false, 0);
            pack_start (reveal_row, false, false, 0);
            pack_start (grade_row, false, false, 0);
            pack_start (keyboard, false, false, 0);
            set_controls_sensitive (false);
        }

        /**
         * Puts the question block in the space between the top bar and the
         * Hints row, centered vertically.
         *
         * The space is a scroll area: the block normally fits and stays
         * centered, but a very long explanation scrolls instead of pushing
         * the keyboard off the screen.
         *
         * @param question_box the question, hints and feedback
         * @return the widget to pack
         */
        private static Gtk.Widget question_area (Gtk.Widget question_box) {
            // A viewport gives its child at least its own height, so the
            // alignment can center the block when it is shorter.
            var center = new Gtk.Alignment (0.5f, 0.5f, 1, 0);
            center.add (question_box);
            var viewport = new Gtk.Viewport (null, null);
            viewport.set_shadow_type (Gtk.ShadowType.NONE);
            viewport.add (center);
            var scroller = new Gtk.ScrolledWindow (null, null);
            scroller.set_policy (Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC);
            scroller.set_shadow_type (Gtk.ShadowType.NONE);
            scroller.add (viewport);
            return scroller;
        }

        /**
         * Loads a batch of questions and shows the first one.
         */
        public void start () {
            if (sync != null) {
                start_offline ();
                return;
            }
            busy = true;
            SessionCallback loaded_callback = (loaded, error) => {
                if (closed) {
                    return;
                }
                busy = false;
                if (error != null) {
                    main_window.ask ("Could not load reviews", error.message, "Try Again", "Back", (retry) => {
                        if (retry) {
                            start ();
                        } else {
                            finish ();
                        }
                    });
                    return;
                }
                begin (loaded);
            };
            if (source == Source.LEARN_QUIZ) {
                api.fetch_learn_quiz (learn_points ?? new GenericArray<LearnPoint> (), (owned) loaded_callback);
            } else {
                api.fetch_review_session (filter, (owned) loaded_callback);
            }
        }

        /**
         * Starts with the downloaded reviews; if none are left, downloads
         * a new batch first (which needs Wi-Fi).
         */
        private void start_offline () {
            ReviewSession? cached = sync.cache.load ();
            if (cached != null && cached.items.length > 0) {
                begin (cached);
                return;
            }
            busy = true;
            question_label.set_markup ("Downloading reviews...");
            sync.download (filter, (error) => {
                if (closed) {
                    return;
                }
                busy = false;
                if (error != null) {
                    main_window.ask ("Could not download reviews", error.message, "Try Again", "Back", (retry) => {
                        if (retry) {
                            start_offline ();
                        } else {
                            finish ();
                        }
                    });
                    return;
                }
                begin (sync.cache.load () ?? new ReviewSession ());
            });
        }

        /**
         * Shows the first question of a loaded batch.
         *
         * @param loaded the batch
         */
        private void begin (ReviewSession loaded) {
            session = loaded;
            queue = new ReviewQueue (session);
            if (queue.current () == null) {
                question_label.set_markup (source == Source.LEARN_QUIZ
                    ? "There is nothing to study right now."
                    : "There are no grammar reviews to do right now.");
                return;
            }
            show_current ();
        }

        /** Review currently on screen. */
        private ReviewItem current_item () {
            return queue.current ();
        }

        /**
         * Shows the current question of the queue, or ends the review when
         * there is none left.
         */
        private void show_current () {
            ReviewItem? item = queue.current ();
            if (item == null) {
                finish ();
                return;
            }
            update_score ();
            waiting_for_next = false;
            var question = new ReadingText ();
            if (item.flashcard) {
                // The word, large, over its example sentence.
                string word = question.extract (item.word != "" ? item.word : item.grammar_title);
                string sentence = TextUtils.html_to_pango (question.extract (item.content));
                question.template = word.strip () != ""
                    ? "<span size=\"xx-large\"><b>%s</b></span>\n\n%s".printf (TextUtils.html_to_pango (word), sentence)
                    : sentence;
            } else {
                string content = question.extract (item.content);
                string word_prompt = question.extract (item.word_prompt);
                question.template = TextUtils.question_markup (content, item.tense, word_prompt);
            }
            question_label.set_reading_text (question);
            hint_stage = HintStage.HIDDEN;
            update_hint ();
            set_feedback ("");
            show_answer_controls (item.flashcard);
            if (item.flashcard) {
                return;
            }
            Ui.set_button_text (submit_button, "Submit");
            answer_entry.set_editable (true);
            answer_entry.set_text ("");
            set_controls_sensitive (true);
            answer_entry.grab_focus ();
        }

        /**
         * Shows how many questions of the current round were answered
         * correctly, out of the questions the round started with, for
         * example "3 / 10".
         */
        private void update_score () {
            score_label.set_text ("%d / %d".printf (queue.round_correct, queue.round_total));
        }

        /**
         * Markup of the dots left of "Hints": one dot per hint, filled up
         * to the hint on screen. For example "●●○○" while the second hint
         * is shown, and "○○○○" when they are hidden. The dots are enlarged
         * to stay readable on e-ink.
         *
         * @return the dots as Pango markup
         */
        private string hint_dots_markup () {
            var text = new StringBuilder ("<span size=\"x-large\">");
            for (int stage = 1; stage < HINT_STAGE_COUNT; stage++) {
                text.append (stage <= (int) hint_stage ? "\u25CF" : "\u25CB");
            }
            text.append ("</span>");
            return text.str;
        }

        /**
         * Shows Pango markup under the question, or hides the label when
         * the markup is empty.
         *
         * @param markup valid Pango markup, "" to hide
         */
        private void set_feedback (string markup) {
            feedback_label.set_markup (markup);
            feedback_label.set_visible (markup != "");
        }

        /**
         * Moves the Hints button to the next stage: nuance, English nuance,
         * meaning, translation, then hidden again.
         */
        private void next_hint () {
            hint_stage = (HintStage) (((int) hint_stage + 1) % HINT_STAGE_COUNT);
            update_hint ();
        }

        /**
         * Updates the hint label and the Hints button for the current stage.
         */
        private void update_hint () {
            ReviewItem item = current_item ();
            string html;
            switch (hint_stage) {
                case HintStage.NUANCE:
                    html = item.nuance;
                    break;
                case HintStage.NUANCE_TRANSLATION:
                    html = item.nuance_translation;
                    break;
                case HintStage.MEANING:
                    html = item.meaning;
                    break;
                case HintStage.TRANSLATION:
                    html = item.translation;
                    break;
                default:
                    hint_label.set_markup ("");
                    hint_label.hide ();
                    hint_dots.set_markup (hint_dots_markup ());
                    return;
            }
            // Only the text: the dots on the button tell which hint it is.
            var hint = new ReadingText ();
            hint.template = html.strip () == ""
                ? "<i>Not available</i>"
                : TextUtils.html_to_pango (hint.extract (html));
            hint_label.set_reading_text (hint);
            hint_label.show ();
            hint_dots.set_markup (hint_dots_markup ());
        }

        /**
         * Enables or disables everything the user can press while answering.
         *
         * @param sensitive true to enable
         */
        private void set_controls_sensitive (bool sensitive) {
            answer_entry.set_sensitive (sensitive && !waiting_for_next);
            submit_button.set_sensitive (sensitive);
            hint_button.set_sensitive (sensitive);
            keyboard.set_sensitive (sensitive && !waiting_for_next);
        }

        /**
         * Shows the controls for the kind of question: the answer field
         * and keyboard for typed answers, "Show Answer" for flashcards.
         *
         * @param flashcard true for a flashcard
         */
        private void show_answer_controls (bool flashcard) {
            answer_row_widget.set_visible (!flashcard);
            keyboard.set_visible (!flashcard);
            if (hint_row_widget != null) {
                hint_row_widget.set_visible (!flashcard);
            }
            reveal_row.set_visible (flashcard);
            grade_row.set_visible (false);
        }

        /**
         * Turns a flashcard: shows the reading, the meaning and the
         * translation, and offers the four grades.
         */
        private void reveal_flashcard () {
            if (busy || session == null || closed) {
                return;
            }
            ReviewItem item = current_item ();
            string headline = item.word_kana != "" ? item.word_kana : TextUtils.strip_html (item.kanji_answer);
            string[] details = {};
            if (item.meaning.strip () != "") {
                details += item.meaning;
            }
            if (item.translation.strip () != "") {
                details += item.translation;
            }
            show_feedback (Markup.escape_text (headline), string.joinv ("<br><br>", details));
            reveal_row.hide ();
            grade_row.show ();
        }

        /**
         * Sends a flashcard grade. "again" counts as a miss, so the card
         * comes back in the wrap-up round; the others count as correct.
         *
         * @param grade "again", "hard", "good" or "easy"
         */
        private void grade_flashcard (string grade) {
            if (busy || session == null || closed) {
                return;
            }
            grade_row.set_sensitive (false);
            send_result (grade != "again", grade);
        }

        /**
         * Handles Submit (and Next after a miss).
         */
        private void submit () {
            if (busy || session == null || closed) {
                return;
            }
            if (waiting_for_next) {
                queue.advance ();
                show_current ();
                return;
            }
            AnswerResult result = AnswerChecker.check (current_item (), answer_entry.get_text ());
            switch (result.verdict) {
                case AnswerVerdict.EMPTY:
                    return;
                case AnswerVerdict.RETRY:
                    // Only Bunpro's hint; the answer stays editable.
                    show_feedback ("", result.feedback.strip () != "" ? result.feedback : "Try another answer.");
                    answer_entry.grab_focus ();
                    return;
                case AnswerVerdict.CORRECT:
                    set_feedback ("Saving...");
                    send_result (true);
                    return;
                case AnswerVerdict.INCORRECT:
                    pending_feedback = result.feedback;
                    set_feedback ("Saving...");
                    send_result (false, "", answer_entry.get_text ().strip ());
                    return;
            }
        }

        /**
         * Shows a headline and an optional explanation under the question.
         * Kanji readings in either can be shown by tapping the kanji.
         *
         * @param headline short HTML, shown in bold, "" for none
         * @param detail longer plain text or HTML, "" for none
         */
        private void show_feedback (string headline, string detail) {
            var text = new ReadingText ();
            string[] parts = {};
            if (headline != "") {
                parts += "<b>%s</b>".printf (TextUtils.html_to_pango (text.extract (headline)));
            }
            if (detail.strip () != "") {
                parts += TextUtils.html_to_pango (text.extract (detail));
            }
            string markup = string.joinv ("\n", parts);
            text.template = markup;
            feedback_label.set_reading_text (text);
            feedback_label.show ();
        }

        /**
         * Sends the result of the current review, then continues.
         *
         * On failure the user can try again or skip; skipping continues
         * without saving this answer.
         *
         * @param correct whether the answer was correct
         * @param fsrs_input flashcard grade, "" for typed answers
         * @param incorrect_answer the wrong answer typed, "" if none
         */
        private void send_result (bool correct, string fsrs_input = "", string incorrect_answer = "") {
            ReviewItem item = current_item ();
            if (sync != null) {
                // Offline mode: saved locally at once, sent in the
                // background (now, or when Wi-Fi is back). No dialogs.
                sync.cache.record (item.review_id, session.session_id, correct, session.only_review, fsrs_input);
                sync.flush ();
                after_result_saved (correct);
                return;
            }
            busy = true;
            set_controls_sensitive (false);
            api.submit_review (item.review_id, session.session_id, correct, session.only_review, fsrs_input,
                incorrect_answer, (error) => {
                if (closed) {
                    return;
                }
                busy = false;
                if (error == null) {
                    after_result_saved (correct);
                    return;
                }
                main_window.ask ("Could not save this answer", error.message, "Try Again", "Skip", (retry) => {
                    if (retry) {
                        send_result (correct, fsrs_input, incorrect_answer);
                    } else {
                        after_result_saved (correct);
                    }
                });
            });
        }

        /**
         * Continues after a result has been sent (or skipped).
         *
         * @param correct whether the answer was correct
         */
        private void after_result_saved (bool correct) {
            queue.answer (correct);
            update_score ();
            grade_row.set_sensitive (true);
            // A flashcard's answer is already on screen, so a miss moves on
            // like a hit.
            if (correct || current_item ().flashcard) {
                queue.advance ();
                show_current ();
                return;
            }
            ReviewItem item = current_item ();
            string headline = "Incorrect.";
            // Attempts only get the explanation; a missed wrap-up also
            // shows the expected answer.
            if (queue.in_wrapup_round) {
                string expected = Markup.escape_text (item.answer);
                string kanji = TextUtils.strip_html (item.kanji_answer).strip ();
                if (kanji != "" && kanji != item.answer) {
                    expected += "  (" + Markup.escape_text (kanji) + ")";
                }
                headline = "Incorrect. Answer: " + expected;
            }
            show_feedback (headline, pending_feedback);
            pending_feedback = "";
            waiting_for_next = true;
            answer_entry.set_editable (false);
            Ui.set_button_text (submit_button, "Continue");
            set_controls_sensitive (true);
        }

        /**
         * Leaves the review and returns to the home screen.
         */
        private void finish () {
            if (closed) {
                return;
            }
            closed = true;
            finished ();
        }
    }
}
