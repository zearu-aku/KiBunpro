namespace KiBunpro {
    /** Application version, shown in the User-Agent and in --version. */
    public const string VERSION = "0.1.0";

    /** Which reviews to do, as in the Review menu of the Bunpro dashboard. */
    public enum ReviewFilter {
        /** Grammar and vocabulary. */
        ALL,
        /** Grammar only. */
        GRAMMAR,
        /** Vocabulary only. */
        VOCAB;

        /**
         * The ``only_review`` value of quiz_index and of review updates.
         *
         * @return "GrammarPoint", "Vocab", or "" for all reviews
         */
        public string only_review () {
            switch (this) {
                case ReviewFilter.GRAMMAR:
                    return "GrammarPoint";
                case ReviewFilter.VOCAB:
                    return "Vocab";
                default:
                    return "";
            }
        }

        /**
         * Name stored in settings.ini.
         *
         * @return "all", "grammar" or "vocab"
         */
        public string to_key () {
            switch (this) {
                case ReviewFilter.GRAMMAR:
                    return "grammar";
                case ReviewFilter.VOCAB:
                    return "vocab";
                default:
                    return "all";
            }
        }

        /**
         * Reads a name stored by to_key ().
         *
         * @param key "all", "grammar" or "vocab"
         * @return the filter; ALL for anything else
         */
        public static ReviewFilter from_key (string key) {
            switch (key) {
                case "grammar":
                    return ReviewFilter.GRAMMAR;
                case "vocab":
                    return ReviewFilter.VOCAB;
                default:
                    return ReviewFilter.ALL;
            }
        }

        /**
         * Label in the Review menu.
         *
         * @return the label
         */
        public string label () {
            switch (this) {
                case ReviewFilter.GRAMMAR:
                    return "Grammar Only";
                case ReviewFilter.VOCAB:
                    return "Vocab Only";
                default:
                    return "All Reviews";
            }
        }
    }

    /** What to learn: the grammar deck or the vocabulary deck. */
    public enum LearnKind {
        GRAMMAR,
        VOCAB;

        /**
         * The ``deck_type`` of matching decks in GET user/queue.
         *
         * @return "grammar" or "vocab"
         */
        public string deck_type () {
            return this == LearnKind.VOCAB ? "vocab" : "grammar";
        }

        /**
         * Reads a name stored by deck_type ().
         *
         * @param key "grammar" or "vocab"
         * @return the kind; GRAMMAR for anything else
         */
        public static LearnKind from_key (string key) {
            return key == "vocab" ? LearnKind.VOCAB : LearnKind.GRAMMAR;
        }

        /**
         * Label in the Learn menu.
         *
         * @return the label
         */
        public string label () {
            return this == LearnKind.VOCAB ? "Vocab" : "Grammar";
        }
    }

    /**
     * Number of reviews due (GET user/due).
     */
    public class DueCounts : Object {
        /** Grammar reviews due. */
        public int grammar = 0;
        /** Vocabulary reviews due. */
        public int vocab = 0;

        /**
         * The number of reviews a filter would give.
         *
         * @param filter the filter
         * @return the count
         */
        public int for_filter (ReviewFilter filter) {
            switch (filter) {
                case ReviewFilter.GRAMMAR:
                    return grammar;
                case ReviewFilter.VOCAB:
                    return vocab;
                default:
                    return grammar + vocab;
            }
        }
    }

    /**
     * One review (grammar or vocabulary) taken from the quiz_index
     * response.
     *
     * The fields come from three places in the JSON: the review itself
     * (``data``), its study question and its grammar point (both in
     * ``included``). All strings are kept as delivered by Bunpro, HTML
     * included; the UI is responsible for cleaning them up for display.
     */
    public class ReviewItem : Object {
        /**
         * True for reviews from ``pending_wrapup``: questions missed earlier
         * in the session. Their answer is not revealed after a miss.
         */
        public bool is_wrapup = false;
        /** Review id (``data.id``), used in the update URL. */
        public string review_id = "";
        /** True for vocabulary reviews (reviewable_type "Vocab"). */
        public bool is_vocab = false;
        /**
         * True when the review is a flashcard (the default for vocabulary
         * on Bunpro): the user reveals the answer and grades it, instead
         * of typing it.
         */
        public bool flashcard = false;
        /** For vocabulary: the word, with readings when it has kanji. */
        public string word = "";
        /** For vocabulary: the word's reading in kana. */
        public string word_kana = "";
        /** Question sentence with HTML and a ``____`` blank. */
        public string content = "";
        /** Expected answer in kana. */
        public string answer = "";
        /** Expected answer with kanji and readings, shown after a miss. */
        public string kanji_answer = "";
        /** Tense hint, written over the blank. */
        public string tense = "";
        /**
         * Word to conjugate (HTML, may contain readings), shown after the
         * sentence. Empty for most questions.
         */
        public string word_prompt = "";
        /** English translation of the sentence (may contain HTML). */
        public string translation = "";
        /** Title of the grammar point (or the word, for vocabulary). */
        public string grammar_title = "";
        /** Japanese nuance of the grammar point or word (may contain HTML). */
        public string nuance = "";
        /** English nuance of the grammar point or word (may contain HTML). */
        public string nuance_translation = "";
        /** Short English meaning of the grammar point or word. */
        public string meaning = "";
        /** Other answers that are accepted as correct. */
        public string[] alternate_grammar = {};
        /** Answers that are valid but not wanted: answer to English hint. */
        public HashTable<string, string> alternate_answers =
            new HashTable<string, string> (str_hash, str_equal);
        /** Common mistakes: answer to English explanation. */
        public HashTable<string, string> wrong_answers =
            new HashTable<string, string> (str_hash, str_equal);
    }

    /**
     * A batch of reviews returned by one quiz_index call.
     */
    public class ReviewSession : Object {
        /** Id that must be echoed back in every update request. */
        public int64 session_id = 0;
        /**
         * ``only_review`` of the request that loaded the batch, echoed in
         * every update: "GrammarPoint", "Vocab", or "" for all reviews.
         */
        public string only_review = "";
        /** Reviews in the order Bunpro returned them. */
        public GenericArray<ReviewItem> items = new GenericArray<ReviewItem> ();
    }
}

