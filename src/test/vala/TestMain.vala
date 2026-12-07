/*
 * Unit tests for the non-GUI part of KiBunpro. Run with "meson test -C build".
 *
 * The fixture folder comes from the KIBUNPRO_FIXTURE_DIR environment
 * variable, which meson sets.
 */
using KiBunpro;

/**
 * Loads a fixture file.
 *
 * @param name file name inside src/test/resources
 * @return the file contents
 */
string load_fixture (string name) {
    string directory = Environment.get_variable ("KIBUNPRO_FIXTURE_DIR") ?? "src/test/resources";
    string contents;
    try {
        FileUtils.get_contents (Path.build_filename (directory, name), out contents);
    } catch (FileError e) {
        error ("Cannot read fixture %s: %s", name, e.message);
    }
    return contents;
}

/**
 * Parses the bundled quiz_index fixture.
 *
 * @return the parsed session
 */
ReviewSession load_session () {
    try {
        return ReviewParser.parse_quiz_index (load_fixture ("quiz_index.json"));
    } catch (ParseError e) {
        error ("Fixture did not parse: %s", e.message);
    }
}

void test_strip_html () {
    string content = "<span class=\"gp-popout\" data-gp-id=\"72\">まだ</span>やり"
        + "<span class=\"gp-popout\" data-gp-id=\"59\">たい</span>ことがある、もう____。";
    assert (TextUtils.strip_html (content) == "まだやりたいことがある、もう____。");
    assert (TextUtils.strip_html ("a<br/>b &amp; c &#12354;") == "a\nb & c あ");
}

void test_html_to_pango () {
    assert (TextUtils.html_to_pango ("<span>が<strong>一番</strong></span>") == "が<b>一番</b>");
    assert (TextUtils.html_to_pango ("A < B & <em>C") == "A &lt; B &amp; <i>C</i>");
    assert (TextUtils.html_to_pango ("x</strong>y") == "xy");
}

void test_question_markup () {
    string markup = TextUtils.question_markup ("もう____。", "Past, Standard");
    assert (markup.contains ("Past, Standard"));
    assert (markup.contains ("x-small"));
    assert (!markup.contains ("____"));
    assert (markup.has_prefix ("もう<span"));
    string no_blank = TextUtils.question_markup ("もう。", "Past");
    assert (no_blank.has_suffix ("\nもう。"));
    string with_prompt = TextUtils.question_markup ("もう____。", "", "寝<span class='gp-popout'>る</span>");
    assert (with_prompt.has_suffix ("。（寝る）"));
}

void test_readings () {
    var text = new ReadingText ();
    string html = text.extract ("今日（きょう）は<b>寝（ね）</b>る。（と）");
    assert (text.readings.length == 2);
    assert (text.readings[0].kanji == "今日");
    assert (text.readings[0].reading == "きょう");
    assert (text.readings[1].kanji == "寝");
    text.template = TextUtils.html_to_pango (html);

    assert (text.render () == "今日は<b>寝</b>る。（と）");
    // Byte positions in the displayed text "今日は寝る。（と）".
    assert (text.reading_at (0) == text.readings[0]);
    assert (text.reading_at ("今日".length) == null);
    assert (text.reading_at ("今日は".length) == text.readings[1]);

    text.readings[0].shown = true;
    string shown = text.render ();
    assert (shown.has_prefix ("今日<span"));
    assert (shown.contains ("（きょう）</span>は<b>寝</b>"));
    // The second group moved right by the length of "（きょう）".
    assert (text.reading_at ("今日（きょう）は".length) == text.readings[1]);
    assert (text.reading_at ("今日（きょう）".length - 1) == text.readings[0]);
}

