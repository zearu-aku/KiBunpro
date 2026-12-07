/*
 * Minimal Vala binding for the parts of libcurl's "easy" interface used by
 * KiBunpro. Vala does not ship a libcurl binding, and the Kindle firmware
 * already provides libcurl, so we bind only what we need.
 */
[CCode (cheader_filename = "curl/curl.h")]
namespace Curl {
    [CCode (cname = "CURL_GLOBAL_DEFAULT")]
    public const long GLOBAL_DEFAULT;

    /**
     * Initializes libcurl. Must be called once, before any thread is started.
     *
     * @param flags initialization flags, usually {@link GLOBAL_DEFAULT}
     * @return {@link Code.OK} on success
     */
    [CCode (cname = "curl_global_init")]
    public Code global_init (long flags);

    /**
     * Returns a human readable description of an error code.
     *
     * @param code the code returned by a libcurl call
     * @return a static string owned by libcurl
     */
    [CCode (cname = "curl_easy_strerror")]
    public unowned string strerror (Code code);

    [CCode (cname = "CURLcode", cprefix = "CURLE_", has_type_id = false)]
    public enum Code {
        OK
    }

    [CCode (cname = "CURLoption", cprefix = "CURLOPT_", has_type_id = false)]
    public enum Option {
        URL,
        WRITEFUNCTION,
        WRITEDATA,
        HTTPHEADER,
        POSTFIELDS,
        POSTFIELDSIZE,
        CUSTOMREQUEST,
        HTTPGET,
        TIMEOUT,
        CONNECTTIMEOUT,
        FOLLOWLOCATION,
        USERAGENT,
        NOSIGNAL,
        CAINFO,
        ACCEPT_ENCODING
    }

    [CCode (cname = "CURLINFO", cprefix = "CURLINFO_", has_type_id = false)]
    public enum Info {
        RESPONSE_CODE
    }

    /**
     * Signature of the callback libcurl uses to hand over received data.
     */
    [CCode (cname = "curl_write_callback", has_target = false)]
    public delegate size_t WriteCallback (char* data, size_t size, size_t nmemb, void* user_data);

    /**
     * A libcurl easy handle (one transfer).
     */
    [Compact]
    [CCode (cname = "CURL", free_function = "curl_easy_cleanup")]
    public class EasyHandle {
        [CCode (cname = "curl_easy_init")]
        public EasyHandle ();

        [CCode (cname = "curl_easy_setopt", sentinel = "")]
        public Code setopt (Option option, ...);

        [CCode (cname = "curl_easy_perform")]
        public Code perform ();

        [CCode (cname = "curl_easy_getinfo", sentinel = "")]
        public Code getinfo (Info info, ...);
    }

    /**
     * A libcurl linked list of strings, used for HTTP headers.
     */
    [Compact]
    [CCode (cname = "struct curl_slist", free_function = "curl_slist_free_all")]
    public class SList {
        [CCode (cname = "curl_slist_append")]
        public static SList append (owned SList? list, string data);
    }
}
