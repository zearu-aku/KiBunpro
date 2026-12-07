/**
 * Kana helpers used by the on-screen keyboard.
 */
namespace KiBunpro.KanaUtils {
    /*
     * Pairs of plain and modified hiragana, two characters per entry, for
     * the three modifier keys of the keyboard.
     */
    private const string[] DAKUTEN_PAIRS = {
        "かが", "きぎ", "くぐ", "けげ", "こご",
        "さざ", "しじ", "すず", "せぜ", "そぞ",
        "ただ", "ちぢ", "つづ", "てで", "とど",
        "はば", "ひび", "ふぶ", "へべ", "ほぼ", "うゔ"
    };
    private const string[] HANDAKUTEN_PAIRS = {
        "はぱ", "ひぴ", "ふぷ", "へぺ", "ほぽ"
    };
    private const string[] SMALL_PAIRS = {
        "あぁ", "いぃ", "うぅ", "えぇ", "おぉ",
        "つっ", "やゃ", "ゆゅ", "よょ", "わゎ"
    };

    private const unichar HIRAGANA_FIRST = 0x3041;
    private const unichar HIRAGANA_LAST = 0x3096;
    private const unichar KATAKANA_FIRST = 0x30A1;
    private const unichar KATAKANA_LAST = 0x30F6;
    private const unichar KANA_OFFSET = 0x60;

    /**
     * Tells whether a character is a katakana that has a hiragana twin.
     *
     * @param character any Unicode character
     * @return true for katakana in the convertible range
     */
    public bool is_katakana (unichar character) {
        return character >= KATAKANA_FIRST && character <= KATAKANA_LAST;
    }

    /**
     * Converts a katakana character to hiragana.
     *
     * @param character any Unicode character
     * @return the hiragana twin, or the character unchanged
     */
    public unichar to_hiragana (unichar character) {
        return is_katakana (character) ? (unichar) (character - KANA_OFFSET) : character;
    }

    /**
     * Converts a hiragana character to katakana.
     *
     * @param character any Unicode character
     * @return the katakana twin, or the character unchanged
     */
    public unichar to_katakana (unichar character) {
        if (character >= HIRAGANA_FIRST && character <= HIRAGANA_LAST) {
            return (unichar) (character + KANA_OFFSET);
        }
        return character;
    }

    /**
     * Converts every hiragana in a string to katakana.
     *
     * @param text UTF-8 text
     * @return the text with hiragana replaced by katakana
     */
    public string string_to_katakana (string text) {
        var builder = new StringBuilder ();
        int index = 0;
        unichar character;
        while (text.get_next_char (ref index, out character)) {
            builder.append_unichar (to_katakana (character));
        }
        return builder.str;
    }

    /**
     * Looks a hiragana up in a list of pairs.
     *
     * @param hiragana character to look up
     * @param pairs two-character strings: plain form, modified form
     * @param plain set to the plain form of the matching pair
     * @param modified set to the modified form of the matching pair
     * @return true if the character is in one of the pairs
     */
    private bool find_pair (unichar hiragana, string[] pairs, out unichar plain, out unichar modified) {
        foreach (unowned string pair in pairs) {
            plain = pair.get_char (0);
            modified = pair.get_char (pair.index_of_nth_char (1));
            if (hiragana == plain || hiragana == modified) {
                return true;
            }
        }
        plain = 0;
        modified = 0;
        return false;
    }

    /**
     * Toggles a kana between its plain form and the form in pairs, keeping
     * katakana as katakana.
     *
     * @param character the character before the cursor
     * @param pairs plain/modified pairs to use
     * @return the toggled character, or the character unchanged
     */
    private unichar toggle (unichar character, string[] pairs) {
        bool katakana = is_katakana (character);
        unichar hiragana = to_hiragana (character);
        unichar plain, modified;
        unichar result;
        if (find_pair (hiragana, pairs, out plain, out modified)) {
            result = hiragana == modified ? plain : modified;
        } else {
            // ば and ぱ share the plain form は, so ゛ on ぱ gives ば and
            // ゜ on ば gives ぱ.
            unichar base_form = base_of (hiragana);
            if (base_form != hiragana && find_pair (base_form, pairs, out plain, out modified)) {
                result = modified;
            } else {
                return character;
            }
        }
        return katakana ? to_katakana (result) : result;
    }

    /**
     * Returns the plain form of a voiced or semi-voiced hiragana.
     *
     * @param hiragana any character
     * @return the plain form, or the character unchanged
     */
    private unichar base_of (unichar hiragana) {
        unichar plain, modified;
        if (find_pair (hiragana, DAKUTEN_PAIRS, out plain, out modified)
            || find_pair (hiragana, HANDAKUTEN_PAIRS, out plain, out modified)) {
            return plain;
        }
        return hiragana;
    }

    /**
     * The ゛ key: か becomes が and back, ぱ becomes ば.
     *
     * @param character the character before the cursor
     * @return the new character, or the character unchanged
     */
    public unichar toggle_dakuten (unichar character) {
        return toggle (character, DAKUTEN_PAIRS);
    }

    /**
     * The ゜ key: は becomes ぱ and back, ば becomes ぱ.
     *
     * @param character the character before the cursor
     * @return the new character, or the character unchanged
     */
    public unichar toggle_handakuten (unichar character) {
        return toggle (character, HANDAKUTEN_PAIRS);
    }

    /**
     * The 大⇔小 key: つ becomes っ and back, や becomes ゃ, and so on.
     *
     * @param character the character before the cursor
     * @return the new character, or the character unchanged
     */
    public unichar toggle_small (unichar character) {
        return toggle (character, SMALL_PAIRS);
    }
}