void test_kana_modifier () {
    assert (KanaUtils.toggle_dakuten ('か') == 'が');
    assert (KanaUtils.toggle_dakuten ('が') == 'か');
    assert (KanaUtils.toggle_dakuten ('ぱ') == 'ば');
    assert (KanaUtils.toggle_handakuten ('は') == 'ぱ');
    assert (KanaUtils.toggle_handakuten ('ば') == 'ぱ');
    assert (KanaUtils.toggle_handakuten ('ぱ') == 'は');
    assert (KanaUtils.toggle_handakuten ('か') == 'か');
    assert (KanaUtils.toggle_small ('つ') == 'っ');
    assert (KanaUtils.toggle_small ('っ') == 'つ');
    assert (KanaUtils.toggle_small ('ヨ') == 'ョ');
    assert (KanaUtils.toggle_dakuten ('ハ') == 'バ');
    assert (KanaUtils.toggle_dakuten ('ん') == 'ん');
    assert (KanaUtils.string_to_katakana ("すぽーつ") == "スポーツ");
}

void test_parse_quiz_index () {
    ReviewSession session = load_session ();
    assert (session.session_id == 31698388);
    assert (session.items.length == 10);
    ReviewItem first = session.items[0];
    assert (first.review_id == "59147938");
    assert (first.answer == "ねなくてはいけない");
    assert (first.tense == "Negative non-past, Standard");
    assert (TextUtils.strip_html (first.word_prompt) == "寝（ね）る");
    assert (first.meaning == "Must do, Have to do");
    assert (first.alternate_answers.contains ("ねなくてはならない"));
    assert (first.wrong_answers.contains ("ねなくていけない"));
    assert (session.items[2].alternate_grammar.length == 2);
}

void test_parse_wrapup_last () {
    ReviewSession session;
    try {
        session = ReviewParser.parse_quiz_index (load_fixture ("quiz_index_wrapup.json"));
    } catch (ParseError e) {
        error ("Fixture did not parse: %s", e.message);
    }
    // One review was moved from pending_attempt to pending_wrapup; attempts
    // come first.
    assert (session.items.length == 10);
    assert (session.items[0].review_id == "59147938");
    assert (!session.items[0].is_wrapup);
    assert (session.items[9].review_id == "61426608");
    assert (session.items[9].is_wrapup);
}

/**
 * Builds a session with the given reviews.
 *
 * @param ids review ids; ids starting with "w" are wrap-ups
 * @return the session
 */
ReviewSession make_session (string[] ids) {
    var session = new ReviewSession ();
    foreach (unowned string id in ids) {
        var item = new ReviewItem ();
        item.review_id = id;
        item.is_wrapup = id.has_prefix ("w");
        session.items.add (item);
    }
    return session;
}

void test_review_queue () {
    var queue = new ReviewQueue (make_session ({"a1", "w1", "a2", "a3"}));
    // Round 1: the attempts, score out of 3.
    assert (!queue.in_wrapup_round);
    assert (queue.round_total == 3);
    assert (queue.current ().review_id == "a1");
    queue.answer (true);
    queue.advance ();
    assert (queue.current ().review_id == "a2");
    queue.answer (false);
    queue.advance ();
    assert (queue.current ().review_id == "a3");
    queue.answer (true);
    assert (queue.round_correct == 2);
    queue.advance ();

    // Round 2: the wrap-ups from the response, then the missed attempt.
    assert (queue.in_wrapup_round);
    assert (queue.round_total == 2);
    assert (queue.round_correct == 0);
    assert (queue.current ().review_id == "w1");
    queue.answer (false);
    queue.advance ();
    assert (queue.current ().review_id == "a2");
    queue.answer (true);
    queue.advance ();
    // A missed wrap-up comes back after all the others.
    assert (queue.current ().review_id == "w1");
    queue.answer (true);
    assert (queue.round_correct == 2);
    assert (queue.round_total == 2);
    queue.advance ();
    assert (queue.current () == null);

    // Only wrap-ups: the session starts with the wrap-up round.
    var wrapups_only = new ReviewQueue (make_session ({"w1"}));
    assert (wrapups_only.in_wrapup_round);
    assert (wrapups_only.current ().review_id == "w1");

    // All attempts correct: no wrap-up round.
    var clean = new ReviewQueue (make_session ({"a1"}));
    clean.answer (true);
    clean.advance ();
    assert (clean.current () == null);

    assert (new ReviewQueue (make_session ({})).current () == null);
}

