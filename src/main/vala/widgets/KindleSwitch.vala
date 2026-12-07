namespace KiBunpro {
    /**
     * On/off switch drawn like the Kindle's settings toggles: a pill with a
     * round knob. On is a black pill with the knob on the right; off is a
     * white outlined pill with the knob on the left.
     */
    public class KindleSwitch : KindleButton {
        /** Emitted when the switch is flipped by the user. */
        public signal void changed ();

        /** Whether the switch is on. */
        public bool active;

        /** Empty widget that reserves the space of the pill. */
        internal Gtk.Alignment pill;

        /**
         * @param active initial state
         */
        public KindleSwitch (bool active) {
            base (ButtonStyle.FLAT);
            this.active = active;
            // No window of its own, so taps reach the button, which paints
            // the pill in its place.
            pill = new Gtk.Alignment (0, 0, 0, 0);
            pill.set_size_request (Ui.em * 4 / 3, Ui.em * 4 / 5);
            add (pill);
            clicked.connect (() => {
                this.active = !this.active;
                queue_draw ();
                changed ();
            });
        }

        /**
         * Paints the pill and its knob.
         *
         * @param event the expose event
         * @return false, so other handlers may run
         */
        public override bool expose_event (Gdk.EventExpose event) {
            Gtk.Allocation area;
            pill.get_allocation (out area);
            var cr = Gdk.cairo_create (event.window);
            Gdk.cairo_region (cr, event.region);
            cr.clip ();

            double line = double.max (2.0, area.height / 14.0);
            double height = area.height - line;
            double radius = height / 2;
            double left = area.x + line / 2;
            double top = area.y + line / 2;
            double width = area.width - line;

            // The pill.
            cr.new_sub_path ();
            cr.arc (left + radius, top + radius, radius, Math.PI / 2, 3 * Math.PI / 2);
            cr.arc (left + width - radius, top + radius, radius, -Math.PI / 2, Math.PI / 2);
            cr.close_path ();
            cr.set_source_rgb (active ? 0.1 : 1.0, active ? 0.1 : 1.0, active ? 0.1 : 1.0);
            cr.fill_preserve ();
            cr.set_source_rgb (0.1, 0.1, 0.1);
            cr.set_line_width (line);
            cr.stroke ();

            // The knob: white with a dark ring, inset in the pill.
            double knob_radius = radius - line * 1.5;
            double knob_x = active ? left + width - radius : left + radius;
            cr.arc (knob_x, top + radius, knob_radius, 0, 2 * Math.PI);
            cr.set_source_rgb (1, 1, 1);
            cr.fill_preserve ();
            cr.set_source_rgb (0.1, 0.1, 0.1);
            cr.stroke ();
            return false;
        }
    }
}
