namespace KiBunpro {
    /**
     * Learn screen: shows the grammar points of GET learn one at a time,
     * laid out like a Bunpro lesson page, with "Next" at the bottom right.
     *
     * Per grammar point, from top to bottom:
     * - the title, its meaning and the caution (with a warning sign)
     * - Structure: the standard and the polite structure, both shown
     * - Details: the register
     * - About: the explanation, with its example sentences in boxes
     * - Examples: the grammar point's example sentences
     * - Synonyms and Antonyms: related grammar points and how they compare
     *
     * Sentences sit in outlined boxes and show the blank filled in,
     * followed by the translation;
     * kanji readings appear when the kanji is tapped. The page scrolls by
     * dragging it.
     */
    public class LearnView : Gtk.VBox {
        /** The user pressed Back. */
        public signal void finished ();
        /** The user went past the last grammar point: time for the quiz. */
        /**
         * The last grammar point was read; time for the study quiz.
         *
         * @param points the grammar points that were shown
         */
        public signal void study_requested (GenericArray<LearnPoint> points);

        internal BunproApi api;
        internal unowned MainWindow main_window;
        internal GenericArray<LearnPoint>? points;
        internal int index = 0;
        /** True once finished () has been emitted; late callbacks stop. */
        internal bool closed = false;

        internal Gtk.Label progress_label;
        internal Gtk.Viewport viewport;
        internal Gtk.Adjustment scroll;
        internal Gtk.Button next_button;
        /** Width of the text inside a card, in pixels. */
        internal int card_text_width;
        /** Grammar or vocabulary. */
        internal LearnKind kind;

        /**
         * @param api client used to load the grammar points
         * @param window main window, used to show error messages
         * @param preloaded grammar points already fetched by the home
         *     screen, or null to fetch them
         * @param kind grammar or vocabulary, used when fetching
         */
        public LearnView (BunproApi api, MainWindow window, GenericArray<LearnPoint>? preloaded,
            LearnKind kind = LearnKind.GRAMMAR) {
            Object (homogeneous: false, spacing: Ui.padding);
            set_border_width (Ui.padding);
            this.kind = kind;
            this.api = api;
            this.main_window = window;
            this.points = preloaded;
            card_text_width = Ui.content_width - card_padding () * 2 - 2;

            var back_button = Ui.button ("Back");
            back_button.clicked.connect (finish);
            progress_label = new Gtk.Label ("");
            progress_label.modify_font (Ui.font (1.0));

            viewport = new Gtk.Viewport (null, null);
            viewport.set_shadow_type (Gtk.ShadowType.NONE);
            var scroller = new Gtk.ScrolledWindow (null, null);
            scroller.set_policy (Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC);
            scroller.set_shadow_type (Gtk.ShadowType.NONE);
            scroller.add (viewport);
            scroll = scroller.get_vadjustment ();
            Ui.enable_drag_scroll (viewport, scroll);

            next_button = Ui.button ("Next", 1.1, ButtonStyle.PRIMARY);
            next_button.clicked.connect (next);
            var bottom = new Gtk.HBox (false, 0);
            bottom.pack_end (next_button, false, false, 0);

            pack_start (Ui.top_bar (back_button, "", progress_label), false, false, 0);
            pack_start (scroller, true, true, 0);
            pack_start (bottom, false, false, 0);
            show_message (kind == LearnKind.VOCAB ? "Loading words..." : "Loading grammar points...");
        }

        /**
         * Shows the first grammar point, loading the list first if needed.
         */
        public void start () {
            if (points != null) {
                show_first ();
                return;
            }
            next_button.set_sensitive (false);
            api.fetch_learn (kind, (loaded, error) => {
                if (closed) {
                    return;
                }
                if (error != null) {
                    main_window.ask (kind == LearnKind.VOCAB ? "Could not load words" : "Could not load grammar points", error.message, "Try Again", "Back",
                        (retry) => {
                            if (retry) {
                                start ();
                            } else {
                                finish ();
                            }
                        });
                    return;
                }
                points = loaded;
                show_first ();
            });
        }

