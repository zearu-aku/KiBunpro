namespace KiBunpro {
    public errordomain HttpError {
        /** No HTTP response at all: DNS, connection, TLS or timeout. */
        NETWORK
    }

    /**
     * Status code and body of an HTTP response.
     */
    public class HttpResponse : Object {
        /** HTTP status code. */
        public long status;
        /** Response body as text. */
        public string body;

        /**
         * @param status HTTP status code
         * @param body response body as text
         */
        public HttpResponse (long status, string body) {
            this.status = status;
            this.body = body;
        }

        /** True for 2xx status codes. */
        public bool is_success () {
            return status >= 200 && status < 300;
        }
    }

    /**
     * Receives the result of HttpClient.request ().
     *
     * Exactly one of the two arguments is non-null.
     *
     * @param response the response, whatever its status code
     * @param failure description of a transport failure (no response)
     */
    public delegate void ResponseCallback (HttpResponse? response, string? failure);

    /**
     * Small HTTP client built on libcurl.
     *
     * libcurl is used because it is part of the Kindle firmware. Transfers
     * are blocking, so request () runs them on a worker thread and calls
     * back in the GTK main loop, keeping the UI responsive.
     *
     * Note for maintainers: the Kindle has GLib 2.29, and current valac
     * generates GLib 2.36+ calls for ``async`` methods and 2.38+ calls for
     * ``private`` instance fields and automatic properties. KiBunpro
     * therefore uses callbacks, ``internal`` fields and plain public fields
     * throughout. tools/check-glib-compat.py enforces this in "meson test".
     */
    public class HttpClient : Object {
        /** Seconds allowed to establish the connection. */
        public long connect_timeout = 10;
        /** Seconds allowed for the whole transfer. */
        public long total_timeout = 30;
        /** Value of the User-Agent header. */
        public string user_agent = "KiBunpro/" + VERSION;
        /**
         * Optional CA bundle path, for systems whose certificate store is
         * outdated. Read from KIBUNPRO_CA_BUNDLE by default.
         */
        public string? ca_bundle = Environment.get_variable ("KIBUNPRO_CA_BUNDLE");

        /**
         * Initializes GLib threads and libcurl. Call once at the very start
         * of main (), before any other GLib call that may use threads.
         */
        public static void global_init () {
            // Required before using threads on GLib < 2.32 (the Kindle).
            GThreadCompat.init (null);
            Curl.global_init (Curl.GLOBAL_DEFAULT);
        }

        /**
         * libcurl write callback: appends received bytes to a StringBuilder.
         *
         * @param data received bytes (not NUL terminated)
         * @param size size of one item
         * @param nmemb number of items
         * @param user_data the StringBuilder passed as WRITEDATA
         * @return number of bytes consumed
         */
        private static size_t on_write (char* data, size_t size, size_t nmemb, void* user_data) {
            size_t total = size * nmemb;
            unowned StringBuilder buffer = (StringBuilder) user_data;
            buffer.append_len ((string) data, (ssize_t) total);
            return total;
        }

        /**
         * Performs a request and waits for it (blocking).
         *
         * Any HTTP status, including 4xx and 5xx, is returned as a response;
         * only transport failures raise an error.
         *
         * @param method HTTP method, for example "GET" or "POST"
         * @param url absolute URL
         * @param headers header lines such as "Accept: application/json"
         * @param body request body, or null for none
         * @return the response
         * @throws HttpError.NETWORK if no response was received
         */
        public HttpResponse perform (string method, string url, string[] headers, string? body) throws HttpError {
            var handle = new Curl.EasyHandle ();
            var buffer = new StringBuilder ();
            Curl.WriteCallback write_callback = on_write;

            Curl.SList? header_list = null;
            foreach (unowned string header in headers) {
                header_list = Curl.SList.append ((owned) header_list, header);
            }

            handle.setopt (Curl.Option.URL, url);
            handle.setopt (Curl.Option.NOSIGNAL, (long) 1);
            handle.setopt (Curl.Option.FOLLOWLOCATION, (long) 1);
            handle.setopt (Curl.Option.CONNECTTIMEOUT, connect_timeout);
            handle.setopt (Curl.Option.TIMEOUT, total_timeout);
            handle.setopt (Curl.Option.USERAGENT, user_agent);
            handle.setopt (Curl.Option.ACCEPT_ENCODING, "");
            handle.setopt (Curl.Option.WRITEFUNCTION, write_callback);
            handle.setopt (Curl.Option.WRITEDATA, (void*) buffer);
            if (header_list != null) {
                handle.setopt (Curl.Option.HTTPHEADER, (void*) header_list);
            }
            if (ca_bundle != null && ca_bundle != "") {
                handle.setopt (Curl.Option.CAINFO, ca_bundle);
            }

            // libcurl does not copy POSTFIELDS: the payload must stay alive
            // until perform () returns, so it lives at function scope.
            string payload = body ?? "";
            if (method == "GET") {
                handle.setopt (Curl.Option.HTTPGET, (long) 1);
            } else {
                if (method != "POST") {
                    handle.setopt (Curl.Option.CUSTOMREQUEST, method);
                }
                handle.setopt (Curl.Option.POSTFIELDS, payload);
                handle.setopt (Curl.Option.POSTFIELDSIZE, (long) payload.length);
            }

            Curl.Code code = handle.perform ();
            if (code != Curl.Code.OK) {
                throw new HttpError.NETWORK ("%s %s failed: %s", method, url, Curl.strerror (code));
            }
            long status = 0;
            handle.getinfo (Curl.Info.RESPONSE_CODE, &status);
            return new HttpResponse (status, buffer.str);
        }

        /**
         * Performs a request on a worker thread without blocking the UI.
         *
         * The callback always runs later in the main loop, never before this
         * method returns.
         *
         * @param method HTTP method
         * @param url absolute URL
         * @param headers header lines
         * @param body request body, or null for none
         * @param callback receives the response or the failure
         */
        public void request (string method, string url, string[] headers, string? body,
            owned ResponseCallback callback) {
            // The parameters belong to the caller and may be freed as soon as
            // this method returns, so the worker thread gets its own copies.
            string request_method = method;
            string request_url = url;
            string[] request_headers = headers;
            string? request_body = body;

            HttpResponse? response = null;
            string? failure = null;
            SourceFunc deliver = () => {
                callback (response, failure);
                return false;
            };
            ThreadFunc<bool> work = () => {
                try {
                    response = perform (request_method, request_url, request_headers, request_body);
                } catch (HttpError e) {
                    failure = e.message;
                }
                Idle.add ((owned) deliver);
                return true;
            };
            try {
                // Thread.create, not new Thread (): the Kindle's GLib 2.29
                // predates g_thread_new ().
                Thread.create<bool> ((owned) work, false);
            } catch (ThreadError e) {
                failure = "Could not start a request thread: " + e.message;
                Idle.add ((owned) deliver);
            }
        }
    }
}
