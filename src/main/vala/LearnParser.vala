namespace KiBunpro.LearnParser {
    /**
     * Parses the response of GET ``learn``.
     *
     * The response has a ``content`` array with one entry per grammar
     * point, each made of ``data`` (the grammar point) and ``included``
     * (its study questions, write-up, vocabulary and more).
     *
     * @param json response body
     * @return the grammar points, in order
     * @throws ParseError if the body is not the expected JSON
     */
    public GenericArray<LearnPoint> parse_learn (string json) throws ParseError {
        CJson.Node root = ReviewParser.parse_root (json);
        unowned CJson.Node? content = ReviewParser.get_array (root, "content");
        if (content == null) {
            throw new ParseError.MISSING_FIELD ("content is missing");
        }
        string deck_id = ReviewParser.get_text (
            ReviewParser.get_object (ReviewParser.get_object (root, "deck"), "data"), "id");
        var points = new GenericArray<LearnPoint> ();
        for (unowned CJson.Node? entry = content.child; entry != null; entry = entry.next) {
            if (entry.is_object ()) {
                LearnPoint point = parse_point (entry);
                point.deck_id = deck_id;
                points.add (point);
            }
        }
        return points;
    }

    /**
     * Builds one LearnPoint from an element of ``content``.
     *
     * @param entry object with ``data`` and ``included``
     * @return the grammar point
     */
    private LearnPoint parse_point (CJson.Node entry) {
        unowned CJson.Node? data = ReviewParser.get_object (entry, "data");
        unowned CJson.Node? attributes = ReviewParser.get_object (data, "attributes");
        unowned CJson.Node? included = ReviewParser.get_array (entry, "included");

        var point = new LearnPoint ();
        point.id = ReviewParser.get_text (data, "id");
        if (ReviewParser.get_text (data, "type") == "vocab") {
            parse_word (point, attributes);
            point.examples = ordered_examples (data, included);
            return point;
        }
        // furigana is the title with kanji and readings, when it has kanji.
        string furigana = ReviewParser.get_text (attributes, "furigana");
        point.title = furigana != "" ? furigana : ReviewParser.get_text (attributes, "title");
        point.meaning = ReviewParser.get_text (attributes, "meaning");
        point.caution = ReviewParser.get_text (attributes, "caution");
        point.casual_structure = ReviewParser.get_text (attributes, "casual_structure");
        point.polite_structure = ReviewParser.get_text (attributes, "polite_structure");
        point.register_name = ReviewParser.get_text (attributes, "register_translation");

        var examples_by_id = read_examples (included);
        point.examples = ordered_examples (data, included);
        read_relations (data, included, point);
        unowned CJson.Node? writeup = ReviewParser.find_included (included, "writeup", "");
        point.body = parse_body (ReviewParser.get_text (writeup, "body"), examples_by_id);
        return point;
    }

    /**
     * Fills a LearnPoint with a word (an entry of GET learn for a
     * vocabulary deck): title, reading, meaning, Bunpro's summary and the
     * dictionary senses with their parts of speech.
     *
     * @param point the point to fill (its id is set)
     * @param attributes the word's attributes
     */
    private void parse_word (LearnPoint point, CJson.Node? attributes) {
        point.is_vocab = true;
        string furigana = ReviewParser.get_text (attributes, "furigana");
        point.title = furigana != "" ? furigana : ReviewParser.get_text (attributes, "title");
        point.reading = ReviewParser.get_text (attributes, "kana");
        point.meaning = ReviewParser.get_text (attributes, "meaning");
        point.summary = ReviewParser.get_text (attributes, "nuance_translation");

        unowned CJson.Node? senses = ReviewParser.get_array (
            ReviewParser.get_object (attributes, "jmdict_data"), "sense");
        if (senses == null) {
            return;
        }
        string[] texts = {};
        string[] parts = {};
        for (unowned CJson.Node? sense = senses.child; sense != null; sense = sense.next) {
            string[] glosses = {};
            unowned CJson.Node? gloss_list = ReviewParser.get_array (sense, "gloss");
            if (gloss_list != null) {
                for (unowned CJson.Node? gloss = gloss_list.child; gloss != null; gloss = gloss.next) {
                    string lang = ReviewParser.get_text (gloss, "lang");
                    if (lang == "" || lang == "eng") {
                        glosses += ReviewParser.get_text (gloss, "text");
                    }
                }
            }
            if (glosses.length == 0) {
                continue;
            }
            string[] part_names = {};
            unowned CJson.Node? part_list = ReviewParser.get_array (sense, "partOfSpeech");
            if (part_list != null) {
                for (unowned CJson.Node? part = part_list.child; part != null; part = part.next) {
                    part_names += part_of_speech_name (ReviewParser.node_text (part));
                }
            }
            texts += string.joinv (", ", glosses);
            parts += string.joinv (", ", part_names);
        }
        point.senses = texts;
        point.sense_parts = parts;
    }

    /**
     * Turns a JMdict part-of-speech code into the name Bunpro shows.
     *
     * @param code for example "n" or "v5r"
     * @return for example "Noun" or "う-verb (る)"; the code if unknown
     */
    public string part_of_speech_name (string code) {
        switch (code) {
            case "n": return "Noun";
            case "pn": return "Pronoun";
            case "adv": return "Adverb";
            case "adv-to": return "と-adverb";
            case "adj-i": return "い-adjective";
            case "adj-ix": return "い-adjective (良い)";
            case "adj-na": return "な-adjective";
            case "adj-no": return "の-adjective";
            case "adj-pn": return "Pre-noun adjectival";
            case "adj-t": return "たる-adjective (formal)";
            case "adj-f": return "Prenominal noun/verb";
            case "aux": return "Auxiliary";
            case "aux-v": return "Auxiliary verb";
            case "aux-adj": return "Auxiliary adjective";
            case "conj": return "Conjunction";
            case "cop": return "Copula";
            case "ctr": return "Counter";
            case "exp": return "Expression";
            case "int": return "Interjection";
            case "n-pref": return "Noun prefix";
            case "n-suf": return "Noun suffix";
            case "num": return "Numeric";
            case "pref": return "Prefix";
            case "prt": return "Particle";
            case "suf": return "Suffix";
            case "v1": return "る-verb";
            case "v1-s": return "る-verb (くれる)";
            case "v5aru": return "う-verb (ある)";
            case "v5b": return "う-verb (ぶ)";
            case "v5g": return "う-verb (ぐ)";
            case "v5k": return "う-verb (く)";
            case "v5k-s": return "う-verb (行く)";
            case "v5m": return "う-verb (む)";
            case "v5n": return "う-verb (ぬ)";
            case "v5r": return "う-verb (る)";
            case "v5r-i": return "う-verb (る, irregular)";
            case "v5s": return "う-verb (す)";
            case "v5t": return "う-verb (つ)";
            case "v5u": return "う-verb (う)";
            case "v5u-s": return "う-verb (う, special)";
            case "vi": return "Intransitive verb";
            case "vt": return "Transitive verb";
            case "vk": return "くる-verb (special)";
            case "vs": return "する-verb";
            case "vs-i": return "する-verb (includes する)";
            case "vs-s": return "する-verb (special)";
            case "vz": return "る-verb (ずる)";
            default: return code;
        }
    }

    /**
     * Finds the deck to learn from in the response of GET user/queue: the
     * first deck being studied whose ``deck_type`` matches.
     *
     * The response lists the user's deck settings in ``data`` (with
     * ``deck_id`` and ``actively_studying``) and the decks in ``included``
     * (with ``deck_type``, "grammar" or "vocab").
     *
     * @param json response body
     * @param kind grammar or vocabulary
     * @return the deck id, or "" if no deck matches
     * @throws ParseError if the body is not JSON
     */
    public string parse_learn_deck (string json, LearnKind kind) throws ParseError {
        CJson.Node root = ReviewParser.parse_root (json);
        unowned CJson.Node? settings = ReviewParser.get_array (root, "data");
        unowned CJson.Node? decks = ReviewParser.get_array (root, "included");
        if (settings == null) {
            return "";
        }
        for (unowned CJson.Node? setting = settings.child; setting != null; setting = setting.next) {
            unowned CJson.Node? attributes = ReviewParser.get_object (setting, "attributes");
            if (ReviewParser.get_text (attributes, "actively_studying") == "false") {
                continue;
            }
            string deck_id = ReviewParser.get_text (attributes, "deck_id");
            unowned CJson.Node? deck = find_resource (decks, "deck", deck_id);
            if (deck_id != "" && ReviewParser.get_text (deck, "deck_type") == kind.deck_type ()) {
                return deck_id;
            }
        }
        return "";
    }

    /**
     * Collects every study question of a grammar point as an example.
     *
     * @param included the grammar point's ``included`` array
     * @return examples by study question id
     */
    private HashTable<string, LearnExample> read_examples (CJson.Node? included) {
        var examples = new HashTable<string, LearnExample> (str_hash, str_equal);
        if (included == null) {
            return examples;
        }
        for (unowned CJson.Node? resource = included.child; resource != null; resource = resource.next) {
            if (ReviewParser.get_text (resource, "type") == "study_question") {
                unowned CJson.Node? attributes = ReviewParser.get_object (resource, "attributes");
                examples.insert (ReviewParser.get_text (resource, "id"), make_example (attributes));
            }
        }
        return examples;
    }

    /**
     * The grammar point's own example sentences (its ``study_questions``
     * relationship), sorted by ``sentence_order``.
     *
     * @param data the grammar point's ``data`` object
     * @param included its ``included`` array
     * @return the examples
     */
    private GenericArray<LearnExample> ordered_examples (CJson.Node? data, CJson.Node? included) {
        var examples = new GenericArray<LearnExample> ();
        unowned CJson.Node? relation = ReviewParser.get_object (
            ReviewParser.get_object (data, "relationships"), "study_questions");
        unowned CJson.Node? ids = ReviewParser.get_array (relation, "data");
        if (ids == null) {
            return examples;
        }
        // Insertion sort on plain arrays (GenericArray.insert needs GLib
        // 2.40, newer than the Kindle's). Ties keep Bunpro's order.
        LearnExample[] sorted = {};
        int[] orders = {};
        for (unowned CJson.Node? link = ids.child; link != null; link = link.next) {
            string id = ReviewParser.get_text (link, "id");
            unowned CJson.Node? attributes = find_resource (included, "study_question", id);
            if (attributes == null) {
                continue;
            }
            int order = int.parse (ReviewParser.get_text (attributes, "sentence_order"));
            sorted += make_example (attributes);
            orders += order;
            for (int i = sorted.length - 1; i > 0 && orders[i - 1] > orders[i]; i--) {
                LearnExample swap_example = sorted[i];
                sorted[i] = sorted[i - 1];
                sorted[i - 1] = swap_example;
                int swap_order = orders[i];
                orders[i] = orders[i - 1];
                orders[i - 1] = swap_order;
            }
        }
        foreach (LearnExample example in sorted) {
            examples.add (example);
        }
        return examples;
    }

    /**
     * Fills the synonyms and antonyms of a grammar point from its
     * ``related_contents`` relationship, in Bunpro's order. Entries of
     * other kinds ("related") are left out.
     *
     * Each related content links two grammar points (first_relatable and
     * second_relatable); the one that is not this grammar point is shown.
     *
     * @param data the grammar point's ``data`` object
     * @param included its ``included`` array
     * @param point the grammar point to fill
     */
    private void read_relations (CJson.Node? data, CJson.Node? included, LearnPoint point) {
        unowned CJson.Node? relation = ReviewParser.get_object (
            ReviewParser.get_object (data, "relationships"), "related_contents");
        unowned CJson.Node? ids = ReviewParser.get_array (relation, "data");
        if (ids == null) {
            return;
        }
        for (unowned CJson.Node? link = ids.child; link != null; link = link.next) {
            unowned CJson.Node? attributes = find_resource (
                included, "related_content", ReviewParser.get_text (link, "id"));
            if (attributes == null) {
                continue;
            }
            string kind = ReviewParser.get_text (attributes, "relationship_type");
            if (kind != "synonym" && kind != "antonym") {
                continue;
            }
            unowned CJson.Node? other = ReviewParser.get_object (attributes, "first_relatable");
            if (ReviewParser.get_text (other, "id") == point.id) {
                other = ReviewParser.get_object (attributes, "second_relatable");
            }
            var related = new LearnRelation ();
            string furigana = ReviewParser.get_text (other, "furigana");
            related.title = furigana != "" ? furigana : ReviewParser.get_text (other, "title");
            related.meaning = ReviewParser.get_text (other, "meaning");
            related.level = ReviewParser.get_text (other, "level").replace ("JLPT", "N");
            related.description = ReviewParser.get_text (attributes, "body");
            (kind == "synonym" ? point.synonyms : point.antonyms).add (related);
        }
    }

    /**
     * Finds an included resource by exact type and id.
     *
     * @param included the ``included`` array
     * @param type resource type
     * @param id resource id
     * @return the ``attributes`` object, or null
     */
    private unowned CJson.Node? find_resource (CJson.Node? included, string type, string id) {
        if (included == null) {
            return null;
        }
        for (unowned CJson.Node? resource = included.child; resource != null; resource = resource.next) {
            if (ReviewParser.get_text (resource, "type") == type && ReviewParser.get_text (resource, "id") == id) {
                return ReviewParser.get_object (resource, "attributes");
            }
        }
        return null;
    }

    /**
     * Builds an example from a study question: the sentence with its
     * blank filled in, and the translation. The kanji form of the answer
     * is used when there is one, as on the Bunpro website.
     *
     * @param attributes the study question's attributes
     * @return the example
     */
    private LearnExample make_example (CJson.Node? attributes) {
        string answer = ReviewParser.get_text (attributes, "kanji_answer");
        if (answer == "") {
            answer = ReviewParser.get_text (attributes, "answer");
        }
        var example = new LearnExample ();
        example.sentence = fill_blank (ReviewParser.get_text (attributes, "content"), answer);
        example.translation = ReviewParser.get_text (attributes, "translation");
        return example;
    }

    /**
     * Replaces the ``____`` blank of a sentence with the answer in bold.
     *
     * @param content sentence HTML with a blank
     * @param answer text for the blank
     * @return the completed sentence HTML
     */
    public string fill_blank (string content, string answer) {
        try {
            var blank = new Regex ("_{3,}");
            string bold = "<strong>%s</strong>".printf (answer);
            return blank.replace_literal (content, -1, 0, bold, RegexMatchFlags.NOTEMPTY);
        } catch (RegexError e) {
            return content;
        }
    }

    /** Tags that start or end a block of text. */
    private const string[] BLOCK_TAGS = {
        "p", "div", "section", "ul", "ol", "li", "blockquote", "table", "tr",
        "h1", "h2", "h3", "h4", "h5", "h6"
    };

    /**
     * Splits a write-up body into blocks.
     *
     * Paragraphs, headings and list items become blocks with their inline
     * HTML; ``<li data-study-question='ID'>`` becomes an EXAMPLE block with
     * that study question. Inline tags are kept for TextUtils.html_to_pango,
     * which keeps emphasis and drops everything else, including links,
     * ``data-gp-id`` and ``data-term`` spans.
     *
     * @param html the ``body`` of the write-up
     * @param examples study questions by id
     * @return the blocks, in order
     */
    public GenericArray<LearnBlock> parse_body (string html, HashTable<string, LearnExample> examples) {
        var blocks = new GenericArray<LearnBlock> ();
        var buffer = new StringBuilder ();
        LearnBlockKind kind = LearnBlockKind.PARAGRAPH;
        Regex tag;
        Regex question;
        try {
            tag = new Regex ("<(/?)([a-zA-Z][a-zA-Z0-9]*)\\b([^<>]*)>");
            question = new Regex ("data-study-question\\s*=\\s*['\"]?([0-9]+)");
        } catch (RegexError e) {
            blocks.add (new LearnBlock (LearnBlockKind.PARAGRAPH, html));
            return blocks;
        }

        MatchInfo match;
        int last_end = 0;
        tag.match (html, 0, out match);
        while (true) {
            int start = html.length;
            int end = html.length;
            bool found = match.matches ();
            if (found) {
                match.fetch_pos (0, out start, out end);
            }
            buffer.append (html.substring (last_end, start - last_end));
            if (!found) {
                break;
            }
            last_end = end;

            bool closing = match.fetch (1) == "/";
            string name = match.fetch (2).down ();
            if (!(name in BLOCK_TAGS)) {
                buffer.append (match.fetch (0));
            } else {
                flush (blocks, buffer, kind);
                kind = LearnBlockKind.PARAGRAPH;
                if (!closing && name.has_prefix ("h") && name.length == 2) {
                    kind = LearnBlockKind.HEADING;
                } else if (!closing && name == "li") {
                    // MatchInfo keeps a pointer to the searched string, so
                    // the string must outlive it: keep it in a local.
                    string attributes = match.fetch (3);
                    MatchInfo id_match;
                    if (question.match (attributes, 0, out id_match)) {
                        LearnExample? example = examples.lookup (id_match.fetch (1));
                        if (example != null) {
                            var block = new LearnBlock (LearnBlockKind.EXAMPLE, "");
                            block.example = example;
                            blocks.add (block);
                        }
                    } else {
                        kind = LearnBlockKind.LIST_ITEM;
                    }
                }
            }
            try {
                match.next ();
            } catch (RegexError e) {
                break;
            }
        }
        flush (blocks, buffer, kind);
        return blocks;
    }

    /**
     * Adds the buffered inline HTML as a block if it has any text, then
     * empties the buffer.
     *
     * @param blocks list to add to
     * @param buffer inline HTML collected so far
     * @param kind kind of the block
     */
    private void flush (GenericArray<LearnBlock> blocks, StringBuilder buffer, LearnBlockKind kind) {
        string text = buffer.str.strip ();
        buffer.truncate (0);
        if (TextUtils.strip_html (text).strip () != "") {
            blocks.add (new LearnBlock (kind, text));
        }
    }
}
