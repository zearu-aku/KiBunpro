namespace KiBunpro {
    public errordomain ParseError {
        /** The text is not JSON or not a JSON object. */
        INVALID_JSON,
        /** A required member is missing. */
        MISSING_FIELD
    }

    /**
     * Turns Bunpro Frontend API responses into model objects.
     *
     * JSON is parsed with the vendored cJSON library (see cjson.vapi).
     */
    namespace ReviewParser {
        /**
         * Parses a JSON document whose root must be an object.
         *
         * @param json response body
         * @return the root object, which owns the whole document
         * @throws ParseError.INVALID_JSON if the body is not a JSON object
         */
        internal CJson.Node parse_root (string json) throws ParseError {
            CJson.Node? root = CJson.Node.parse (json);
            if (root == null) {
                throw new ParseError.INVALID_JSON ("The response is not valid JSON");
            }
            if (!root.is_object ()) {
                throw new ParseError.INVALID_JSON ("The response is not a JSON object");
            }
            return (owned) root;
        }

        /**
         * Formats a scalar JSON value as text.
         *
         * Whole numbers are written without a decimal point, so ids such as
         * 2330 stay "2330".
         *
         * @param node value to format (may be null)
         * @return the value as text, or "" for null, missing or non-scalars
         */
        internal string node_text (CJson.Node? node) {
            if (node == null) {
                return "";
            }
            if (node.is_string ()) {
                return node.valuestring ?? "";
            }
            if (node.is_number ()) {
                double value = node.valuedouble;
                if (value == Math.floor (value) && value.abs () < 1e15) {
                    return ((int64) value).to_string ();
                }
                return value.to_string ();
            }
            if (node.is_bool ()) {
                return node.is_true () ? "true" : "false";
            }
            return "";
        }

        /**
         * Reads an object member as text.
         *
         * @param object object to read from (may be null)
         * @param name member name
         * @return the value as text, or "" if missing or not a scalar
         */
        internal string get_text (CJson.Node? object, string name) {
            return object == null ? "" : node_text (object.get (name));
        }

        /**
         * Reads an object member that must itself be an object.
         *
         * @param object object to read from (may be null)
         * @param name member name
         * @return the child object, or null if missing or of another type
         */
        internal unowned CJson.Node? get_object (CJson.Node? object, string name) {
            if (object == null) {
                return null;
            }
            unowned CJson.Node? child = object.get (name);
            return (child != null && child.is_object ()) ? child : null;
        }

        /**
         * Reads an object member that must be an array.
         *
         * @param object object to read from (may be null)
         * @param name member name
         * @return the array, or null if missing or of another type
         */
        internal unowned CJson.Node? get_array (CJson.Node? object, string name) {
            if (object == null) {
                return null;
            }
            unowned CJson.Node? child = object.get (name);
            return (child != null && child.is_array ()) ? child : null;
        }

        /**
         * Fills a table from an object of the form
         * ``{"answer": {"en": "...", "es": "..."}}``, keeping English.
         *
         * Bunpro sends ``[]`` instead of ``{}`` when there are no entries;
         * that and any other shape are treated as empty.
         *
         * @param object object that holds the member
         * @param name member name (alternate_answers or wrong_answers)
         * @param table table to fill
         */
        private void read_hint_table (CJson.Node? object, string name, HashTable<string, string> table) {
            unowned CJson.Node? hints = get_object (object, name);
            if (hints == null) {
                return;
            }
            for (unowned CJson.Node? entry = hints.child; entry != null; entry = entry.next) {
                if (entry.name != null) {
                    table.insert (entry.name, get_text (entry.is_object () ? entry : null, "en"));
                }
            }
        }

        /**
         * Finds the ``id`` of a relationship such as study_question.
         *
         * @param data the review's ``data`` object
         * @param name relationship name
         * @return the related id, or "" if missing
         */
        private string relationship_id (CJson.Node data, string name) {
            return get_text (get_object (get_object (get_object (data, "relationships"), name), "data"), "id");
        }

        /**
         * Finds the attributes of an included resource.
         *
         * Looks for the exact type and id first and falls back to the first
         * resource of that type, so a missing relationship still works.
         *
         * @param included the ``included`` array of one review
         * @param type resource type, for example "study_question"
         * @param id resource id from the relationship, or ""
         * @return the ``attributes`` object, or null if none matches
         */
        internal unowned CJson.Node? find_included (CJson.Node? included, string type, string id) {
            if (included == null) {
                return null;
            }
            unowned CJson.Node? fallback = null;
            for (unowned CJson.Node? resource = included.child; resource != null; resource = resource.next) {
                if (!resource.is_object () || get_text (resource, "type") != type) {
                    continue;
                }
                unowned CJson.Node? attributes = get_object (resource, "attributes");
                if (get_text (resource, "id") == id) {
                    return attributes;
                }
                if (fallback == null) {
                    fallback = attributes;
                }
            }
            return fallback;
        }

        /**
         * Builds one ReviewItem from an element of ``pending_wrapup`` or
         * ``pending_attempt``.
         *
         * @param entry object with ``data`` and ``included``
         * @return the review
         * @throws ParseError.MISSING_FIELD if the review id or question is missing
         */
        private ReviewItem parse_item (CJson.Node entry) throws ParseError {
            unowned CJson.Node? data = get_object (entry, "data");
            if (data == null || get_text (data, "id") == "") {
                throw new ParseError.MISSING_FIELD ("A review has no data.id");
            }
            unowned CJson.Node? included = get_array (entry, "included");
            unowned CJson.Node? question = find_included (included, "study_question",
                relationship_id (data, "study_question"));
            if (question == null) {
                throw new ParseError.MISSING_FIELD ("Review %s has no study question", get_text (data, "id"));
            }
            unowned CJson.Node? review = get_object (data, "attributes");
            var item = new ReviewItem ();
            item.review_id = get_text (data, "id");
            item.is_vocab = get_text (review, "reviewable_type") == "Vocab"
                || get_text (get_object (get_object (get_object (data, "relationships"), "reviewable"), "data"),
                    "type") == "vocab";
            // The grammar point, or the word for vocabulary reviews; both
            // have title, meaning and nuances.
            unowned CJson.Node? grammar = find_included (included, item.is_vocab ? "vocab" : "grammar_point",
                relationship_id (data, "reviewable"));
            item.content = get_text (question, "content");
            item.answer = get_text (question, "answer");
            item.kanji_answer = get_text (question, "kanji_answer");
            item.tense = get_text (question, "tense");
            item.word_prompt = get_text (question, "word_prompt");
            item.translation = get_text (question, "translation");
            item.grammar_title = get_text (grammar, "title");
            item.nuance = get_text (grammar, "nuance");
            item.nuance_translation = get_text (grammar, "nuance_translation");
            item.meaning = get_text (grammar, "meaning");
            if (item.is_vocab) {
                string furigana = get_text (grammar, "furigana");
                item.word = furigana != "" ? furigana : get_text (grammar, "title");
                item.word_kana = get_text (grammar, "kana");
            }
            // A question without an answer to type (question_type
            // "readonly") can only be a flashcard.
            item.flashcard = get_text (review, "default_input_type") == "Flashcard"
                || (item.answer == "" && item.kanji_answer == "");

            unowned CJson.Node? alternates = get_array (question, "alternate_grammar");
            if (alternates != null) {
                string[] accepted = {};
                for (unowned CJson.Node? node = alternates.child; node != null; node = node.next) {
                    if (node.is_string ()) {
                        accepted += node.valuestring;
                    }
                }
                item.alternate_grammar = accepted;
            }
            read_hint_table (question, "alternate_answers", item.alternate_answers);
            read_hint_table (question, "wrong_answers", item.wrong_answers);
            return item;
        }

        /** Lists of reviews in a quiz_index response, in the order to show. */
        private const string[] PENDING_LISTS = { "pending_attempt", "pending_wrapup" };

        /**
         * Parses the response of ``reviews/quiz_index``.
         *
         * The reviews to answer are in ``pending_wrapup`` (reviews missed
         * earlier in the session, to go over again) and ``pending_attempt``.
         * Both have the same structure. Attempts come first, then wrap-ups,
         * each in the order Bunpro sent them; ReviewItem.is_wrapup tells
         * them apart (see ReviewQueue for the order they are asked in).
         *
         * @param json response body
         * @return the session id and its reviews
         * @throws ParseError if the body is not the expected JSON
         */
        public ReviewSession parse_quiz_index (string json) throws ParseError {
            CJson.Node root = parse_root (json);
            string session_id = get_text (root, "review_session_id");
            if (session_id == "") {
                throw new ParseError.MISSING_FIELD ("review_session_id is missing");
            }
            var session = new ReviewSession ();
            session.session_id = int64.parse (session_id);

            foreach (unowned string list_name in PENDING_LISTS) {
                unowned CJson.Node? pending = get_array (root, list_name);
                if (pending == null) {
                    continue;
                }
                for (unowned CJson.Node? entry = pending.child; entry != null; entry = entry.next) {
                    if (entry.is_object ()) {
                        ReviewItem item = parse_item (entry);
                        item.is_wrapup = list_name == "pending_wrapup";
                        session.items.add (item);
                    }
                }
            }
            return session;
        }

        /**
         * Parses the response of ``user/due``.
         *
         * @param json body such as {"total_due_grammar":206,"total_due_vocab":46}
         * @return both counts (a missing vocabulary count is 0)
         * @throws ParseError if the body or total_due_grammar is missing
         */
        public DueCounts parse_due (string json) throws ParseError {
            CJson.Node root = parse_root (json);
            string grammar = get_text (root, "total_due_grammar");
            if (grammar == "") {
                throw new ParseError.MISSING_FIELD ("total_due_grammar is missing");
            }
            var due = new DueCounts ();
            due.grammar = int.parse (grammar);
            due.vocab = int.parse (get_text (root, "total_due_vocab"));
            return due;
        }
    }
}
