namespace KiBunpro {
    /**
     * Moves data between Bunpro and the ReviewCache: sends the answers
     * given offline and downloads new batches of reviews.
     */
    public class ReviewSync : Object {
        /** The outbox changed (an answer was sent or dropped). */
        public signal void outbox_changed ();

        internal BunproApi api;
        public ReviewCache cache;
        /** True while answers are being sent. */
        internal bool flushing = false;
        /** Callbacks waiting for the running flush to end. */
        internal GenericArray<Waiter> waiting = new GenericArray<Waiter> ();

        /**
         * @param api Bunpro client
         * @param cache local reviews and outbox
         */
        public ReviewSync (BunproApi api, ReviewCache cache) {
            this.api = api;
            this.cache = cache;
        }

        /**
         * Sends the waiting answers to Bunpro, oldest first, one at a time.
         *
         * Stops at the first network failure and keeps the rest for the
         * next try. An answer that Bunpro rejects with an HTTP error is
         * logged and dropped, because sending it again would fail the same
         * way and block the answers after it.
         *
         * @param callback receives null when the outbox is empty, or the
         *     network error that stopped it
         */
        public void flush (owned DoneCallback? callback = null) {
            if (callback != null) {
                waiting.add (new Waiter ((owned) callback));
            }
            if (flushing) {
                return;
            }
            flushing = true;
            send_next ();
        }

        /** Sends the oldest answer, then the next, until done. */
        private void send_next () {
            PendingAnswer? answer = cache.next_pending ();
            if (answer == null) {
                end_flush (null);
                return;
            }
            if (!api.has_api_key ()) {
                end_flush (new ApiError.NO_API_KEY ("No API key set. Add it in Settings."));
                return;
            }
            api.submit_review (answer.review_id, answer.session_id, answer.correct, answer.only_review,
                answer.fsrs_input, "", (error) => {
                if (error is ApiError.NETWORK) {
                    end_flush (error);
                    return;
                }
                if (error != null) {
                    warning ("Dropping the answer to review %s: %s", answer.review_id, error.message);
                }
                cache.drop_next_pending ();
                outbox_changed ();
                send_next ();
            });
        }

        /**
         * Ends a flush and tells everyone who waited for it.
         *
         * @param error null if every answer was sent
         */
        private void end_flush (Error? error) {
            flushing = false;
            GenericArray<Waiter> callbacks = waiting;
            waiting = new GenericArray<Waiter> ();
            for (int i = 0; i < callbacks.length; i++) {
                callbacks[i].callback (error);
            }
        }

        /**
         * Downloads a new batch of reviews into the cache, replacing the
         * old one.
         *
         * The waiting answers are sent first, so that the new batch
         * reflects them; if they cannot be sent, nothing is downloaded.
         *
         * @param filter which reviews to download
         * @param callback receives null on success, or the error
         */
        public void download (ReviewFilter filter, owned DoneCallback callback) {
            flush ((error) => {
                if (error != null) {
                    callback (error);
                    return;
                }
                api.fetch_review_json (filter, (body, fetch_error) => {
                    if (fetch_error != null) {
                        callback (fetch_error);
                        return;
                    }
                    try {
                        cache.replace (body, filter.only_review ());
                    } catch (Error e) {
                        callback (new ApiError.PARSE ("Could not store the reviews: %s", e.message));
                        return;
                    }
                    callback (null);
                });
            });
        }
    }

    /**
     * Holds a callback in a list (Vala cannot keep delegates with a
     * target in an array).
     */
    internal class Waiter : Object {
        internal DoneCallback callback;

        internal Waiter (owned DoneCallback callback) {
            this.callback = (owned) callback;
        }
    }
}
