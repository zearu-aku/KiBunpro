namespace KiBunpro {
    /** Look of a KindleButton, after the Kindle system UI. */
    public enum ButtonStyle {
        /** Black with white text, for the main action ("Yes"). */
        PRIMARY,
        /** White with a dark outline ("No"). */
        SECONDARY,
        /** Text only, for keyboard keys. */
        FLAT
    }

    /**
     * Button drawn like the buttons of the Kindle system UI.
     *
     * The GTK theme is bypassed: the button paints its own slightly rounded
     * rectangle with cairo. A pressed button turns gray, and a disabled
     * one is light gray without an outline, as on the Kindle.
     */
    public class KindleButton : Gtk.Button {
        /** Corner radius in pixels. */
        private const double RADIUS = 4.0;
        /** Outline width of SECONDARY buttons, in pixels. */
        private const double OUTLINE = 2.0;

        /** How the button is drawn. */
        public ButtonStyle style_kind;

        /**
         * @param style_kind how the button is drawn
         */
        public KindleButton (ButtonStyle style_kind) {
            this.style_kind = style_kind;
            set_focus_on_click (false);
            // Focus would steal the cursor from the text field; on a touch
            // screen it has no use.
            set_can_focus (false);
        }

        /**
         * Sets the colors of the labels for the button style. Call after
         * the content has been added.
         */
        public void apply_label_colors () {
            var content = get_child ();
            if (content != null) {
                color_labels (content);
            }
        }

        /**
         * Colors a label, or every label inside a container.
         *
         * @param widget a label or a container of labels
         */
        private void color_labels (Gtk.Widget widget) {
            if (widget is Gtk.Container) {
                foreach (Gtk.Widget child in ((Gtk.Container) widget).get_children ()) {
                    color_labels (child);
                }
                return;
            }
            Gdk.Color text;
            Gdk.Color.parse (style_kind == ButtonStyle.PRIMARY ? "#FFFFFF" : "#000000", out text);
            Gdk.Color disabled;
            Gdk.Color.parse ("#777777", out disabled);
            widget.modify_fg (Gtk.StateType.NORMAL, text);
            widget.modify_fg (Gtk.StateType.PRELIGHT, text);
            widget.modify_fg (Gtk.StateType.ACTIVE, text);
            widget.modify_fg (Gtk.StateType.INSENSITIVE, disabled);
        }

        /**
         * Paints the button, then its label.
         *
         * @param event the expose event
         * @return false, so other handlers may run
         */
        public override bool expose_event (Gdk.EventExpose event) {
            if (!is_drawable ()) {
                return false;
            }
            Gtk.Allocation area;
            get_allocation (out area);
            var cr = Gdk.cairo_create (event.window);
            Gdk.cairo_region (cr, event.region);
            cr.clip ();

            bool pressed = get_state () == Gtk.StateType.ACTIVE;
            double x = area.x + OUTLINE / 2;
            double y = area.y + OUTLINE / 2;
            double width = area.width - OUTLINE;
            double height = area.height - OUTLINE;

            if (!is_sensitive ()) {
                if (style_kind != ButtonStyle.FLAT) {
                    rounded_rectangle (cr, x, y, width, height);
                    set_gray (cr, 0.87);
                    cr.fill ();
                }
            } else if (style_kind == ButtonStyle.PRIMARY) {
                rounded_rectangle (cr, x, y, width, height);
                set_gray (cr, pressed ? 0.4 : 0.0);
                cr.fill ();
            } else {
                if (pressed) {
                    rounded_rectangle (cr, x, y, width, height);
                    set_gray (cr, 0.8);
                    cr.fill ();
                }
                if (style_kind == ButtonStyle.SECONDARY) {
                    rounded_rectangle (cr, x, y, width, height);
                    set_gray (cr, 0.15);
                    cr.set_line_width (OUTLINE);
                    cr.stroke ();
                }
            }

            var child = get_child ();
            if (child != null) {
                propagate_expose (child, event);
            }
            return false;
        }

        /**
         * Adds a rounded rectangle to the cairo path.
         *
         * @param cr cairo context
         * @param x left edge
         * @param y top edge
         * @param width rectangle width
         * @param height rectangle height
         */
        private static void rounded_rectangle (Cairo.Context cr, double x, double y, double width, double height) {
            double r = double.min (RADIUS, double.min (width, height) / 2);
            cr.new_sub_path ();
            cr.arc (x + width - r, y + r, r, -Math.PI / 2, 0);
            cr.arc (x + width - r, y + height - r, r, 0, Math.PI / 2);
            cr.arc (x + r, y + height - r, r, Math.PI / 2, Math.PI);
            cr.arc (x + r, y + r, r, Math.PI, 3 * Math.PI / 2);
            cr.close_path ();
        }

        /**
         * Sets a gray cairo source.
         *
         * @param cr cairo context
         * @param level 0 for black, 1 for white
         */
        private static void set_gray (Cairo.Context cr, double level) {
            cr.set_source_rgb (level, level, level);
        }
    }
}