void test_review_cache () {
    string directory;
    try {
        directory = DirUtils.make_tmp ("kibunpro-cache-XXXXXX");
    } catch (FileError e) {
        error ("No temporary folder: %s", e.message);
    }
    var cache = new ReviewCache (directory);
    assert (cache.load () == null);
    assert (cache.remaining () == 0);

    try {
        cache.replace (load_fixture ("quiz_index.json"), "GrammarPoint");
    } catch (Error e) {
        error ("Could not store the fixture: %s", e.message);
    }
    assert (cache.remaining () == 10);

    // A correct answer removes the review; a miss turns it into a wrap-up,
    // which comes after the attempts.
    cache.record ("59147938", 31698388, true, "GrammarPoint", "");
    string missed = cache.load ().items[0].review_id;
    cache.record (missed, 31698388, false, "Vocab", "again");
    ReviewSession session = new ReviewCache (directory).load ();
    assert (session.items.length == 9);
    assert (session.items[8].review_id == missed);
    assert (session.items[8].is_wrapup);
    assert (!session.items[0].is_wrapup);

    // The outbox keeps the answers in order, also across restarts.
    var reopened = new ReviewCache (directory);
    assert (reopened.pending_count () == 2);
    PendingAnswer first = reopened.next_pending ();
    assert (first.review_id == "59147938");
    assert (first.session_id == 31698388);
    assert (first.correct);
    reopened.drop_next_pending ();
    assert (reopened.next_pending ().review_id == missed);
    assert (!reopened.next_pending ().correct);
    assert (reopened.next_pending ().only_review == "Vocab");
    assert (reopened.next_pending ().fsrs_input == "again");
    assert (first.only_review == "GrammarPoint");
    assert (first.fsrs_input == "");

    // Replacing or clearing the cache drops the progress, not the outbox.
    try {
        reopened.replace (load_fixture ("quiz_index.json"), "");
    } catch (Error e) {
        error ("Could not store the fixture: %s", e.message);
    }
    assert (reopened.remaining () == 10);
    reopened.clear ();
    assert (reopened.remaining () == 0);
    assert (reopened.pending_count () == 1);
    reopened.drop_next_pending ();
    assert (reopened.pending_count () == 0);
    DirUtils.remove (directory);
}

