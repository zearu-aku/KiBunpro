namespace KiBunpro {
    /**
     * White box with an outline around a group of content, like the panels
     * of the Bunpro website. The background stays white on purpose: gray
     * fills are dithered on e-ink and make scrolling noticeably slower.
     */
    public class Card : Gtk.EventBox {
        /** Outline width in pixels. */
        internal int outline;
        /** Outline color as a gray level, 0 for black. */
        internal double outline_gray;
        /** The box that holds the content. */
        public Gtk.VBox content;

        /**
         * @param padding space between the edge and the content, in pixels
         * @param outline outline width in pixels
         * @param outline_gray outline color as a gray level, 0 for black
         */
        public Card (int padding, int outline = 1, double outline_gray = 0.7) {
            this.outline = outline;
            this.outline_gray = outline_gray;
            content = new Gtk.VBox (false, Ui.em / 5);
            content.set_border_width (padding);
            add (content);
            set_app_paintable (true);
            expose_event.connect (paint);
        }

        /**
         * Paints the background and the outline.
         *
         * @param widget this card
         * @param event the expose event
         * @return false, so the content is drawn too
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
            cr.set_source_rgb (outline_gray, outline_gray, outline_gray);
            cr.set_line_width (outline);
            cr.rectangle (outline / 2.0, outline / 2.0, area.width - outline, area.height - outline);
            cr.stroke ();
            return false;
        }
    }

    /**
     * Warning sign drawn with cairo: a black triangle with a white "!".
     * Drawn rather than typed as ⚠ because the Kindle fonts may lack it.
     */
    public class WarningIcon : Gtk.DrawingArea {
        /**
         * @param size width and height in pixels
         */
        public WarningIcon (int size) {
            set_size_request (size, size);
            expose_event.connect (paint);
        }

        /**
         * Draws the sign.
         *
         * @param widget this icon
         * @param event the expose event
         * @return true, nothing else draws here
         */
        private bool paint (Gtk.Widget widget, Gdk.EventExpose event) {
            Gtk.Allocation area;
            get_allocation (out area);
            double s = double.min (area.width, area.height);
            double x = (area.width - s) / 2;
            double y = (area.height - s) / 2;
            var cr = Gdk.cairo_create (event.window);
            cr.move_to (x + s / 2, y + s * 0.08);
            cr.line_to (x + s * 0.97, y + s * 0.92);
            cr.line_to (x + s * 0.03, y + s * 0.92);
            cr.close_path ();
            cr.set_source_rgb (0, 0, 0);
            cr.fill ();
            cr.set_source_rgb (1, 1, 1);
            cr.set_line_width (s * 0.1);
            cr.move_to (x + s / 2, y + s * 0.38);
            cr.line_to (x + s / 2, y + s * 0.66);
            cr.stroke ();
            cr.arc (x + s / 2, y + s * 0.8, s * 0.06, 0, 2 * Math.PI);
            cr.fill ();
            return true;
        }
    }
}
