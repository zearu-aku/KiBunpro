namespace KiBunpro {
    /**
     * A kanji group and its reading, as written by Bunpro: 寝（ね）.
     *
     * The reading applies to the whole run of kanji right before the
     * parenthesis, so in 今日（きょう） it belongs to 今日.
     */
    public class Reading : Object {
        /** The kanji run, for example 今日. */
        public string kanji;
        /** The reading in kana, for example きょう. */
        public string reading;
        /** Whether the reading is currently shown. */
        public bool shown = false;
        /** Start of the group in the rendered text, in bytes. */
        public int start = 0;
        /** End (exclusive) of the group in the rendered text, in bytes. */
        public int end = 0;

        /**
         * @param kanji the kanji run
         * @param reading its reading in kana
         */
        public Reading (string kanji, string reading) {
            this.kanji = kanji;
            this.reading = reading;
        }
    }

    /**
     * Pango markup whose kanji readings can be shown and hidden one by one.
     *
     * Usage: pass every HTML snippet through extract () first, which
     * replaces each kanji（reading） group with a placeholder character.
     * Convert the result to Pango markup as usual (the placeholders are
     * ordinary text) and store it in template. render () then produces the
     * markup to show, with each group written as its kanji alone or as
     * kanji（reading）, and records where each group ended up so that a tap
     * can be mapped back to it with reading_at ().
     */
    public class ReadingText : Object {
        /** First private-use code point used as a placeholder. */
        private const unichar PLACEHOLDER_FIRST = 0xE000;
        /** Number of placeholders available. */
        private const int PLACEHOLDER_COUNT = 0x1800;

        /** Reading groups, indexed by placeholder. */
        public GenericArray<Reading> readings = new GenericArray<Reading> ();
        /** Pango markup containing the placeholders. */
        public string template = "";

        /**
         * Replaces the kanji（reading） groups of an HTML snippet with
         * placeholders and remembers them.
         *
         * Only full-width parentheses that contain nothing but kana count
         * as readings, so notes such as （と） after kana or (A) are kept.
         *
         * @param html HTML snippet from Bunpro
         * @return the snippet with placeholders
         */
        public string extract (string html) {
            if (!html.contains ("（")) {
                return html;
            }
            try {
                // Explicit ranges: \\p{Han} also matches 。 in recent PCRE.
                var group = new Regex ("([\\x{4E00}-\\x{9FFF}\\x{3400}-\\x{4DBF}\\x{F900}-\\x{FAFF}々〆ヶ]+)"
                    + "（([\\x{3041}-\\x{3096}\\x{30A1}-\\x{30FA}ー]+)）");
                return group.replace_eval (html, -1, 0, 0, (match, builder) => {
                    if (readings.length >= PLACEHOLDER_COUNT) {
                        builder.append (match.fetch (0));
                        return false;
                    }
                    builder.append_unichar (PLACEHOLDER_FIRST + readings.length);
                    readings.add (new Reading (match.fetch (1), match.fetch (2)));
                    return false;
                });
            } catch (RegexError e) {
                warning ("Could not find readings: %s", e.message);
                return html;
            }
        }

        /**
         * Builds the markup to show and updates the position of each group.
         *
         * Hidden readings show the kanji alone. Shown readings follow the
         * kanji in a smaller, gray （reading）.
         *
         * @return valid Pango markup
         */
        public string render () {
            // Positions are measured in the text Pango will display, that
            // is the template without tags and entities.
            string plain = TextUtils.strip_html (template);
            int shift = 0;
            int index = 0;
            unichar character;
            while (plain.get_next_char (ref index, out character)) {
                Reading? group = reading_for (character);
                if (group == null) {
                    continue;
                }
                int placeholder_length = character.to_string ().length;
                group.start = index - placeholder_length + shift;
                group.end = group.start + plain_text (group).length;
                shift += plain_text (group).length - placeholder_length;
            }

            var output = new StringBuilder ();
            index = 0;
            while (template.get_next_char (ref index, out character)) {
                Reading? group = reading_for (character);
                if (group == null) {
                    output.append_unichar (character);
                } else if (group.shown) {
                    output.append (Markup.escape_text (group.kanji));
                    output.append ("<span size=\"smaller\" foreground=\"#555555\">（%s）</span>".printf (
                        Markup.escape_text (group.reading)));
                } else {
                    output.append (Markup.escape_text (group.kanji));
                }
            }
            return output.str;
        }

        /**
         * Finds the group drawn at a position of the rendered text.
         *
         * @param byte_index position in the text of the last render ()
         * @return the group, or null if there is none at that position
         */
        public Reading? reading_at (int byte_index) {
            for (int i = 0; i < readings.length; i++) {
                Reading group = readings[i];
                if (byte_index >= group.start && byte_index < group.end) {
                    return group;
                }
            }
            return null;
        }

        /**
         * Returns the group of a placeholder character.
         *
         * @param character any character
         * @return the group, or null if the character is no placeholder
         */
        private Reading? reading_for (unichar character) {
            if (character < PLACEHOLDER_FIRST || character >= PLACEHOLDER_FIRST + readings.length) {
                return null;
            }
            return readings[(int) (character - PLACEHOLDER_FIRST)];
        }

        /**
         * Text of a group as it appears on screen.
         *
         * @param group the group
         * @return kanji, or kanji（reading） when shown
         */
        private static string plain_text (Reading group) {
            return group.shown ? "%s（%s）".printf (group.kanji, group.reading) : group.kanji;
        }
    }
}