void test_parse_learn () {
    GenericArray<LearnPoint> points;
    try {
        points = LearnParser.parse_learn (load_fixture ("learn.json"));
    } catch (ParseError e) {
        error ("Fixture did not parse: %s", e.message);
    }
    assert (points.length == 2);
    LearnPoint first = points[0];
    assert (first.id == "170");
    assert (first.title == "なければならない");
    assert (first.meaning == "Must do, Have to do");
    assert (first.caution.contains ("duty or necessity"));
    assert (first.register_name == "Formal");
    assert (first.casual_structure.contains ("ならない"));
    assert (first.polite_structure.contains ("なりません"));
    // The second grammar point's title has kanji, from "furigana".
    assert (points[1].title == "続（つづ）ける");

    // Body: two paragraphs, two examples, a paragraph, two examples, the
    // "Caution" heading and its paragraph.
    LearnBlockKind[] expected = {
        LearnBlockKind.PARAGRAPH, LearnBlockKind.PARAGRAPH,
        LearnBlockKind.EXAMPLE, LearnBlockKind.EXAMPLE,
        LearnBlockKind.PARAGRAPH,
        LearnBlockKind.EXAMPLE, LearnBlockKind.EXAMPLE,
        LearnBlockKind.HEADING, LearnBlockKind.PARAGRAPH
    };
    assert (first.body.length == expected.length);
    for (int i = 0; i < expected.length; i++) {
        assert (first.body[i].kind == expected[i]);
    }
    assert (first.body[0].html.has_prefix ("Like "));
    assert (first.body[7].html == "Caution");
    LearnExample embedded = first.body[2].example;
    assert (embedded.sentence.contains ("<strong>なければならない</strong>"));
    assert (!embedded.sentence.contains ("____"));
    assert (embedded.translation == "I <strong>must do</strong> my work.");

    // Examples: the 12 study questions, by sentence_order, blank filled
    // with the kanji answer.
    assert (first.examples.length == 12);
    assert (TextUtils.strip_html (first.examples[0].sentence).has_prefix ("先生（せんせい）の話（はなし）を聞（き）かなければならない"));
    assert (first.examples[0].sentence.contains ("<strong>聞（き）かなければならない</strong>"));

    // Synonyms and antonyms, in Bunpro's order; "related" entries are left
    // out, and each shows the other grammar point of the pair.
    assert (first.synonyms.length == 4);
    assert (first.synonyms[0].title == "なくてはならない");
    assert (first.synonyms[0].level == "N5");
    assert (first.synonyms[0].meaning == "Must do, Have to do");
    assert (first.synonyms[0].description.has_prefix ("なくてはならない and なければならない"));
    assert (first.antonyms.length == 3);
    assert (first.antonyms[0].title == "～てはいけない");
    // In 763 the grammar point being learned is first_relatable.
    assert (first.antonyms[1].title == "べきではない");
}

void test_parse_learn_quiz () {
    ReviewSession session;
    try {
        session = ReviewParser.parse_quiz_index (load_fixture ("learn_quiz.json"));
    } catch (ParseError e) {
        error ("Fixture did not parse: %s", e.message);
    }
    // The quiz after Learn has the shape of quiz_index: one question per
    // grammar point just learned.
    assert (session.session_id == 31735459);
    assert (session.items.length == 2);
    assert (session.items[0].review_id == "70649998");
    assert (session.items[0].answer == "きかなければならない");
    assert (session.items[1].answer == "みつづける");
    assert (!session.items[0].is_wrapup);
}

void test_html_to_pango_extras () {
    assert (TextUtils.html_to_pango ("Verb［<del>ない</del>］") == "Verb［<s>ない</s>］");
    assert (TextUtils.html_to_pango ("a\r\n\r\n  b") == "a b");
    assert (TextUtils.html_to_pango ("a<br>\r\nb").strip () == "a\n b");
    assert (LearnParser.fill_blank ("もう____。", "ねる") == "もう<strong>ねる</strong>。");
}

void test_parse_due () {
    try {
        DueCounts due = ReviewParser.parse_due ("{\"total_due_grammar\":206,\"total_due_vocab\":46}");
        assert (due.grammar == 206);
        assert (due.vocab == 46);
        assert (due.for_filter (ReviewFilter.ALL) == 252);
        assert (due.for_filter (ReviewFilter.VOCAB) == 46);
    } catch (ParseError e) {
        assert_not_reached ();
    }
    try {
        ReviewParser.parse_due ("{\"total_due_vocab\":46}");
        assert_not_reached ();
    } catch (ParseError e) {
        assert (e is ParseError.MISSING_FIELD);
    }
}

void test_answer_checker () {
    ReviewSession session = load_session ();
    ReviewItem first = session.items[0];
    assert (AnswerChecker.check (first, "").verdict == AnswerVerdict.EMPTY);
    assert (AnswerChecker.check (first, " ねなくてはいけない。").verdict == AnswerVerdict.CORRECT);

    AnswerResult retry = AnswerChecker.check (first, "ねなくてはならない");
    assert (retry.verdict == AnswerVerdict.RETRY);
    assert (retry.feedback.has_prefix ("Although this works"));

    AnswerResult wrong = AnswerChecker.check (first, "ねなくていけない");
    assert (wrong.verdict == AnswerVerdict.INCORRECT);
    assert (wrong.feedback.contains ("は must be included"));

    AnswerResult unknown = AnswerChecker.check (first, "たべる");
    assert (unknown.verdict == AnswerVerdict.INCORRECT);
    assert (unknown.feedback == "");

    ReviewItem third = session.items[2];
    assert (AnswerChecker.check (third, "こたえたかったです").verdict == AnswerVerdict.CORRECT);
}

