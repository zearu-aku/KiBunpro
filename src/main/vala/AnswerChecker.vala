namespace KiBunpro {
    /**
     * Outcome of comparing a typed answer with a review.
     */
    public enum AnswerVerdict {
        /** Nothing was typed; the submission is ignored. */
        EMPTY,
        /** The answer or one of the accepted alternatives (case A). */
        CORRECT,
        /** A valid answer that is not the one wanted; try again (case B). */
        RETRY,
        /** Anything else (case C). */
        INCORRECT
    }

    /**
     * Verdict plus the English explanation to show, if any.
     */
    public class AnswerResult : Object {
        /** Outcome of the check. */
        public AnswerVerdict verdict;
        /** English hint from Bunpro, or "" when there is none. */
        public string feedback;

        /**
         * @param verdict outcome of the check
         * @param feedback English hint to show, "" for none
         */
        public AnswerResult (AnswerVerdict verdict, string feedback) {
            this.verdict = verdict;
            this.feedback = feedback;
        }
    }

    /**
     * Compares typed answers with a review, following the spec's cases.
     */
    namespace AnswerChecker {
        /** Punctuation ignored at the end of an answer. */
        private const string TRAILING_PUNCTUATION = "。．.！!？?、,";

        /**
         * Normalizes an answer so that harmless differences do not count.
         *
         * Applies Unicode NFKC (full-width forms, composed dakuten), removes
         * all whitespace and drops trailing punctuation.
         *
         * @param input text typed by the user or found in the JSON
         * @return the normalized text
         */
        public string normalize (string input) {
            string text = input.normalize (-1, NormalizeMode.NFKC) ?? input;
            var builder = new StringBuilder ();
            int index = 0;
            unichar character;
            while (text.get_next_char (ref index, out character)) {
                if (!character.isspace ()) {
                    builder.append_unichar (character);
                }
            }
            string result = builder.str;
            bool trimmed = true;
            while (trimmed && result.length > 0) {
                trimmed = false;
                int last = result.index_of_nth_char (result.char_count () - 1);
                unichar tail = result.get_char (last);
                if (TRAILING_PUNCTUATION.index_of_char (tail) >= 0) {
                    result = result.substring (0, last);
                    trimmed = true;
                }
            }
            return result;
        }

        /**
         * Looks a normalized answer up in a hint table.
         *
         * @param table answer to English hint, as found in the JSON
         * @param normalized_input answer already passed through normalize ()
         * @return the hint ("" if the hint is empty), or null if not found
         */
        private string? find_hint (HashTable<string, string> table, string normalized_input) {
            string? found = null;
            table.foreach ((key, hint) => {
                if (found == null && normalize (key) == normalized_input) {
                    found = hint;
                }
            });
            return found;
        }

        /**
         * Decides what happens with a submitted answer.
         *
         * Order of the checks:
         * 1. the answer or an alternate_grammar entry: CORRECT (case A)
         * 2. an alternate_answers key: RETRY with its English hint (case B)
         * 3. a wrong_answers key: INCORRECT with its explanation (case C)
         * 4. anything else: INCORRECT without explanation (case C)
         *
         * @param item the review being answered
         * @param input text typed by the user
         * @return the verdict and the hint to show
         */
        public AnswerResult check (ReviewItem item, string input) {
            string typed = normalize (input);
            if (typed == "") {
                return new AnswerResult (AnswerVerdict.EMPTY, "");
            }
            if (normalize (item.answer) == typed) {
                return new AnswerResult (AnswerVerdict.CORRECT, "");
            }
            string? retry_hint = find_hint (item.alternate_answers, typed);
            if (retry_hint != null) {
                return new AnswerResult (AnswerVerdict.RETRY, retry_hint);
            }
            foreach (unowned string accepted in item.alternate_grammar) {
                if (normalize (accepted) == typed) {
                    return new AnswerResult (AnswerVerdict.CORRECT, "");
                }
            }
            string? wrong_hint = find_hint (item.wrong_answers, typed);
            return new AnswerResult (AnswerVerdict.INCORRECT, wrong_hint ?? "");
        }
    }
}