        /**
         * Shows the first grammar point, or a message when there is none.
         */
        private void show_first () {
            if (points.length == 0) {
                next_button.set_sensitive (false);
                show_message (kind == LearnKind.VOCAB ? "There are no words to learn right now."
                    : "There are no grammar points to learn right now.");
                return;
            }
            show_point (0);
        }

        /** Padding inside cards, in pixels. */
        private static int card_padding () {
            return Ui.em / 3;
        }

        /**
         * Share of the content width for text inside a card, for
         * ReadingLabel.
         *
         * @param inset extra inset on each side, in pixels
         * @return the share
         */
        private double share (int inset = 0) {
            return (double) (card_text_width - inset * 2) / Ui.content_width;
        }

        /**
         * Replaces the page with a single centered message.
         *
         * @param text plain text
         */
        private void show_message (string text) {
            var label = new ReadingLabel (1.1, 0.9);
            label.set_markup (Markup.escape_text (text));
            var center = new Gtk.Alignment (0.5f, 0.5f, 0, 0);
            center.add (label);
            set_page (center);
        }

        /**
         * Puts a widget in the scroll area and scrolls to the top.
         *
         * @param page the new page
         */
        private void set_page (Gtk.Widget page) {
            var old = viewport.get_child ();
            if (old != null) {
                old.destroy ();
            }
            viewport.add (page);
            page.show_all ();
            scroll.set_value (0);
        }

        /**
         * Shows a grammar point.
         *
         * @param position index in the list
         */
        private void show_point (int position) {
            index = position;
            LearnPoint point = points[index];
            progress_label.set_text ("%d / %d".printf (index + 1, points.length));
            next_button.set_sensitive (true);

            var page = new Gtk.VBox (false, Ui.em / 2);
            page.pack_start (header (point), false, false, 0);
            if (point.is_vocab) {
                if (point.summary != "" || point.senses.length > 0) {
                    page.pack_start (dictionary_card (point), false, false, 0);
                }
                if (point.examples.length > 0) {
                    page.pack_start (examples_card (point), false, false, 0);
                }
                set_page (page);
                return;
            }
            page.pack_start (structure_card (point), false, false, 0);
            if (point.register_name != "") {
                page.pack_start (details_card (point), false, false, 0);
            }
            if (point.body.length > 0) {
                page.pack_start (about_card (point), false, false, 0);
            }
            if (point.examples.length > 0) {
                page.pack_start (examples_card (point), false, false, 0);
            }
            if (point.synonyms.length > 0) {
                page.pack_start (relations_card ("Synonyms", point.synonyms), false, false, 0);
            }
            if (point.antonyms.length > 0) {
                page.pack_start (relations_card ("Antonyms", point.antonyms), false, false, 0);
            }
            set_page (page);
        }

        /**
         * Title, meaning and caution, centered.
         *
         * @param point the grammar point
         * @return the widget
         */
        private Gtk.Widget header (LearnPoint point) {
            var box = new Gtk.VBox (false, Ui.em / 6);
            var title = new ReadingLabel (2.2, 1.0);
            title.set_reading_text (reading_text ("<b>%s</b>", point.title));
            box.pack_start (title, false, false, 0);
            var meaning = new ReadingLabel (1.2, 1.0);
            meaning.set_markup (TextUtils.html_to_pango (point.meaning));
            box.pack_start (meaning, false, false, 0);

            if (point.caution.strip () != "") {
                var caution = new ReadingLabel (0.9, 0.85);
                caution.set_reading_text (reading_text ("%s", point.caution));
                var row = new Gtk.HBox (false, Ui.em / 5);
                var icon_holder = new Gtk.Alignment (0.5f, 0.0f, 0, 0);
                icon_holder.add (new WarningIcon (Ui.em / 2));
                row.pack_start (icon_holder, false, false, 0);
                row.pack_start (caution, false, false, 0);
                var center = new Gtk.Alignment (0.5f, 0.0f, 0, 0);
                center.add (row);
                box.pack_start (center, false, false, Ui.em / 6);
            }
            return box;
        }

