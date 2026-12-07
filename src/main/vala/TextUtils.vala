/**
 * Helpers to turn Bunpro's HTML snippets into text the GTK UI can show.
 */
namespace KiBunpro.TextUtils {
    /**
     * Decodes the HTML entities that appear in Bunpro content.
     *
     * Handles the common named entities and decimal/hexadecimal numeric
     * references. ``&amp;`` is decoded last so that ``&amp;lt;`` becomes
     * ``&lt;`` and not ``<``.
     *
     * @param text text that may contain entities
     * @return the text with entities replaced by their characters
     */
    public string decode_entities (string text) {
        if (!text.contains ("&")) {
            return text;
        }
        string result = text
            .replace ("&nbsp;", " ")
            .replace ("&lt;", "<")
            .replace ("&gt;", ">")
            .replace ("&quot;", "\"")
            .replace ("&#39;", "'")
            .replace ("&apos;", "'");
        try {
            var numeric = new Regex ("&#(x[0-9a-fA-F]+|[0-9]+);");
            result = numeric.replace_eval (result, -1, 0, 0, (match, builder) => {
                string value = match.fetch (1);
                uint64 code_point = value.has_prefix ("x")
                    ? uint64.parse (value.substring (1), 16)
                    : uint64.parse (value, 10);
                unichar character = (unichar) code_point;
                if (code_point > 0 && character.validate ()) {
                    builder.append_unichar (character);
                } else {
                    builder.append (match.fetch (0));
                }
                return false;
            });
        } catch (RegexError e) {
            warning ("Could not decode numeric entities: %s", e.message);
        }
        return result.replace ("&amp;", "&");
    }

    /**
     * Removes all HTML tags and decodes entities, keeping only the text.
     *
     * ``<br>`` tags become new lines. This is what the spec asks for with
     * tags such as ``<span class="gp-popout" data-gp-id="72">``, which only
     * matter to the web client.
     *
     * @param html HTML snippet from Bunpro
     * @return plain text
     */
    public string strip_html (string html) {
        try {
            var line_break = new Regex ("<br\\s*/?>", RegexCompileFlags.CASELESS);
            var tag = new Regex ("</?[a-zA-Z][^<>]*>");
            string text = line_break.replace (html, -1, 0, "\n");
            text = tag.replace (text, -1, 0, "");
            return decode_entities (text);
        } catch (RegexError e) {
            warning ("Could not strip HTML: %s", e.message);
            return html;
        }
    }

    /**
     * Collapses runs of ASCII white space (including line breaks) into one
     * space, as a browser does. Full-width spaces are kept.
     *
     * @param text text from between HTML tags
     * @return the text with collapsed white space
     */
    public string collapse_spaces (string text) {
        if (!(" " in text) && !("\n" in text) && !("\r" in text) && !("\t" in text)) {
            return text;
        }
        try {
            return new Regex ("[ \t\r\n]+").replace_literal (text, -1, 0, " ");
        } catch (RegexError e) {
            return text;
        }
    }

    /**
     * Converts an HTML snippet into Pango markup for a Gtk.Label.
     *
     * All tags are dropped except emphasis: ``<strong>``/``<b>`` become
     * bold, ``<em>``/``<i>`` italic, ``<del>`` struck through and ``<u>``
     * underlined, as on the web client. ``<br>`` becomes a new line and
     * other white space is collapsed as in HTML.
     * Unbalanced tags are tolerated: stray closing tags are ignored and
     * unclosed ones are closed at the end, so the result is always valid
     * markup.
     *
     * @param html HTML snippet from Bunpro
     * @return valid Pango markup
     */
    public string html_to_pango (string html) {
        var output = new StringBuilder ();
        var open_tags = new GenericArray<string> ();
        Regex tag;
        try {
            tag = new Regex ("<(/?)([a-zA-Z][a-zA-Z0-9]*)\\b[^<>]*>");
        } catch (RegexError e) {
            return Markup.escape_text (strip_html (html));
        }

        MatchInfo match;
        int last_end = 0;
        tag.match (html, 0, out match);
        while (match.matches ()) {
            int start, end;
            match.fetch_pos (0, out start, out end);
            output.append (Markup.escape_text (decode_entities (collapse_spaces (html.substring (last_end, start - last_end)))));
            last_end = end;

            bool closing = match.fetch (1) == "/";
            string name = match.fetch (2).down ();
            string? pango = null;
            if (name == "strong" || name == "b") {
                pango = "b";
            } else if (name == "em" || name == "i") {
                pango = "i";
            } else if (name == "del" || name == "s" || name == "strike") {
                pango = "s";
            } else if (name == "u") {
                pango = "u";
            } else if (name == "br") {
                output.append ("\n");
            }

            if (pango != null) {
                if (!closing) {
                    output.append ("<%s>".printf (pango));
                    open_tags.add (pango);
                } else if (open_tags.length > 0 && open_tags[open_tags.length - 1] == pango) {
                    output.append ("</%s>".printf (pango));
                    open_tags.remove_index (open_tags.length - 1);
                }
            }
            try {
                match.next ();
            } catch (RegexError e) {
                break;
            }
        }
        output.append (Markup.escape_text (decode_entities (collapse_spaces (html.substring (last_end)))));
        for (int i = open_tags.length - 1; i >= 0; i--) {
            output.append ("</%s>".printf (open_tags[i]));
        }
        return output.str;
    }

    /** Pango attributes of the tense: small and gray, on a black line. */
    private const string TENSE_ATTRIBUTES = "size=\"x-small\" foreground=\"#666666\"";

    /**
     * Builds the Pango markup of a question with the tense written on the
     * blank.
     *
     * The ``____`` blank of a cloze question is replaced by the tense in
     * small gray underlined text, so the tense sits on the line the user
     * has to fill in. If the content has no blank, the tense is shown on
     * its own line above the sentence instead. A word prompt (the word to
     * conjugate, when Bunpro gives one) follows the sentence in
     * parentheses.
     *
     * @param content_html question content from Bunpro (HTML)
     * @param tense tense hint, for example "Negative non-past, Standard"
     * @param word_prompt_html word prompt from Bunpro (HTML), "" for none
     * @return valid Pango markup
     */
    public string question_markup (string content_html, string tense, string word_prompt_html = "") {
        string sentence = html_to_pango (content_html);
        string prompt = Markup.escape_text (strip_html (word_prompt_html).strip ());
        if (prompt != "") {
            sentence += "（%s）".printf (prompt);
        }
        string clean_tense = strip_html (tense).strip ();
        string blank = clean_tense == ""
            ? "<u>　　　　</u>"
            : "<span underline=\"single\" underline_color=\"#000000\" %s> %s </span>".printf (
                TENSE_ATTRIBUTES, Markup.escape_text (clean_tense));
        try {
            var blank_pattern = new Regex ("_{3,}");
            if (blank_pattern.match (sentence)) {
                return blank_pattern.replace_literal (sentence, -1, 0, blank);
            }
        } catch (RegexError e) {
            warning ("Could not place the tense on the blank: %s", e.message);
        }
        if (clean_tense == "") {
            return sentence;
        }
        return "<span %s>%s</span>\n%s".printf (TENSE_ATTRIBUTES, Markup.escape_text (clean_tense), sentence);
    }
}
