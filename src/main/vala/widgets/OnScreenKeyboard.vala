namespace KiBunpro {
    /**
     * Keyboard drawn inside the application window.
     *
     * The Kindle system keyboard is not used: its Japanese mode always
     * offers kanji conversion, it cannot be reliably forced into kana mode
     * and it does not exist on a desktop. Bunpro only accepts kana, so the
     * KANA layout copies the look of the Kindle's kana keyboard (gojuon
     * columns from right to left, with ゛, ゜ and 大⇔小 keys) without any
     * conversion. The LATIN layout
     * is used to type the API key.
     *
     * Keys never take focus, so the cursor of the target entry is kept.
     */
    public class OnScreenKeyboard : Gtk.VBox {
        public enum Layout {
            KANA,
            LATIN
        }

        /*
         * Columns of the kana grid from left to right, as on the Kindle's
         * Japanese keyboard: each column is one row of the kana table, read
         * top to bottom, with あ on the right. "" leaves a cell empty.
         */
        private const string[] KANA_COLUMNS = {
            "わ を ん ？ ！",
            "ら り る れ ろ",
            "や _ ゆ _ よ",
            "ま み む め も",
            "は ひ ふ へ ほ",
            "な に ぬ ね の",
            "た ち つ て と",
            "さ し す せ そ",
            "か き く け こ",
            "あ い う え お"
        };
        private const int KANA_ROWS = 5;
        /** Width of the modifier column, in half kana columns. */
        private const int SIDE_WIDTH = 3;

        private const string[] LATIN_ROWS = {
            "1 2 3 4 5 6 7 8 9 0",
            "q w e r t y u i o p",
            "a s d f g h j k l -",
            "z x c v b n m _ . /"
        };

        /** Font size factor of the key labels. */
        private const double KEY_SCALE = 1.15;

        private const string DAKUTEN_KEY = "゛";
        private const string HANDAKUTEN_KEY = "゜";
        private const string SMALL_KEY = "大⇔小";
        private const string BACKSPACE_KEY = "⌫";
        private const string ENTER_KEY = "↵";

        internal unowned Gtk.Entry target;
        internal Layout layout;
        /** Katakana in the KANA layout, upper case in the LATIN layout. */
        internal bool alternate = false;
        internal Gtk.VBox rows_box;

        /**
         * @param target entry that receives the typed text; the enter key
         *     activates it
         * @param layout which keys to show
         */
        public OnScreenKeyboard (Gtk.Entry target, Layout layout) {
            Object (homogeneous: false, spacing: 0);
            this.target = target;
            this.layout = layout;
            // Like the Kindle keyboard: a line on top, then plain keys.
            pack_start (Ui.rule (), false, false, 0);
            rows_box = new Gtk.VBox (false, 0);
            rows_box.set_border_width (Ui.padding / 2);
            pack_start (rows_box, true, true, 0);
            rebuild ();
        }

        /**
         * Recreates all key buttons for the current layout and case.
         */
        private void rebuild () {
            foreach (Gtk.Widget child in rows_box.get_children ()) {
                rows_box.remove (child);
            }
            if (layout == Layout.KANA) {
                build_kana ();
            } else {
                build_latin ();
            }
            rows_box.show_all ();
        }

        /**
         * Builds the kana grid, the modifier column on its right and the
         * bottom row.
         */
        private void build_kana () {
            // The grid is counted in half columns: kana keys are two wide
            // and the modifier column on the right three wide, as on the
            // Kindle, so that 大⇔小 and ⌫ fit.
            var grid = new Gtk.Table (KANA_ROWS, KANA_COLUMNS.length * 2 + SIDE_WIDTH, true);
            for (int column = 0; column < KANA_COLUMNS.length; column++) {
                string[] keys = KANA_COLUMNS[column].split (" ");
                for (int row = 0; row < keys.length && row < KANA_ROWS; row++) {
                    if (keys[row] == "_") {
                        continue;
                    }
                    string text = alternate ? KanaUtils.string_to_katakana (keys[row]) : keys[row];
                    attach (grid, make_key (text, text), column * 2, 2, row);
                }
            }
            int side = KANA_COLUMNS.length * 2;
            attach (grid, make_action_key (DAKUTEN_KEY, () => modify (KanaUtils.toggle_dakuten)), side, SIDE_WIDTH, 0);
            attach (grid, make_action_key (HANDAKUTEN_KEY, () => modify (KanaUtils.toggle_handakuten)), side, SIDE_WIDTH, 1);
            attach (grid, make_action_key (SMALL_KEY, () => modify (KanaUtils.toggle_small), 0.8), side, SIDE_WIDTH, 2);
            attach (grid, make_key ("ー", "ー"), side, SIDE_WIDTH, 3);
            attach (grid, make_action_key (BACKSPACE_KEY, backspace), side, SIDE_WIDTH, 4);
            rows_box.pack_start (grid, false, false, 0);

            var bottom = new Gtk.HBox (true, 0);
            bottom.pack_start (make_action_key (alternate ? "かな" : "カナ", toggle_alternate), true, true, 0);
            bottom.pack_start (make_action_key ("Clear", clear), true, true, 0);
            bottom.pack_start (make_key ("、", "、"), true, true, 0);
            bottom.pack_start (make_key ("。", "。"), true, true, 0);
            bottom.pack_start (make_key ("～", "～"), true, true, 0);
            bottom.pack_start (make_action_key (ENTER_KEY, enter), true, true, 0);
            rows_box.pack_start (bottom, false, false, 0);
        }

        /**
         * Builds the rows of the Latin layout and its bottom row.
         */
        private void build_latin () {
            foreach (unowned string row in LATIN_ROWS) {
                var row_box = new Gtk.HBox (true, 0);
                foreach (unowned string key in row.split (" ")) {
                    string text = alternate ? key.up () : key;
                    row_box.pack_start (make_key (text, text), true, true, 0);
                }
                rows_box.pack_start (row_box, false, false, 0);
            }
            var bottom = new Gtk.HBox (true, 0);
            bottom.pack_start (make_action_key (alternate ? "abc" : "ABC", toggle_alternate), true, true, 0);
            bottom.pack_start (make_action_key ("Clear", clear), true, true, 0);
            bottom.pack_start (make_action_key (BACKSPACE_KEY, backspace), true, true, 0);
            bottom.pack_start (make_action_key (ENTER_KEY, enter), true, true, 0);
            rows_box.pack_start (bottom, false, false, 0);
        }

        /**
         * Puts a key in one cell of the grid.
         *
         * @param grid the table
         * @param key the key
         * @param column first half column
         * @param width number of half columns
         * @param row row index
         */
        private static void attach (Gtk.Table grid, Gtk.Widget key, int column, int width, int row) {
            grid.attach (key, column, column + width, row, row + 1,
                Gtk.AttachOptions.EXPAND | Gtk.AttachOptions.FILL,
                Gtk.AttachOptions.EXPAND | Gtk.AttachOptions.FILL, 0, 0);
        }

        /**
         * Creates a key that types text.
         *
         * @param label text on the key
         * @param value text inserted when pressed
         * @return the key button
         */
        private Gtk.Button make_key (string label, string value) {
            var key = create_button (label);
            key.clicked.connect (() => insert (value));
            return key;
        }

        /**
         * Creates a key that runs an action.
         *
         * @param label text on the key
         * @param action function run when pressed
         * @param scale font size factor of the label
         * @return the key button
         */
        private Gtk.Button make_action_key (string label, owned KeyAction action, double scale = KEY_SCALE) {
            var key = create_button (label, scale);
            key.clicked.connect (() => action ());
            return key;
        }

        /** Signature of the functions run by action keys. */
        private delegate void KeyAction ();

        /** Signature of the KanaUtils toggles used by the modifier keys. */
        private delegate unichar KanaToggle (unichar character);

        /**
         * Creates a text-only key, as on the Kindle keyboard.
         *
         * @param label text on the key
         * @param scale font size factor of the label
         * @return the button
         */
        private Gtk.Button create_button (string label, double scale = KEY_SCALE) {
            var key = Ui.button (label, scale, ButtonStyle.FLAT);
            key.set_name (Ui.KEY_WIDGET_NAME);
            // The keys share the available width; their text must not make
            // the keyboard wider than the screen.
            key.get_child ().set_size_request (1, -1);
            return key;
        }

        /**
         * Inserts text at the cursor, replacing any selection.
         *
         * @param text text to insert
         */
        private void insert (string text) {
            if (!target.editable) {
                return;
            }
            int start, end;
            if (target.get_selection_bounds (out start, out end)) {
                target.delete_text (start, end);
            }
            int position = target.get_position ();
            target.insert_text (text, -1, ref position);
            target.set_position (position);
        }

        /**
         * Deletes the selection, or the character before the cursor.
         */
        private void backspace () {
            if (!target.editable) {
                return;
            }
            int start, end;
            if (target.get_selection_bounds (out start, out end)) {
                target.delete_text (start, end);
                return;
            }
            int position = target.get_position ();
            if (position > 0) {
                target.delete_text (position - 1, position);
            }
        }

        /**
         * Empties the entry.
         */
        private void clear () {
            if (target.editable) {
                target.set_text ("");
            }
        }

        /**
         * Replaces the character before the cursor with its modified form,
         * for the ゛, ゜ and 大⇔小 keys.
         *
         * @param toggle function giving the modified form
         */
        private void modify (KanaToggle toggle) {
            if (!target.editable) {
                return;
            }
            int position = target.get_position ();
            if (position == 0) {
                return;
            }
            string text = target.get_text ();
            unichar previous = text.get_char (text.index_of_nth_char (position - 1));
            unichar next = toggle (previous);
            if (next == previous) {
                return;
            }
            target.delete_text (position - 1, position);
            int insert_at = position - 1;
            target.insert_text (next.to_string (), -1, ref insert_at);
            target.set_position (insert_at);
        }

        /**
         * The enter key: activates the entry, which submits the answer or
         * saves the settings.
         */
        private void enter () {
            target.activate ();
        }

        /**
         * Switches between hiragana and katakana, or lower and upper case.
         */
        private void toggle_alternate () {
            alternate = !alternate;
            rebuild ();
        }
    }
}
