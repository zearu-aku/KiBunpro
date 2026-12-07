namespace KiBunpro {
    public errordomain ApiError {
        /** No API key has been configured. */
        NO_API_KEY,
        /** No response: the device is offline or the server unreachable. */
        NETWORK,
        /** Bunpro rejected the API key (HTTP 401 or 403). */
        UNAUTHORIZED,
        /** Any other non-2xx status. */
        HTTP,
        /** The response was not the expected JSON. */
        PARSE
    }

    /**
     * Client for the parts of Bunpro's Frontend API used by KiBunpro.
     *
     * Bunpro has no official API. Every request goes to the
     * ``/api/frontend`` namespace with the
     * ``dangerously_authenticate_using_api_token=true`` flag and the user's
     * API token (Settings > API on bunpro.jp) as a bearer token, which is
     * the mechanism Bunpro announced for third-party clients.
     */
    public class BunproApi : Object {
        public const string DEFAULT_BASE_URL = "https://api.bunpro.jp/api/frontend";
        public const string AUTH_QUERY = "dangerously_authenticate_using_api_token=true";
        /**
         * HTTP method of the review update request. The spec only says
         * "FETCH"; POST is what fetch () uses for a JSON body, so it is the
         * default. Change it here if Bunpro expects PATCH or PUT.
         */
        public const string UPDATE_METHOD = "POST";

        /** Base URL without a trailing slash (set by the constructor). */
        public string base_url;
        /** User's Bunpro API token. */
        public string api_key;

        internal HttpClient http;

        /**
         * @param http client used for all requests
         * @param base_url Frontend API root, normally DEFAULT_BASE_URL
         * @param api_key user's API token, "" if not configured yet
         */
        public BunproApi (HttpClient http, string base_url, string api_key) {
            this.http = http;
            string trimmed = base_url.strip ();
            while (trimmed.has_suffix ("/")) {
                trimmed = trimmed.substring (0, trimmed.length - 1);
            }
            this.base_url = trimmed;
            this.api_key = api_key.strip ();
        }

        /** True if an API key has been configured. */
        public bool has_api_key () {
            return api_key.strip () != "";
        }

        /**
         * Builds a request URL with the API token flag appended.
         *
         * @param path path below the base URL, starting with "/"
         * @param query extra query string without "?", or null
         * @return the absolute URL
         */
        public string build_url (string path, string? query = null) {
            string extra = (query != null && query != "") ? query + "&" : "";
            return "%s%s?%s%s".printf (base_url, path, extra, AUTH_QUERY);
        }

        /**
         * Builds the headers sent with every API request.
         *
         * @param has_body true to add the JSON Content-Type header
         * @return header lines
         */
        public string[] build_headers (bool has_body) {
            string[] headers = {
                "Accept: application/json",
                "Authorization: Bearer " + api_key.strip ()
            };
            if (has_body) {
                headers += "Content-Type: application/json";
            }
            return headers;
        }

        /**
         * Builds the JSON body of a review update, as the website does.
         *
         * @param session_id review_session_id from quiz_index
         * @param correct whether the review was answered correctly
         * @param only_review ``only_review`` of the batch ("GrammarPoint",
         *     "Vocab"), "" for a batch of all reviews (sent as null)
         * @param fsrs_input flashcard grade ("again", "hard", "good" or
         *     "easy"), "" for typed answers (sent as null)
         * @param incorrect_answer the wrong answer that was typed, "" if
         *     none (then it is left out, like the website does)
         * @return the JSON body
         */
        public static string build_update_body (int64 session_id, bool correct, string only_review = "GrammarPoint",
            string fsrs_input = "", string incorrect_answer = "") {
            var body = new CJson.Node.object ();
            body.add_number ("review_session_id", (double) session_id);
            body.add_bool ("correct", correct);
            if (incorrect_answer != "") {
                body.add_string ("incorrect_answer", incorrect_answer);
            }
            if (fsrs_input != "") {
                body.add_string ("fsrs_input", fsrs_input);
            } else {
                body.add_null ("fsrs_input");
            }
            body.add_null ("loaded_review_ids");
            body.add_null ("loaded_ghost_review_ids");
            body.add_null ("loaded_self_study_review_ids");
            body.add_null ("deck_id");
            if (only_review != "") {
                body.add_string ("only_review", only_review);
            } else {
                body.add_null ("only_review");
            }

            char* printed = body.print_unformatted ();
            string text = ((string) printed).dup ();
            CJson.free (printed);
            return text;
        }

        /**
         * Turns an unsuccessful status into an ApiError.
         *
         * The message names the request, so a failure can be traced to
         * one call, and the start of the response body is logged (to
         * kibunpro.log on the Kindle) because Bunpro often explains the
         * error there.
         *
         * @param method HTTP method of the request
         * @param path path of the request, for example "/learn/quiz"
         * @param response the response
         * @return the error, or null for 2xx responses
         */
        private Error? status_error (string method, string path, HttpResponse response) {
            if (response.is_success ()) {
                return null;
            }
            string body = response.body.strip ();
            if (body.char_count () > 500) {
                body = body.substring (0, body.index_of_nth_char (500)) + "...";
            }
            warning ("%s %s answered HTTP %ld: %s", method, path, response.status, body);
            if (response.status == 401 || response.status == 403) {
                return new ApiError.UNAUTHORIZED (
                    "Bunpro rejected the API key (HTTP %ld). Check it in Settings.", response.status);
            }
            return new ApiError.HTTP ("Bunpro answered %s %s with HTTP %ld.", method, path, response.status);
        }

        /**
         * Sends an authenticated request and checks its status.
         *
         * @param method HTTP method
         * @param path path below the base URL
         * @param query extra query string, or null
         * @param body JSON body, or null
         * @param callback receives the response body, or an ApiError
         */
        private void send (string method, string path, string? query, string? body,
            owned BodyCallback callback) {
            if (!has_api_key ()) {
                callback (null, new ApiError.NO_API_KEY ("No API key set. Add it in Settings."));
                return;
            }
            http.request (method, build_url (path, query), build_headers (body != null), body,
                (response, failure) => {
                    if (failure != null) {
                        callback (null, new ApiError.NETWORK ("%s", failure));
                        return;
                    }
                    Error? error = status_error (method, path, response);
                    if (error != null) {
                        callback (null, error);
                        return;
                    }
                    callback (response.body, null);
                });
        }

        /**
         * Checks whether the API server can be reached.
         *
         * Any HTTP response, even an error status, means the device is
         * online; only a transport failure counts as offline.
         *
         * @param callback receives true if the server answered
         */
        public void check_connection (owned ConnectionCallback callback) {
            http.request ("GET", base_url, {}, null, (response, failure) => {
                if (failure != null) {
                    warning ("Connection check failed: %s", failure);
                }
                callback (failure == null);
            });
        }

        /**
         * Fetches the number of reviews due (GET user/due).
         *
         * @param callback receives the grammar and vocabulary counts, or an ApiError
         */
        public void fetch_due (owned DueCallback callback) {
            send ("GET", "/user/due", null, null, (body, error) => {
                if (error != null) {
                    callback (null, error);
                    return;
                }
                try {
                    callback (ReviewParser.parse_due (body), null);
                } catch (ParseError e) {
                    callback (null, new ApiError.PARSE ("%s", e.message));
                }
            });
        }

        /**
         * The query string of reviews/quiz_index for a filter. All reviews
         * have no filter, as on the website.
         *
         * @param filter which reviews
         * @return the query, or null
         */
        private static string? review_query (ReviewFilter filter) {
            string only = filter.only_review ();
            return only != "" ? "only_review=" + only : null;
        }

        /**
         * Fetches the next batch of reviews (GET reviews/quiz_index).
         *
         * @param filter all reviews, grammar only or vocabulary only
         * @param callback receives the session and its reviews, or an ApiError
         */
        public void fetch_review_session (ReviewFilter filter, owned SessionCallback callback) {
            fetch_review_json (filter, (body, error) => {
                if (error != null) {
                    callback (null, error);
                    return;
                }
                try {
                    ReviewSession session = ReviewParser.parse_quiz_index (body);
                    session.only_review = filter.only_review ();
                    callback (session, null);
                } catch (ParseError e) {
                    callback (null, new ApiError.PARSE ("%s", e.message));
                }
            });
        }

        /**
         * Fetches a batch of reviews as Bunpro sent it (GET
         * reviews/quiz_index), for the offline cache. The body is only
         * passed on if it parses.
         *
         * @param filter all reviews, grammar only or vocabulary only
         * @param callback receives the response body, or an ApiError
         */
        public void fetch_review_json (ReviewFilter filter, owned BodyCallback callback) {
            send ("GET", "/reviews/quiz_index", review_query (filter), null, (body, error) => {
                if (error != null) {
                    callback (null, error);
                    return;
                }
                try {
                    ReviewParser.parse_quiz_index (body);
                } catch (ParseError e) {
                    callback (null, new ApiError.PARSE ("%s", e.message));
                    return;
                }
                callback (body, null);
            });
        }

        /**
         * Fetches the grammar points or words to learn next, like the
         * Learn menu of the website: the deck of that kind being studied
         * is looked up in GET user/queue, then its items are loaded with
         * GET learn?deck_id=N.
         *
         * Without a vocabulary deck the list is empty; without a grammar
         * deck, plain GET learn is used.
         *
         * @param kind grammar or vocabulary
         * @param callback receives the items, or an ApiError
         */
        public void fetch_learn (LearnKind kind, owned LearnCallback callback) {
            send ("GET", "/user/queue", null, null, (queue, queue_error) => {
                if (queue_error != null) {
                    callback (null, queue_error);
                    return;
                }
                string deck_id;
                try {
                    deck_id = LearnParser.parse_learn_deck (queue, kind);
                } catch (ParseError e) {
                    callback (null, new ApiError.PARSE ("%s", e.message));
                    return;
                }
                if (deck_id == "" && kind == LearnKind.VOCAB) {
                    callback (new GenericArray<LearnPoint> (), null);
                    return;
                }
                string? query = deck_id != "" ? "deck_id=" + Uri.escape_string (deck_id, null, false) : null;
                send ("GET", "/learn", query, null, (body, error) => {
                    if (error != null) {
                        callback (null, error);
                        return;
                    }
                    try {
                        callback (LearnParser.parse_learn (body), null);
                    } catch (ParseError e) {
                        callback (null, new ApiError.PARSE ("%s", e.message));
                    }
                });
            });
        }

        /**
         * Builds the body of POST learn/quiz.
         *
         * The same body the website sends, for example
         * ``{"deck_id":8,"reviewables":[{"reviewable_id":170,
         * "reviewable_type":"grammar_point"}]}``.
         *
         * @param points the grammar points or words just learned
         * @return the JSON body
         */
        public static string build_learn_quiz_body (GenericArray<LearnPoint> points) {
            string[] reviewables = {};
            string deck_id = "";
            for (int i = 0; i < points.length; i++) {
                string id = points[i].id;
                // Ids are numbers; anything else would break the JSON.
                if (id == "" || !Regex.match_simple ("^[0-9]+$", id)) {
                    continue;
                }
                reviewables += "{\"reviewable_id\":%s,\"reviewable_type\":\"%s\"}".printf (
                    id, points[i].is_vocab ? "vocab" : "grammar_point");
                if (deck_id == "" && Regex.match_simple ("^[0-9]+$", points[i].deck_id)) {
                    deck_id = points[i].deck_id;
                }
            }
            return "{\"deck_id\":%s,\"reviewables\":[%s]}".printf (
                deck_id != "" ? deck_id : "null", string.joinv (",", reviewables));
        }

        /**
         * Starts the quiz on the grammar points just learned (POST
         * learn/quiz). This is what adds them to the review queue on
         * Bunpro. The response has the same shape as quiz_index.
         *
         * @param points the grammar points just learned
         * @param callback receives the session and its questions, or an ApiError
         */
        public void fetch_learn_quiz (GenericArray<LearnPoint> points, owned SessionCallback callback) {
            send ("POST", "/learn/quiz", null, build_learn_quiz_body (points), (body, error) => {
                if (error != null) {
                    callback (null, error);
                    return;
                }
                try {
                    ReviewSession session = ReviewParser.parse_quiz_index (body);
                    bool vocab = points.length > 0 && points[0].is_vocab;
                    session.only_review = vocab ? "Vocab" : "GrammarPoint";
                    callback (session, null);
                } catch (ParseError e) {
                    callback (null, new ApiError.PARSE ("%s", e.message));
                }
            });
        }

        /**
         * Records the result of a review (reviews/{id}/update).
         *
         * @param review_id id from the review's ``data.id``
         * @param session_id review_session_id from quiz_index
         * @param correct whether the answer was correct
         * @param only_review ``only_review`` of the batch ("" for all)
         * @param fsrs_input flashcard grade, "" for typed answers
         * @param incorrect_answer the wrong answer typed, "" if none
         * @param callback receives null on success, or an ApiError
         */
        public void submit_review (string review_id, int64 session_id, bool correct, string only_review,
            string fsrs_input, string incorrect_answer, owned DoneCallback callback) {
            string path = "/reviews/%s/update".printf (Uri.escape_string (review_id, null, false));
            string body_text = build_update_body (session_id, correct, only_review, fsrs_input, incorrect_answer);
            send (UPDATE_METHOD, path, null, body_text, (body, error) => {
                callback (error);
            });
        }
    }

    /**
     * Receives a response body or the error that prevented it.
     *
     * @param body response body, or null on error
     * @param error the ApiError, or null on success
     */
    public delegate void BodyCallback (string? body, Error? error);

    /**
     * Receives the result of BunproApi.check_connection ().
     *
     * @param online true if the server answered
     */
    public delegate void ConnectionCallback (bool online);

    /**
     * Receives the result of BunproApi.fetch_due ().
     *
     * @param due the counts, or null on error
     * @param error the ApiError, or null on success
     */
    public delegate void DueCallback (DueCounts? due, Error? error);

    /**
     * Receives the result of BunproApi.fetch_review_session ().
     *
     * @param session the batch of reviews, or null on error
     * @param error the ApiError, or null on success
     */
    public delegate void SessionCallback (ReviewSession? session, Error? error);

    /**
     * Receives the result of BunproApi.fetch_learn ().
     *
     * @param points the grammar points to learn, or null on error
     * @param error the ApiError, or null on success
     */
    public delegate void LearnCallback (GenericArray<LearnPoint>? points, Error? error);

    /**
     * Receives the result of BunproApi.submit_review ().
     *
     * @param error the ApiError, or null on success
     */
    public delegate void DoneCallback (Error? error);
}