void test_api_requests () {
    var api = new BunproApi (new HttpClient (), "https://api.bunpro.jp/api/frontend/", " key ");
    assert (api.build_url ("/user/due")
        == "https://api.bunpro.jp/api/frontend/user/due?dangerously_authenticate_using_api_token=true");
    assert (api.build_url ("/reviews/quiz_index", "only_review=GrammarPoint")
        == "https://api.bunpro.jp/api/frontend/reviews/quiz_index"
        + "?only_review=GrammarPoint&dangerously_authenticate_using_api_token=true");
    string[] headers = api.build_headers (true);
    assert (headers[1] == "Authorization: Bearer key");
    assert (headers[2] == "Content-Type: application/json");

    CJson.Node? body = CJson.Node.parse (BunproApi.build_update_body (31698388, true));
    assert (body != null);
    assert (body.get ("review_session_id").valuedouble == 31698388);
    assert (body.get ("correct").is_true ());
    assert (body.get ("fsrs_input").is_null ());
    assert (body.get ("loaded_review_ids").is_null ());
    assert (body.get ("loaded_ghost_review_ids").is_null ());
    assert (body.get ("loaded_self_study_review_ids").is_null ());
    assert (body.get ("deck_id").is_null ());
    assert (body.get ("only_review").valuestring == "GrammarPoint");
    assert (BunproApi.build_update_body (31698388, false).contains ("\"correct\":false"));

    // learn/quiz: the learned grammar point ids and their deck.
    GenericArray<LearnPoint> points;
    try {
        points = LearnParser.parse_learn (load_fixture ("learn.json"));
    } catch (ParseError e) {
        error ("Fixture did not parse: %s", e.message);
    }
    assert (points[0].id == "170");
    assert (points[0].deck_id == "8");
    CJson.Node? quiz = CJson.Node.parse (BunproApi.build_learn_quiz_body (points));
    assert (quiz != null);
    assert (quiz.get ("reviewables").size () == points.length);
    assert (quiz.get ("grammar_points") == null);
    assert (quiz.get ("deck_id").valuedouble == 8);
    unowned CJson.Node first = quiz.get ("reviewables").item (0);
    assert (first.get ("reviewable_id").valuedouble == 170);
    assert (first.get ("reviewable_type").valuestring == "grammar_point");
    assert (BunproApi.build_learn_quiz_body (new GenericArray<LearnPoint> ())
        == "{\"deck_id\":null,\"reviewables\":[]}");
}