        /**
         * A word's definition, as in "Dictionary Definition" on the
         * website: Bunpro's summary, then the numbered senses grouped
         * under their part of speech.
         *
         * @param point the word
         * @return the card
         */
        private Gtk.Widget dictionary_card (LearnPoint point) {
            var card = new Card (card_padding ());
            card.content.pack_start (heading ("Dictionary Definition"), false, false, 0);
            if (point.summary.strip () != "") {
                card.content.pack_start (small_caption ("Bunpro Summary"), false, false, 0);
                var summary = new ReadingLabel (1.0, share (), false);
                summary.set_reading_text (reading_text ("%s", point.summary));
                card.content.pack_start (summary, false, false, Ui.em / 8);
            }
            string last_part = "";
            for (int i = 0; i < point.senses.length; i++) {
                string part = i < point.sense_parts.length ? point.sense_parts[i] : "";
                if (part != "" && part != last_part) {
                    card.content.pack_start (small_caption (part), false, false, Ui.em / 8);
                    last_part = part;
                }
                var sense = new ReadingLabel (1.0, share (), false);
                sense.set_markup ("%d.  %s".printf (i + 1, Markup.escape_text (point.senses[i])));
                card.content.pack_start (sense, false, false, 0);
            }
            return card;
        }

        /**
         * The standard and polite structures, one under the other.
         *
         * @param point the grammar point
         * @return the card
         */
        private Gtk.Widget structure_card (LearnPoint point) {
            var card = new Card (card_padding ());
            card.content.pack_start (heading ("Structure"), false, false, 0);
            add_structure (card, "Standard", point.casual_structure);
            add_structure (card, "Polite", point.polite_structure);
            return card;
        }

        /**
         * Adds a small gray caption and a structure to a card.
         *
         * @param card the card
         * @param caption "Standard" or "Polite"
         * @param html the structure
         */
        private void add_structure (Card card, string caption, string html) {
            if (html.strip () == "") {
                return;
            }
            card.content.pack_start (small_caption (caption), false, false, 0);
            var structure = new ReadingLabel (1.0, share (), false);
            structure.set_reading_text (reading_text ("%s", html));
            card.content.pack_start (structure, false, false, 0);
        }

        /**
         * The register ("Details" on the Bunpro website).
         *
         * @param point the grammar point
         * @return the card
         */
        private Gtk.Widget details_card (LearnPoint point) {
            var card = new Card (card_padding ());
            card.content.pack_start (heading ("Details"), false, false, 0);
            card.content.pack_start (small_caption ("Register"), false, false, 0);
            var register_label = new ReadingLabel (1.0, share (), false);
            register_label.set_markup (Markup.escape_text (point.register_name));
            card.content.pack_start (register_label, false, false, 0);
            return card;
        }

        /**
         * The explanation, block by block.
         *
         * @param point the grammar point
         * @return the card
         */
        private Gtk.Widget about_card (LearnPoint point) {
            var card = new Card (card_padding ());
            var about = new ReadingLabel (1.1, share (), false);
            about.set_reading_text (reading_text ("About %s", point.title));
            card.content.pack_start (about, false, false, 0);
            for (int i = 0; i < point.body.length; i++) {
                LearnBlock block = point.body[i];
                switch (block.kind) {
                    case LearnBlockKind.EXAMPLE:
                        card.content.pack_start (example_box (block.example), false, false, Ui.em / 8);
                        break;
                    case LearnBlockKind.HEADING:
                        var title = new ReadingLabel (1.0, share (), false);
                        title.set_reading_text (reading_text ("<b>%s</b>", block.html));
                        card.content.pack_start (title, false, false, Ui.em / 8);
                        break;
                    case LearnBlockKind.LIST_ITEM:
                        var item = new ReadingLabel (1.0, share (), false);
                        item.set_reading_text (reading_text ("• %s", block.html));
                        card.content.pack_start (item, false, false, 0);
                        break;
                    default:
                        var paragraph = new ReadingLabel (1.0, share (), false);
                        paragraph.set_reading_text (reading_text ("%s", block.html));
                        card.content.pack_start (paragraph, false, false, Ui.em / 8);
                        break;
                }
            }
            return card;
        }

