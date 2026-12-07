#!/usr/bin/env python3
"""Local stand-in for Bunpro's Frontend API, for testing KiBunpro on a computer.

It serves the routes KiBunpro uses, checks authentication the same way
KiBunpro sends it, and prints every review update it receives. Nothing is
sent to Bunpro.

Usage:
    python3 tools/mock_server.py [--port 8080] [--fixture FILE]
                                 [--learn-fixture FILE] [--learn-quiz-fixture FILE]
                                 [--api-key KEY] [--fail-updates N]

Then start KiBunpro with:
    ./build/kibunpro --base-url http://127.0.0.1:8080/api/frontend
"""

import argparse
import json
import re
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

PREFIX = "/api/frontend"
AUTH_FLAG = "dangerously_authenticate_using_api_token"
UPDATE_ROUTE = re.compile(r"^/reviews/([^/]+)/update$")
RESOURCES = Path(__file__).resolve().parent.parent / "src" / "test" / "resources"
DEFAULT_FIXTURE = RESOURCES / "quiz_index.json"
DEFAULT_LEARN_FIXTURE = RESOURCES / "learn.json"
DEFAULT_LEARN_QUIZ_FIXTURE = RESOURCES / "learn_quiz.json"
VOCAB_FIXTURE = RESOURCES / "quiz_index_vocab.json"
LEARN_VOCAB_FIXTURE = RESOURCES / "learn_vocab.json"
USER_QUEUE_FIXTURE = RESOURCES / "user_queue.json"
VOCAB_DECK_ID = "19"


class MockState:
    """Settings and counters shared by all requests.

    Attributes:
        quiz_index: parsed fixture returned by reviews/quiz_index.
        learn: parsed fixture returned by learn.
        learn_quiz: parsed fixture returned by learn/quiz.
        api_key: key the client must send, or None to accept any key.
        failures_left: number of update requests still to answer with HTTP 500.
        answered: review ids already updated, used to compute the due count.
    """

    def __init__(self, quiz_index, learn, learn_quiz, api_key, fail_updates):
        self.quiz_index = quiz_index
        self.learn = learn
        self.learn_quiz = learn_quiz
        self.api_key = api_key
        self.failures_left = fail_updates
        self.answered = set()
        with VOCAB_FIXTURE.open(encoding="utf-8") as vocab, \
                LEARN_VOCAB_FIXTURE.open(encoding="utf-8") as learn_vocab, \
                USER_QUEUE_FIXTURE.open(encoding="utf-8") as queue:
            self.vocab_quiz_index = json.load(vocab)
            self.learn_vocab = json.load(learn_vocab)
            self.user_queue = json.load(queue)

    @staticmethod
    def review_ids(quiz_index):
        """Return the review ids of a quiz_index fixture."""
        return {entry["data"]["id"]
                for name in ("pending_wrapup", "pending_attempt")
                for entry in quiz_index.get(name, [])}

    def due_grammar(self):
        """Return how many grammar fixture reviews have not been answered yet."""
        return len(self.review_ids(self.quiz_index) - self.answered)

    def due_vocab(self):
        """Return how many vocab fixture reviews have not been answered yet."""
        return len(self.review_ids(self.vocab_quiz_index) - self.answered)

    def all_reviews(self):
        """Return grammar and vocab reviews in one quiz_index, as without only_review."""
        merged = dict(self.quiz_index)
        for name in ("pending_attempt", "pending_wrapup"):
            merged[name] = self.quiz_index.get(name, []) + self.vocab_quiz_index.get(name, [])
        return merged


