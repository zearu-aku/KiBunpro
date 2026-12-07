namespace KiBunpro {
    /**
     * Wrapping label whose kanji readings appear when the kanji is tapped.
     *
     * Bunpro writes readings as 寝（ね）. The label hides them and shows
     * kanji alone; tapping a kanji group shows its reading, and tapping it
     * again hides it. See ReadingText for the rule.
     */
    public class ReadingLabel : Gtk.EventBox {
        /** The label inside. */
        public Gtk.Label label;
        internal ReadingText? text = null;
        /** Width at which the text wraps at the latest, in pixels. */
        internal int wrap_width;
        /** Centered text (the default) or left-aligned paragraphs. */
        internal bool centered;

        /**
         * @param scale font size factor
         * @param width_share share of the content width the text may use;
         *     less than 1 keeps long text visibly centered
         * @param centered false for left-aligned text, such as paragraphs
         */
        public ReadingLabel (double scale, double width_share = 1.0, bool centered = true) {
            wrap_width = (int) (Ui.content_width * width_share);
            this.centered = centered;
            set_visible_window (false);
            label = Ui.wrapping_label ("", scale);
            label.set_justify (centered ? Gtk.Justification.CENTER : Gtk.Justification.LEFT);
            label.set_alignment (centered ? 0.5f : 0.0f, 0.0f);
            add (label);
            add_events (Gdk.EventMask.BUTTON_PRESS_MASK);
            button_press_event.connect (on_press);
        }

        /**
         * Shows text with tappable readings.
         *
         * @param content text whose template is set
         */
        public void set_reading_text (ReadingText content) {
            text = content;
            show_markup (content.render ());
        }

        /**
         * Shows plain markup without tappable readings.
         *
         * @param markup valid Pango markup
         */
        public void set_markup (string markup) {
            text = null;
            show_markup (markup);
        }

        /**
         * Puts markup in the label, centered, with balanced lines.
         *
         * GTK 2 draws a wrapping label that fits on one line at the left,
         * whatever its alignment, so wrapping is only turned on for text
         * wider than wrap_width. Text that needs wrapping is wrapped at the
         * narrowest width that keeps the same number of lines, so that all
         * lines have similar lengths and the block looks centered instead
         * of a full first line followed by a short one.
         *
         * Text is measured with the label's own Pango context, which knows
         * the screen resolution (a bare Gdk context assumes 96 dpi).
         *
         * @param markup valid Pango markup
         */
        private void show_markup (string markup) {
            label.set_markup (markup);
            if (!centered) {
                // Left-aligned wrapping works as expected in GTK 2.
                label.set_line_wrap (true);
                label.set_size_request (wrap_width, -1);
                return;
            }
            var layout = label.create_pango_layout (null);
            layout.set_markup (markup, -1);
            int width, height;
            layout.get_pixel_size (out width, out height);
            if (width <= wrap_width) {
                label.set_line_wrap (false);
                label.set_size_request (-1, -1);
                return;
            }
            layout.set_width (wrap_width * Pango.SCALE);
            int lines = layout.get_line_count ();
            // Start from an even split and widen step by step until the
            // text fits in the same number of lines again.
            int step = int.max (Ui.em / 6, 4);
            int balanced = int.min (wrap_width, width / lines + step);
            while (balanced < wrap_width) {
                layout.set_width (balanced * Pango.SCALE);
                if (layout.get_line_count () <= lines) {
                    break;
                }
                balanced = int.min (wrap_width, balanced + step);
            }
            label.set_line_wrap (true);
            label.set_size_request (balanced, -1);
        }

        /**
         * Toggles the reading of the kanji group under the tap.
         *
         * @param widget this widget
         * @param event the button press
         * @return true if a reading was toggled
         */
        private bool on_press (Gtk.Widget widget, Gdk.EventButton event) {
            if (text == null || text.readings.length == 0) {
                return false;
            }
            // Event coordinates are relative to this widget; the layout
            // offsets are in the coordinates of the parent window.
            Gtk.Allocation area;
            get_allocation (out area);
            int offset_x, offset_y;
            label.get_layout_offsets (out offset_x, out offset_y);
            int x = (int) event.x + area.x - offset_x;
            int y = (int) event.y + area.y - offset_y;
            int index, trailing;
            if (!label.get_layout ().xy_to_index (x * Pango.SCALE, y * Pango.SCALE, out index, out trailing)) {
                return false;
            }
            Reading? group = text.reading_at (index);
            if (group == null) {
                return false;
            }
            group.shown = !group.shown;
            show_markup (text.render ());
            return true;
        }
    }
}
