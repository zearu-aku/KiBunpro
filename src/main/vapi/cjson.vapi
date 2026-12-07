/*
 * Minimal Vala binding for cJSON (https://github.com/DaveGamble/cJSON).
 *
 * KiBunpro compiles the vendored copy in src/third_party/cjson into the
 * binary. The Kindle firmware has its own, much older and modified libcjson,
 * which is deliberately not used.
 */
[CCode (cheader_filename = "cJSON.h")]
namespace CJson {
    /**
     * Frees memory returned by cJSON, such as the text from print ().
     *
     * @param memory pointer returned by cJSON
     */
    [CCode (cname = "cJSON_free")]
    public void free (void* memory);

    /**
     * One JSON value. A value returned by parse () or create_object () owns
     * all its children; everything reached from it is borrowed.
     */
    [Compact]
    [CCode (cname = "cJSON", free_function = "cJSON_Delete")]
    public class Node {
        /** Next sibling in an array or object, or null. */
        public unowned Node? next;
        /** First child of an array or object, or null. */
        public unowned Node? child;
        /** Text of a string value. */
        public unowned string? valuestring;
        /** Number value. */
        public double valuedouble;
        /** Member name when this value is inside an object. */
        [CCode (cname = "string")]
        public unowned string? name;

        /**
         * Parses JSON text.
         *
         * @param text JSON document
         * @return the root value, or null if the text is not valid JSON
         */
        [CCode (cname = "cJSON_Parse")]
        public static Node? parse (string text);

        /** Creates an empty object. */
        [CCode (cname = "cJSON_CreateObject")]
        public Node.object ();

        /**
         * Looks up an object member (case sensitive).
         *
         * @param name member name
         * @return the member, or null if missing
         */
        [CCode (cname = "cJSON_GetObjectItemCaseSensitive")]
        public unowned Node? get (string name);

        /** Number of elements of an array or members of an object. */
        [CCode (cname = "cJSON_GetArraySize")]
        public int size ();

        /**
         * Returns an array element.
         *
         * @param index position, starting at 0
         * @return the element, or null if out of range
         */
        [CCode (cname = "cJSON_GetArrayItem")]
        public unowned Node? item (int index);

        [CCode (cname = "cJSON_IsString")]
        public bool is_string ();
        [CCode (cname = "cJSON_IsNumber")]
        public bool is_number ();
        [CCode (cname = "cJSON_IsBool")]
        public bool is_bool ();
        [CCode (cname = "cJSON_IsTrue")]
        public bool is_true ();
        [CCode (cname = "cJSON_IsNull")]
        public bool is_null ();
        [CCode (cname = "cJSON_IsArray")]
        public bool is_array ();
        [CCode (cname = "cJSON_IsObject")]
        public bool is_object ();

        /** Adds a null member to an object. */
        [CCode (cname = "cJSON_AddNullToObject")]
        public unowned Node? add_null (string name);
        /** Adds a boolean member to an object. */
        [CCode (cname = "cJSON_AddBoolToObject")]
        public unowned Node? add_bool (string name, bool value);
        /** Adds a number member to an object. */
        [CCode (cname = "cJSON_AddNumberToObject")]
        public unowned Node? add_number (string name, double value);
        /** Adds a string member to an object. */
        [CCode (cname = "cJSON_AddStringToObject")]
        public unowned Node? add_string (string name, string value);

        /**
         * Serializes the value without whitespace. The result must be
         * released with {@link CJson.free}.
         */
        [CCode (cname = "cJSON_PrintUnformatted")]
        public char* print_unformatted ();
    }
}
