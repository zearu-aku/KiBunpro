namespace KiBunpro {
    /**
     * Check box drawn like the Kindle's: a square outline with a check
     * mark, sized from the text so it stays easy to tap on a 300 dpi
     * screen. The GTK 2 check box is too small there.
     */
    public class KindleCheck : KindleButton {
        /** Emitted when the check box is ticked or unticked. */
        public signal void changed ();

        /** Whether the box is ticked. */
        public bool checked = false;

        /** Empty widget that reserves the space of the square. */
        internal Gtk.Alignment box;

        /**
         * @param text label next to the box
         */
        public KindleCheck (string text) {
            base (ButtonStyle.FLAT);
            int size = Ui.em * 3 / 5;
            // No window of its own (unlike Gtk.DrawingArea), so taps on the
            // square reach the button; the button paints it.
            box = new Gtk.Alignment (0, 0, 0, 0);
            box.set_size_request (size, size);

            var row = new Gtk.HBox (false, Ui.em / 5);
            var box_holder = new Gtk.Alignment (0.5f, 0.5f, 0, 0);
            box_holder.add (box);
            row.pack_start (box_holder, false, false, 0);
            var label = Ui.plain_label (text);
            label.set_alignment (0.0f, 0.5f);
            row.pack_start (label, false, false, 0);
            add (row);
            apply_label_colors ();
            clicked.connect (() => {
                checked = !checked;
                queue_draw ();
                changed ();
            });
        }

        /**
         * Paints the button, then the square and, when ticked, the check
         * mark.
         *
         * @param event the expose event
         * @return false, so other handlers may run
         */
        public override bool expose_event (Gdk.EventExpose event) {
            base.expose_event (event);
            Gtk.Allocation area;
            box.get_allocation (out area);
            var cr = Gdk.cairo_create (event.window);
            double line = double.max (2.0, area.width / 12.0);
            cr.set_line_width (line);
            cr.set_source_rgb (0, 0, 0);
            cr.rectangle (area.x + line / 2, area.y + line / 2, area.width - line, area.height - line);
            cr.stroke ();
            if (checked) {
                double x = area.x;
                double y = area.y;
                double s = area.width;
                cr.set_line_width (line * 1.5);
                cr.move_to (x + s * 0.22, y + s * 0.52);
                cr.line_to (x + s * 0.42, y + s * 0.72);
                cr.line_to (x + s * 0.78, y + s * 0.28);
                cr.stroke ();
            }
            return false;
        }
    }
}