void test_vocab () {
    try {
        // Learn: words with reading, summary, senses and examples.
        GenericArray<LearnPoint> words = LearnParser.parse_learn (load_fixture ("learn_vocab.json"));
        assert (words.length == 2);
        LearnPoint name = words[0];
        assert (name.is_vocab);
        assert (name.id == "2114");
        assert (name.title == "名（な）");
        assert (name.reading == "な");
        assert (name.deck_id == "19");
        assert (name.summary.has_prefix ("A term used"));
        assert (name.senses.length == 3);
        assert (name.senses[0] == "name, given name");
        assert (name.sense_parts[2] == "Noun");
        // Sorted by sentence_order; the cloze blank is filled in.
        assert (name.examples.length == 2);
        assert (name.examples[0].sentence.contains ("<strong>名（な）</strong>は"));
        assert (name.examples[1].sentence.contains ("<strong>名（な）</strong>を"));
        assert (LearnParser.part_of_speech_name ("v5r") == "う-verb (る)");
        assert (LearnParser.part_of_speech_name ("xyz") == "xyz");

        // The quiz after learning words names them as vocab.
        string quiz_body = BunproApi.build_learn_quiz_body (words);
        assert (quiz_body == "{\"deck_id\":19,\"reviewables\":[{\"reviewable_id\":2114,"
            + "\"reviewable_type\":\"vocab\"},{\"reviewable_id\":2120,\"reviewable_type\":\"vocab\"}]}");

        // The deck to learn from: the first active deck of that type.
        string queue = load_fixture ("user_queue.json");
        assert (LearnParser.parse_learn_deck (queue, LearnKind.GRAMMAR) == "8");
        assert (LearnParser.parse_learn_deck (queue, LearnKind.VOCAB) == "19");
        assert (LearnParser.parse_learn_deck ("{\"data\":[]}", LearnKind.VOCAB) == "");

        // Reviews: a flashcard and a typed vocab question.
        ReviewSession session = ReviewParser.parse_quiz_index (load_fixture ("quiz_index_vocab.json"));
        assert (session.items.length == 2);
        ReviewItem card = session.items[0];
        assert (card.is_vocab);
        assert (card.flashcard);
        assert (card.word == "名（な）");
        assert (card.word_kana == "な");
        assert (card.meaning.has_prefix ("name"));
        ReviewItem typed = session.items[1];
        assert (typed.is_vocab);
        assert (!typed.flashcard);
        assert (typed.answer == "な");
        // Grammar reviews stay typed.
        assert (!load_session ().items[0].flashcard);
        assert (!load_session ().items[0].is_vocab);
    } catch (ParseError e) {
        error ("Fixture did not parse: %s", e.message);
    }

    // Filters and stored names.
    assert (ReviewFilter.ALL.only_review () == "");
    assert (ReviewFilter.VOCAB.only_review () == "Vocab");
    assert (ReviewFilter.from_key ("grammar") == ReviewFilter.GRAMMAR);
    assert (ReviewFilter.from_key ("bogus") == ReviewFilter.ALL);
    assert (LearnKind.from_key ("vocab") == LearnKind.VOCAB);

    // Update bodies: flashcard grade, typed miss, all-reviews batch.
    CJson.Node? graded = CJson.Node.parse (BunproApi.build_update_body (1, true, "Vocab", "good"));
    assert (graded.get ("fsrs_input").valuestring == "good");
    assert (graded.get ("only_review").valuestring == "Vocab");
    assert (graded.get ("incorrect_answer") == null);
    CJson.Node? missed = CJson.Node.parse (BunproApi.build_update_body (1, false, "", "", "ねる"));
    assert (missed.get ("incorrect_answer").valuestring == "ねる");
    assert (missed.get ("fsrs_input").is_null ());
    assert (missed.get ("only_review").is_null ());
}

int main (string[] args) {
    Test.init (ref args);
    Test.add_func ("/text/strip_html", test_strip_html);
    Test.add_func ("/text/html_to_pango", test_html_to_pango);
    Test.add_func ("/text/question_markup", test_question_markup);
    Test.add_func ("/text/readings", test_readings);
    Test.add_func ("/kana/modifier", test_kana_modifier);
    Test.add_func ("/parser/quiz_index", test_parse_quiz_index);
    Test.add_func ("/parser/wrapup_last", test_parse_wrapup_last);
    Test.add_func ("/queue/rounds", test_review_queue);
    Test.add_func ("/cache/offline", test_review_cache);
    Test.add_func ("/parser/due", test_parse_due);
    Test.add_func ("/parser/learn", test_parse_learn);
    Test.add_func ("/parser/learn_quiz", test_parse_learn_quiz);
    Test.add_func ("/text/html_to_pango_extras", test_html_to_pango_extras);
    Test.add_func ("/answer/check", test_answer_checker);
    Test.add_func ("/api/requests", test_api_requests);
    Test.add_func ("/vocab/learn_review", test_vocab);
    return Test.run ();
}
