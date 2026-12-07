namespace KiBunpro {
    [CCode (cname = "gtk_widget_get_snapshot")]
    private extern Gdk.Pixmap? widget_snapshot (Gtk.Widget widget, Gdk.Rectangle? clip_rect);

    /**
     * Alert dialog drawn like the Kindle's: a white box with a black
     * outline, a bold title, a message and two buttons on the right, over
     * a dimmed picture of the screen behind it.
     *
     * Separate dialog windows are unreliable under the Kindle window
     * manager, so the alert is a view that temporarily replaces the
     * current one. The screen behind is a snapshot of the previous view
     * with every other pixel turned white, the checkerboard the Kindle
     * uses to fade the background.
     */
    public class MessageView : Gtk.EventBox {
        /** Outline width of the dialog box, in pixels. */
        private const int OUTLINE = 2;

        /**
         * Emitted once when a button is pressed.
         *
         * @param accepted true for the accept button, false for the other
         */
        public signal void answered (bool accepted);

        /** Picture of the view behind the dialog, or null. */
        internal Gdk.Pixmap? background = null;
        internal Cairo.Pattern checkerboard;

        /**
         * @param title short headline
         * @param detail explanation (plain text)
         * @param accept_label text of the accept (black) button
         * @param reject_label text of the reject (outlined) button
         * @param behind view shown behind the dialog, or null for a white
         *     screen
         */
        public MessageView (string title, string detail, string accept_label, string reject_label,
            Gtk.Widget? behind) {
            if (behind != null && behind.get_realized ()) {
                background = widget_snapshot (behind, null);
            }
            checkerboard = make_checkerboard ();
            set_app_paintable (true);
            expose_event.connect (paint_background);

            // Like the Kindle's alerts: a clear margin to the screen edges
            // and generous padding inside the box.
            int padding = Ui.em / 2;
            int box_width = Ui.content_width - Ui.em * 2;
            int text_width = box_width - padding * 2 - OUTLINE * 2;

            var title_label = Ui.wrapping_label ("<b>%s</b>".printf (Markup.escape_text (title)), 1.2);
            title_label.set_size_request (text_width, -1);
            var detail_label = Ui.wrapping_label (Markup.escape_text (detail), 1.0);
            detail_label.set_size_request (text_width, -1);

            var accept_button = Ui.button (accept_label, 1.1, ButtonStyle.PRIMARY);
            var reject_button = Ui.button (reject_label, 1.1, ButtonStyle.SECONDARY);
            accept_button.clicked.connect (() => answered (true));
            reject_button.clicked.connect (() => answered (false));
            // Only a minimum width: the height comes from the text and the
            // button padding, so the label is never clipped.
            int button_width = box_width / 4;
            Ui.set_min_width (accept_button, button_width);
            Ui.set_min_width (reject_button, button_width);

            var buttons = new Gtk.HBox (true, Ui.padding * 2);
            buttons.pack_start (reject_button, true, true, 0);
            buttons.pack_start (accept_button, true, true, 0);
            var button_row = new Gtk.HBox (false, 0);
            button_row.pack_end (buttons, false, false, 0);

            var content = new Gtk.VBox (false, padding / 2);
            content.set_border_width (padding);
            content.pack_start (title_label, false, false, 0);
            content.pack_start (detail_label, false, false, 0);
            content.pack_start (button_row, false, false, padding / 2);

            var box = new Gtk.EventBox ();
            box.set_app_paintable (true);
            box.expose_event.connect (paint_box);
            box.add (content);

            var center = new Gtk.Alignment (0.5f, 0.5f, 0, 0);
            box.set_size_request (box_width, -1);
            center.add (box);
            add (center);
        }

        /**
         * Creates the 2x2 pattern that whitens every other pixel.
         *
         * @return a repeating cairo pattern
         */
        private static Cairo.Pattern make_checkerboard () {
            var tile = new Cairo.ImageSurface (Cairo.Format.ARGB32, 2, 2);
            var cr = new Cairo.Context (tile);
            cr.set_source_rgb (1, 1, 1);
            cr.rectangle (0, 0, 1, 1);
            cr.rectangle (1, 1, 1, 1);
            cr.fill ();
            var pattern = new Cairo.Pattern.for_surface (tile);
            pattern.set_extend (Cairo.Extend.REPEAT);
            return pattern;
        }

        /**
         * Paints the faded screen behind the dialog.
         *
         * @param widget this widget
         * @param event the expose event
         * @return false, so the dialog is drawn on top
         */
        private bool paint_background (Gtk.Widget widget, Gdk.EventExpose event) {
            if (event.window != get_window ()) {
                return false;
            }
            var cr = Gdk.cairo_create (event.window);
            Gdk.cairo_region (cr, event.region);
            cr.clip ();
            if (background != null) {
                Gdk.cairo_set_source_pixmap (cr, background, 0, 0);
                cr.paint ();
            } else {
                // Nothing to fade: a light gray dither on white.
                cr.set_source_rgb (0.75, 0.75, 0.75);
                cr.paint ();
            }
            cr.set_source (checkerboard);
            cr.paint ();
            return false;
        }

        /**
         * Paints the white dialog box with its black outline.
         *
         * @param widget the dialog box
         * @param event the expose event
         * @return false, so the dialog contents are drawn
         */
        private bool paint_box (Gtk.Widget widget, Gdk.EventExpose event) {
            if (event.window != widget.get_window ()) {
                return false;
            }
            Gtk.Allocation area;
            widget.get_allocation (out area);
            var cr = Gdk.cairo_create (event.window);
            cr.set_source_rgb (1, 1, 1);
            cr.paint ();
            cr.set_source_rgb (0, 0, 0);
            cr.set_line_width (OUTLINE);
            cr.rectangle (OUTLINE / 2.0, OUTLINE / 2.0, area.width - OUTLINE, area.height - OUTLINE);
            cr.stroke ();
            return false;
        }
    }
}