class Handler(BaseHTTPRequestHandler):
    """Answers KiBunpro's requests using the shared MockState."""

    state = None  # set in main()

    def send_json(self, status, payload):
        """Send a JSON response.

        Args:
            status: HTTP status code.
            payload: object serialized as the body.
        """
        body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def authenticated(self, query):
        """Check the auth flag and bearer token; send 401 if they are wrong.

        Args:
            query: parsed query string of the request.

        Returns:
            True if the request may proceed.
        """
        header = self.headers.get("Authorization", "")
        token = header[len("Bearer "):] if header.startswith("Bearer ") else ""
        flag_ok = query.get(AUTH_FLAG) == ["true"]
        key_ok = token != "" and (self.state.api_key is None or token == self.state.api_key)
        if flag_ok and key_ok:
            return True
        self.send_json(401, {"error": "missing flag" if not flag_ok else "invalid token"})
        return False

    def route(self):
        """Split the URL into a path below /api/frontend and its query.

        Returns:
            (path, query), with path None for URLs outside the API.
        """
        url = urlparse(self.path)
        if not url.path.startswith(PREFIX):
            return None, {}
        return url.path[len(PREFIX):] or "/", parse_qs(url.query)

    def do_GET(self):
        """Serve the connection check, user/due, user/queue, reviews/quiz_index and learn."""
        path, query = self.route()
        if path == "/":
            # Connection check: KiBunpro only needs any HTTP answer.
            self.send_json(404, {"error": "not found"})
            return
        if path is None:
            self.send_json(404, {"error": "not found"})
            return
        if not self.authenticated(query):
            return
        if path == "/user/due":
            self.send_json(200, {"total_due_grammar": self.state.due_grammar(),
                                 "total_due_vocab": self.state.due_vocab()})
        elif path == "/reviews/quiz_index":
            only = query.get("only_review")
            if only == ["GrammarPoint"]:
                self.send_json(200, self.state.quiz_index)
            elif only == ["Vocab"]:
                self.send_json(200, self.state.vocab_quiz_index)
            elif only is None:
                self.send_json(200, self.state.all_reviews())
            else:
                self.send_json(400, {"error": "unknown only_review"})
        elif path == "/user/queue":
            self.send_json(200, self.state.user_queue)
        elif path == "/learn":
            if query.get("deck_id") == [VOCAB_DECK_ID]:
                self.send_json(200, self.state.learn_vocab)
            else:
                self.send_json(200, self.state.learn)
        elif path == "/learn/quiz":
            # The website uses POST; a GET fails like on Bunpro.
            self.send_json(500, {"error": "learn/quiz needs POST"})
        else:
            self.send_json(404, {"error": "not found"})

    def do_POST(self):
        """Start the learn quiz (learn/quiz) or record a review update (reviews/{id}/update)."""
        path, query = self.route()
        if path == "/learn/quiz":
            if not self.authenticated(query):
                return
            length = int(self.headers.get("Content-Length", "0"))
            body = self.rfile.read(length).decode()
            print(f"LEARN_QUIZ {body}", flush=True)
            vocab = '"reviewable_type":"vocab"' in body
            self.send_json(200, self.state.vocab_quiz_index if vocab else self.state.learn_quiz)
            return
        match = UPDATE_ROUTE.match(path or "")
        if match is None:
            self.send_json(404, {"error": "not found"})
            return
        if not self.authenticated(query):
            return
        length = int(self.headers.get("Content-Length", "0"))
        try:
            body = json.loads(self.rfile.read(length) or b"{}")
        except json.JSONDecodeError:
            self.send_json(400, {"error": "body is not JSON"})
            return
        if self.state.failures_left > 0:
            self.state.failures_left -= 1
            print(f"UPDATE {match.group(1)} -> simulated failure", flush=True)
            self.send_json(500, {"error": "simulated failure"})
            return
        self.state.answered.add(match.group(1))
        print(f"UPDATE {match.group(1)} {json.dumps(body)}", flush=True)
        self.send_json(200, {"ok": True})

    def log_message(self, fmt, *args):
        """Log requests to stderr in a compact form."""
        sys.stderr.write("%s %s\n" % (self.command, self.path))


def main():
    """Parse the arguments and serve until interrupted."""
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--port", type=int, default=8080, help="port to listen on (default 8080)")
    parser.add_argument("--fixture", type=Path, default=DEFAULT_FIXTURE, help="quiz_index JSON to serve")
    parser.add_argument("--learn-fixture", type=Path, default=DEFAULT_LEARN_FIXTURE, help="learn JSON to serve")
    parser.add_argument("--learn-quiz-fixture", type=Path, default=DEFAULT_LEARN_QUIZ_FIXTURE,
                        help="learn/quiz JSON to serve")
    parser.add_argument("--api-key", default=None, help="only accept this key (default: any non-empty key)")
    parser.add_argument("--fail-updates", type=int, default=0, metavar="N",
                        help="answer the first N review updates with HTTP 500")
    args = parser.parse_args()

    with args.fixture.open(encoding="utf-8") as fixture, \
            args.learn_fixture.open(encoding="utf-8") as learn, \
            args.learn_quiz_fixture.open(encoding="utf-8") as learn_quiz:
        Handler.state = MockState(json.load(fixture), json.load(learn), json.load(learn_quiz),
                                  args.api_key, args.fail_updates)

    server = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    print(f"Mock Bunpro API on http://127.0.0.1:{args.port}{PREFIX}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
