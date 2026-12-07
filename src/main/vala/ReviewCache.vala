namespace KiBunpro {
    /**
     * An answer that still has to be sent to Bunpro.
     */
    public class PendingAnswer : Object {
        /** Review id, used in the update URL. */
        public string review_id = "";
        /** review_session_id of the batch the review came from. */
        public int64 session_id = 0;
        /** Whether the answer was correct. */
        public bool correct = false;
        /** ``only_review`` of the batch, "" for all reviews. */
        public string only_review = "GrammarPoint";
        /** Flashcard grade, "" for typed answers. */
        public string fsrs_input = "";
    }

    /**
     * Downloaded reviews for offline mode, and the answers waiting to be
     * sent to Bunpro.
     *
     * Three files live in the settings folder:
     *
     * - ``reviews-cache.json``: the last quiz_index response, as Bunpro sent
     *   it. It is written once per download and never edited.
     * - ``reviews-cache.ini``: the ``only_review`` filter of that request.
     * - ``reviews-progress.ini``: what happened to each cached review since
     *   the download: ``done`` (answered correctly, so gone from Bunpro's
     *   queue) or ``wrapup`` (missed, so Bunpro now has it in
     *   ``pending_wrapup``). Loading the cache applies it, so the result is
     *   what a new GET would return.
     * - ``reviews-outbox.ini``: answers not yet sent, oldest first. It is
     *   separate from the cache so that replacing or deleting the cache
     *   never loses an answer.
     *
     * Every change is written to disk at once, so nothing is lost if the
     * Kindle turns off.
     */
    public class ReviewCache : Object {
        private const string PROGRESS_GROUP = "progress";
        private const string OUTBOX_GROUP = "outbox";
        private const string OUTBOX_KEY = "answers";
        private const string DONE = "done";
        private const string WRAPUP = "wrapup";

        internal string json_path;
        internal string filter_path;
        internal string progress_path;
        internal string outbox_path;
        /** Parsed cache, kept so that it is read from disk only once. */
        internal ReviewSession? loaded = null;

        /**
         * @param directory folder for the cache files (the settings folder)
         */
        public ReviewCache (string directory) {
            json_path = Path.build_filename (directory, "reviews-cache.json");
            filter_path = Path.build_filename (directory, "reviews-cache.ini");
            progress_path = Path.build_filename (directory, "reviews-progress.ini");
            outbox_path = Path.build_filename (directory, "reviews-outbox.ini");
        }

        /**
         * The cached reviews that are still to do, attempts first and
         * missed ones as wrap-ups, or null if nothing is downloaded.
         *
         * @return a new session with the remaining reviews, or null
         */
        public ReviewSession? load () {
            if (loaded == null) {
                string json;
                try {
                    FileUtils.get_contents (json_path, out json);
                    loaded = ReviewParser.parse_quiz_index (json);
                    loaded.only_review = read_value (read_key_file (filter_path), "cache", "only_review");
                } catch (Error e) {
                    if (!(e is FileError.NOENT)) {
                        warning ("Could not read %s: %s", json_path, e.message);
                    }
                    return null;
                }
            }
            KeyFile progress = read_key_file (progress_path);
            var session = new ReviewSession ();
            session.session_id = loaded.session_id;
            session.only_review = loaded.only_review;
            var wrapups = new GenericArray<ReviewItem> ();
            for (int i = 0; i < loaded.items.length; i++) {
                ReviewItem item = loaded.items[i];
                string state = read_value (progress, PROGRESS_GROUP, item.review_id);
                if (state == DONE) {
                    continue;
                }
                if (state == WRAPUP || item.is_wrapup) {
                    item.is_wrapup = true;
                    wrapups.add (item);
                } else {
                    session.items.add (item);
                }
            }
            for (int i = 0; i < wrapups.length; i++) {
                session.items.add (wrapups[i]);
            }
            return session;
        }

        /**
         * Number of cached reviews still to do; 0 if nothing is downloaded.
         *
         * @return the count
         */
        public int remaining () {
            ReviewSession? session = load ();
            return session != null ? session.items.length : 0;
        }

        /**
         * Replaces the cache with a new quiz_index response. The progress of
         * the old one is dropped; unsent answers are kept.
         *
         * @param json the response body
         * @param only_review ``only_review`` of the request ("" for all)
         * @throws Error if the body does not parse or cannot be written
         */
        public void replace (string json, string only_review) throws Error {
            ReviewSession session = ReviewParser.parse_quiz_index (json);
            session.only_review = only_review;
            DirUtils.create_with_parents (Path.get_dirname (json_path), 0700);
            FileUtils.set_contents (json_path, json);
            var filter = new KeyFile ();
            filter.set_string ("cache", "only_review", only_review);
            write_key_file (filter_path, filter);
            FileUtils.remove (progress_path);
            loaded = session;
        }

        /**
         * Deletes the downloaded reviews and their progress. Unsent answers
         * are kept, so they still reach Bunpro.
         */
        public void clear () {
            FileUtils.remove (json_path);
            FileUtils.remove (filter_path);
            FileUtils.remove (progress_path);
            loaded = null;
        }

        /**
         * Records an answer to a cached review: updates its progress and
         * queues the answer for Bunpro.
         *
         * @param review_id the review
         * @param session_id review_session_id of its batch
         * @param correct whether the answer was correct
         * @param only_review ``only_review`` of the batch
         * @param fsrs_input flashcard grade, "" for typed answers
         */
        public void record (string review_id, int64 session_id, bool correct, string only_review,
            string fsrs_input) {
            KeyFile progress = read_key_file (progress_path);
            progress.set_string (PROGRESS_GROUP, review_id, correct ? DONE : WRAPUP);
            write_key_file (progress_path, progress);
            queue_answer (review_id, session_id, correct, only_review, fsrs_input);
        }

        /**
         * Adds an answer to the end of the outbox.
         *
         * @param review_id the review
         * @param session_id review_session_id of its batch
         * @param correct whether the answer was correct
         * @param only_review ``only_review`` of the batch
         * @param fsrs_input flashcard grade, "" for typed answers
         */
        public void queue_answer (string review_id, int64 session_id, bool correct, string only_review,
            string fsrs_input) {
            // Space-separated; "-" stands for an empty value.
            string[] answers = read_outbox ();
            answers += "%s %s %s %s %s".printf (review_id, session_id.to_string (), correct ? "1" : "0",
                only_review != "" ? only_review : "-", fsrs_input != "" ? fsrs_input : "-");
            write_outbox (answers);
        }

        /**
         * Number of answers waiting to be sent.
         *
         * @return the count
         */
        public int pending_count () {
            return read_outbox ().length;
        }

        /**
         * The oldest answer waiting to be sent.
         *
         * @return the answer, or null if the outbox is empty
         */
        public PendingAnswer? next_pending () {
            string[] answers = read_outbox ();
            foreach (unowned string line in answers) {
                string[] parts = line.split (" ");
                // Older lines have only the first three fields.
                if (parts.length == 3 || parts.length == 5) {
                    var answer = new PendingAnswer ();
                    answer.review_id = parts[0];
                    answer.session_id = int64.parse (parts[1]);
                    answer.correct = parts[2] == "1";
                    if (parts.length == 5) {
                        answer.only_review = parts[3] != "-" ? parts[3] : "";
                        answer.fsrs_input = parts[4] != "-" ? parts[4] : "";
                    }
                    return answer;
                }
            }
            return null;
        }

        /**
         * Removes the oldest answer, once it has been sent.
         */
        public void drop_next_pending () {
            string[] answers = read_outbox ();
            string[] rest = {};
            for (int i = 1; i < answers.length; i++) {
                rest += answers[i];
            }
            write_outbox (rest);
        }

        /** Reads the outbox lines, oldest first. */
        private string[] read_outbox () {
            KeyFile file = read_key_file (outbox_path);
            try {
                if (file.has_group (OUTBOX_GROUP) && file.has_key (OUTBOX_GROUP, OUTBOX_KEY)) {
                    return file.get_string_list (OUTBOX_GROUP, OUTBOX_KEY);
                }
            } catch (Error e) {
                warning ("Could not read %s: %s", outbox_path, e.message);
            }
            return {};
        }

        /**
         * Writes the outbox, deleting the file when it is empty.
         *
         * @param answers lines, oldest first
         */
        private void write_outbox (string[] answers) {
            if (answers.length == 0) {
                FileUtils.remove (outbox_path);
                return;
            }
            var file = new KeyFile ();
            file.set_string_list (OUTBOX_GROUP, OUTBOX_KEY, answers);
            write_key_file (outbox_path, file);
        }

        /**
         * Loads a key file; a missing or broken file gives an empty one.
         *
         * @param path file to read
         * @return the contents
         */
        private static KeyFile read_key_file (string path) {
            var file = new KeyFile ();
            try {
                file.load_from_file (path, KeyFileFlags.NONE);
            } catch (Error e) {
                if (!(e is FileError.NOENT)) {
                    warning ("Could not read %s: %s", path, e.message);
                }
            }
            return file;
        }

        /**
         * Reads a value, "" if it is missing.
         *
         * @param file key file
         * @param group group name
         * @param key key name
         * @return the value
         */
        private static string read_value (KeyFile file, string group, string key) {
            try {
                return file.has_group (group) && file.has_key (group, key) ? file.get_string (group, key) : "";
            } catch (Error e) {
                return "";
            }
        }

        /**
         * Writes a key file, logging failures.
         *
         * @param path file to write
         * @param file contents
         */
        private static void write_key_file (string path, KeyFile file) {
            try {
                DirUtils.create_with_parents (Path.get_dirname (path), 0700);
                FileUtils.set_contents (path, file.to_data ());
            } catch (Error e) {
                warning ("Could not write %s: %s", path, e.message);
            }
        }
    }
}
