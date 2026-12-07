namespace KiBunpro {
    /**
     * Order in which the questions of a review session are asked.
     *
     * A session has two rounds:
     *
     * 1. Attempts: the ``pending_attempt`` reviews, in order. A miss is
     *    sent to Bunpro as correct=false, which makes the review a wrap-up,
     *    so it is kept for the second round.
     * 2. Wrap-ups: the ``pending_wrapup`` reviews from the response, then
     *    the reviews missed in the first round (the same ids Bunpro would
     *    return as ``pending_wrapup`` on a new request, so no request is
     *    needed). A wrap-up that is missed again is asked again after all
     *    the others, until it is answered correctly.
     *
     * The score counts the current round only: correct answers out of the
     * questions the round started with.
     *
     * Usage: show current (); when the user answers, call answer (); when
     * the next question should appear, call advance (). The session is
     * over when current () returns null.
     */
    public class ReviewQueue : Object {
        /** True during the second round. */
        public bool in_wrapup_round = false;
        /** Questions answered correctly in the current round. */
        public int round_correct = 0;
        /** Number of questions the current round started with. */
        public int round_total = 0;

        internal GenericArray<ReviewItem> round = new GenericArray<ReviewItem> ();
        internal int position = 0;
        /** Reviews waiting for the wrap-up round. */
        internal GenericArray<ReviewItem> wrapups = new GenericArray<ReviewItem> ();

        /**
         * @param session the parsed quiz_index response
         */
        public ReviewQueue (ReviewSession session) {
            var attempts = new GenericArray<ReviewItem> ();
            for (int i = 0; i < session.items.length; i++) {
                ReviewItem item = session.items[i];
                if (item.is_wrapup) {
                    wrapups.add (item);
                } else {
                    attempts.add (item);
                }
            }
            start_round (attempts, false);
            if (round.length == 0) {
                start_wrapup_round ();
            }
        }

        /**
         * The question to show, or null when the session is over.
         *
         * @return the current review
         */
        public ReviewItem? current () {
            return position < round.length ? round[position] : null;
        }

        /**
         * Records the answer to the current question.
         *
         * @param correct whether it was answered correctly
         */
        public void answer (bool correct) {
            ReviewItem? item = current ();
            if (item == null) {
                return;
            }
            if (correct) {
                round_correct++;
            } else if (in_wrapup_round) {
                // Asked again after all the others.
                round.add (item);
            } else {
                wrapups.add (item);
            }
        }

        /**
         * Moves to the next question, starting the wrap-up round after the
         * last attempt.
         */
        public void advance () {
            position++;
            if (position >= round.length && !in_wrapup_round) {
                start_wrapup_round ();
            }
        }

        /**
         * Starts the second round with the collected wrap-ups.
         */
        private void start_wrapup_round () {
            var items = wrapups;
            wrapups = new GenericArray<ReviewItem> ();
            start_round (items, true);
        }

        /**
         * Replaces the current round.
         *
         * @param items questions of the round, in order
         * @param wrapup whether this is the wrap-up round
         */
        private void start_round (GenericArray<ReviewItem> items, bool wrapup) {
            round = items;
            position = 0;
            in_wrapup_round = wrapup;
            round_correct = 0;
            round_total = items.length;
        }
    }
}
