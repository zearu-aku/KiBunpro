namespace KiBunpro {
    /**
     * Text field drawn like the Kindle's: a plain rectangle with a thin
     * dark outline and generous padding around the text.
     *
     * The Gtk.Entry inside has no frame of its own; use the entry field
     * to read and change the text.
     */
    public class KindleEntry : Gtk.EventBox {
        /** Outline width in pixels. */
        private const int OUTLINE = 1;

        /** The text entry inside the outline. */
        public Gtk.Entry entry;

        /**
         * @param scale font size factor of the text
         */
        public KindleEntry (double scale) {
            entry = new Gtk.Entry ();
            entry.set_has_frame (false);
            entry.modify_font (Ui.font (scale));

            int vertical = Ui.em / 6;
            int horizontal = Ui.em / 3;
            var padding = new Gtk.Alignment (0, 0.5f, 1, 0);
            padding.set_padding (vertical, vertical, horizontal, horizontal);
            padding.add (entry);
            add (padding);

            set_app_paintable (true);
            expose_event.connect (paint);
        }

        /**
         * Paints the white background and the outline; the class handler
         * then draws the entry.
         *
         * @param widget this widget
         * @param event the expose event
         * @return false, so the entry is drawn too
         */
        private bool paint (Gtk.Widget widget, Gdk.EventExpose event) {
            if (event.window != get_window ()) {
                return false;
            }
            Gtk.Allocation area;
            get_allocation (out area);
            var cr = Gdk.cairo_create (event.window);
            cr.set_source_rgb (1, 1, 1);
            cr.paint ();
            cr.set_source_rgb (0.2, 0.2, 0.2);
            cr.set_line_width (OUTLINE);
            cr.rectangle (OUTLINE / 2.0, OUTLINE / 2.0, area.width - OUTLINE, area.height - OUTLINE);
            cr.stroke ();
            return false;
        }
    }
}