namespace KiBunpro {
    /**
     * An example sentence of a grammar point: the sentence with its blank
     * filled in, and its English translation.
     */
    public class LearnExample : Object {
        /** Japanese sentence (HTML, may contain readings). */
        public string sentence = "";
        /** English translation (HTML). */
        public string translation = "";
    }

    /**
     * A grammar point related to the one being learned (a synonym or an
     * antonym), with Bunpro's explanation of how the two compare.
     */
    public class LearnRelation : Object {
        /** Title of the other grammar point, with readings when it has kanji. */
        public string title = "";
        /** English meaning of the other grammar point. */
        public string meaning = "";
        /** JLPT level, for example "N4"; "" if unknown. */
        public string level = "";
        /** How the two grammar points compare (HTML). */
        public string description = "";
    }

    /** Kind of a LearnBlock. */
    public enum LearnBlockKind {
        /** A paragraph of text. */
        PARAGRAPH,
        /** A heading, such as "Caution". */
        HEADING,
        /** An item of a bulleted list. */
        LIST_ITEM,
        /** An example sentence (see LearnBlock.example). */
        EXAMPLE
    }

    /**
     * One block of a grammar point's explanation, in reading order.
     */
    public class LearnBlock : Object {
        /** What the block is. */
        public LearnBlockKind kind;
        /** Inline HTML of the text, for every kind but EXAMPLE. */
        public string html = "";
        /** The sentence, for EXAMPLE blocks. */
        public LearnExample? example = null;

        /**
         * @param kind what the block is
         * @param html inline HTML of the text
         */
        public LearnBlock (LearnBlockKind kind, string html) {
            this.kind = kind;
            this.html = html;
        }
    }

    /**
     * A grammar point to learn, from the ``content`` of GET learn.
     */
    public class LearnPoint : Object {
        /** Grammar point or word id. */
        public string id = "";
        /** True for a word (``data.type`` "vocab") instead of grammar. */
        public bool is_vocab = false;
        /** For words: the reading in kana. */
        public string reading = "";
        /** For words: Bunpro's one-line summary (English nuance). */
        public string summary = "";
        /**
         * For words: the dictionary senses, in order; each is the
         * meanings of one sense, for example "name, given name".
         */
        public string[] senses = {};
        /** For words: part of speech of each sense, for example "Noun". */
        public string[] sense_parts = {};
        /**
         * Id of the deck it comes from (``deck`` of GET learn), sent back
         * when the study quiz is requested; "" if unknown.
         */
        public string deck_id = "";
        /** Title, with kanji and readings when Bunpro has them. */
        public string title = "";
        /** English meaning. */
        public string meaning = "";
        /** Warning about the grammar point (HTML), "" for none. */
        public string caution = "";
        /** Standard (casual) structure (HTML). */
        public string casual_structure = "";
        /** Polite structure (HTML). */
        public string polite_structure = "";
        /** Register, for example "Formal". */
        public string register_name = "";
        /** The explanation ("About ..."), in order. */
        public GenericArray<LearnBlock> body = new GenericArray<LearnBlock> ();
        /** Example sentences, in Bunpro's order. */
        public GenericArray<LearnExample> examples = new GenericArray<LearnExample> ();
        /** Grammar points with a similar meaning. */
        public GenericArray<LearnRelation> synonyms = new GenericArray<LearnRelation> ();
        /** Grammar points with the opposite meaning. */
        public GenericArray<LearnRelation> antonyms = new GenericArray<LearnRelation> ();
    }
}