        /**
         * The grammar point's example sentences.
         *
         * @param point the grammar point
         * @return the card
         */
        private Gtk.Widget examples_card (LearnPoint point) {
            var card = new Card (card_padding ());
            card.content.pack_start (heading ("Examples"), false, false, 0);
            for (int i = 0; i < point.examples.length; i++) {
                card.content.pack_start (example_box (point.examples[i]), false, false, Ui.em / 8);
            }
            return card;
        }

        /**
         * Synonyms or antonyms: for each, the other grammar point's title,
         * level and meaning, then how the two compare.
         *
         * @param title "Synonyms" or "Antonyms"
         * @param relations the related grammar points
         * @return the card
         */
        private Gtk.Widget relations_card (string title, GenericArray<LearnRelation> relations) {
            var card = new Card (card_padding ());
            card.content.pack_start (heading (title), false, false, 0);
            for (int i = 0; i < relations.length; i++) {
                LearnRelation related = relations[i];
                if (i > 0) {
                    card.content.pack_start (Ui.rule ("#BBBBBB"), false, false, Ui.em / 6);
                }
                var name = new ReadingLabel (1.1, share (), false);
                string level = related.level != ""
                    ? "  <span size=\"small\" foreground=\"#666666\">%s</span>".printf (Markup.escape_text (related.level))
                    : "";
                name.set_reading_text (reading_text ("<b>%s</b>" + level, related.title));
                card.content.pack_start (name, false, false, Ui.em / 10);
                if (related.meaning != "") {
                    var meaning = new ReadingLabel (0.9, share (), false);
                    meaning.set_markup ("<span foreground=\"#444444\">%s</span>".printf (
                        TextUtils.html_to_pango (related.meaning).strip ()));
                    card.content.pack_start (meaning, false, false, 0);
                }
                if (related.description.strip () != "") {
                    var description = new ReadingLabel (1.0, share (), false);
                    description.set_reading_text (reading_text ("%s", related.description));
                    card.content.pack_start (description, false, false, Ui.em / 10);
                }
            }
            return card;
        }

        /**
         * A box with a thick dark outline holding a sentence and, under it,
         * its translation.
         *
         * @param example the sentence
         * @return the box
         */
        private Gtk.Widget example_box (LearnExample example) {
            int padding = Ui.em / 4;
            var box = new Card (padding, int.max (Ui.em / 15, 3), 0.15);
            var sentence = new ReadingLabel (1.1, share (padding));
            sentence.set_reading_text (reading_text ("%s", example.sentence));
            box.content.pack_start (sentence, false, false, 0);
            if (example.translation.strip () != "") {
                var translation = new ReadingLabel (0.85, share (padding));
                translation.set_markup (TextUtils.html_to_pango (example.translation).strip ());
                box.content.pack_start (translation, false, false, 0);
            }
            return box;
        }

        /**
         * A bold section heading, left-aligned.
         *
         * @param text plain text
         * @return the label
         */
        private Gtk.Widget heading (string text) {
            var label = new ReadingLabel (1.1, share (), false);
            label.set_markup ("<b>%s</b>".printf (Markup.escape_text (text)));
            return label;
        }

        /**
         * A small gray caption, such as "Polite" or "Register".
         *
         * @param text plain text
         * @return the label
         */
        private Gtk.Widget small_caption (string text) {
            var label = new ReadingLabel (0.8, share (), false);
            label.set_markup ("<span foreground=\"#666666\">%s</span>".printf (Markup.escape_text (text)));
            return label;
        }

        /**
         * Turns HTML into text with tappable readings.
         *
         * @param format Pango markup around the text, with one "%s"
         * @param html the HTML
         * @return the text, ready for ReadingLabel.set_reading_text ()
         */
        private static ReadingText reading_text (string format, string html) {
            var text = new ReadingText ();
            string markup = TextUtils.html_to_pango (text.extract (html)).strip ();
            text.template = format.replace ("%s", markup);
            return text;
        }

        /**
         * Shows the next grammar point, or moves on to the study quiz after
         * the last one.
         */
        private void next () {
            if (points == null || closed) {
                return;
            }
            if (index + 1 >= points.length) {
                closed = true;
                study_requested (points);
                return;
            }
            show_point (index + 1);
        }

        /**
         * Leaves the learn screen and returns to the home screen.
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
