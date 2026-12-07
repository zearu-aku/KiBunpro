/**
 * Shared widget helpers and the e-ink friendly theme.
 *
 * The look is deliberately plain: black text on white, no gradients and
 * no hover effects, because every visual change costs an e-ink refresh.
 */
namespace KiBunpro.Ui {
    /** Width in pixels that wrapping labels use; set by MainWindow. */
    public int content_width = 560;

    /** Base font size in points; set by MainWindow. */
    public int base_font_size = 12;

    /**
     * Widget name of keyboard keys. Keys get no side padding, so that the
     * eleven columns of the kana keyboard fit narrow screens.
     */
    public const string KEY_WIDGET_NAME = "kibunpro-key";

    /**
     * Height in pixels of one line of text at the base font size; set by
     * apply_theme (). All spacing is derived from it, because a point size
     * means very different pixel sizes on a desktop (about 96 dpi) and on
     * a Kindle (about 300 dpi).
     */
    public int em = 16;

    /** Outer padding around views, in pixels; set by apply_theme (). */
    public int padding = 12;

    /**
     * Measures the pixel height of a line of text at a font size.
     *
     * @param font_size font size in points
     * @return the line height in pixels
     */
    private int measure_line_height (int font_size) {
        // A widget's Pango context, not Gdk.pango_context_get (): only the
        // former applies the screen resolution (about 300 dpi on a Kindle).
        var probe = new Gtk.Label (null);
        probe.modify_font (Pango.FontDescription.from_string ("Sans %d".printf (font_size)));
        var layout = probe.create_pango_layout ("Ag漢");
        int width, height;
        layout.get_pixel_size (out width, out height);
        return int.max (height, 8);
    }

    /**
     * Applies the GTK2 rc theme for the whole application.
     *
     * @param font_size base font size in points
     */
    public void apply_theme (int font_size) {
        base_font_size = font_size;
        em = measure_line_height (font_size);
        padding = int.max (em / 4, 6);
        Gtk.rc_parse_string ("""
            style "kibunpro" {
                font_name = "Sans %d"
                bg[NORMAL] = "#FFFFFF"
                bg[PRELIGHT] = "#FFFFFF"
                bg[ACTIVE] = "#CCCCCC"
                bg[SELECTED] = "#000000"
                bg[INSENSITIVE] = "#FFFFFF"
                fg[NORMAL] = "#000000"
                fg[PRELIGHT] = "#000000"
                fg[ACTIVE] = "#000000"
                fg[SELECTED] = "#FFFFFF"
                fg[INSENSITIVE] = "#888888"
                base[NORMAL] = "#FFFFFF"
                base[SELECTED] = "#AAAAAA"
                base[ACTIVE] = "#AAAAAA"
                text[NORMAL] = "#000000"
                text[SELECTED] = "#000000"
                text[ACTIVE] = "#000000"
                base[INSENSITIVE] = "#FFFFFF"
                text[INSENSITIVE] = "#777777"
                GtkButton::inner-border = { 4, 4, 4, 4 }
                GtkWidget::cursor-color = "#000000"
                GtkRange::slider-width = %d
            }
            style "kibunpro-button" {
                GtkButton::inner-border = { %d, %d, %d, %d }
                GtkButton::default-border = { 0, 0, 0, 0 }
                GtkButton::default-outside-border = { 0, 0, 0, 0 }
                GtkButton::child-displacement-x = 0
                GtkButton::child-displacement-y = 0
                GtkWidget::focus-line-width = 0
                GtkWidget::focus-padding = 0
            }
            style "kibunpro-key" {
                GtkButton::inner-border = { 0, 0, %d, %d }
            }
            widget_class "*" style "kibunpro"
            # widget_class, not class: GTK 2 ranks class matches below the
            # widget_class "*" line above, which would win.
            widget_class "*KiBunproKindleButton" style "kibunpro-button"
            widget "*.%s" style "kibunpro-key"
        """.printf (font_size, em / 3, em / 2, em / 2, em / 5, em / 5, em / 12, em / 12, KEY_WIDGET_NAME));
    }

    /**
     * Returns a font description relative to the base size.
     *
     * @param scale factor applied to the base size
     * @param bold whether to use the bold weight
     * @return the font description
     */
    public Pango.FontDescription font (double scale, bool bold = false) {
        var description = Pango.FontDescription.from_string ("Sans");
        description.set_size ((int) (base_font_size * scale * Pango.SCALE));
        if (bold) {
            description.set_weight (Pango.Weight.BOLD);
        }
        return description;
    }

    /**
     * Creates a left-aligned label that wraps at the content width.
     *
     * @param markup initial Pango markup, or "" for none
     * @param scale font size factor
     * @return the label
     */
    public Gtk.Label wrapping_label (string markup = "", double scale = 1.0) {
        var label = new Gtk.Label (null);
        label.set_markup (markup);
        label.set_line_wrap (true);
        label.set_line_wrap_mode (Pango.WrapMode.WORD_CHAR);
        label.set_alignment (0.0f, 0.0f);
        label.set_size_request (content_width, -1);
        label.modify_font (font (scale));
        return label;
    }

    /**
     * Creates a Kindle-style button whose label uses a scaled font.
     *
     * @param text button text (plain, may contain new lines)
     * @param scale font size factor
     * @param style PRIMARY for the main action, SECONDARY otherwise
     * @return the button
     */
    public Gtk.Button button (string text, double scale = 1.0, ButtonStyle style = ButtonStyle.SECONDARY) {
        var label = new Gtk.Label (text);
        label.set_justify (Gtk.Justification.CENTER);
        label.modify_font (font (scale));
        var widget = new KindleButton (style);
        widget.add (label);
        widget.apply_label_colors ();
        return widget;
    }

    /**
     * Makes a button made with button () at least a given width, without
     * ever making it narrower than its text.
     *
     * A size request would not do: it replaces the natural size instead of
     * acting as a minimum, so longer text would be clipped. Instead an
     * invisible strut of the minimum width
     * is put under the label; GTK then uses the wider of the two and adds
     * the button padding on top.
     *
     * @param widget the button, made with button () or split_button ()
     * @param width minimum width of the button in pixels
     */
    public void set_min_width (Gtk.Button widget, int width) {
        var content = widget.get_child ();
        if (content == null) {
            return;
        }
        var strut = new Gtk.Alignment (0, 0, 0, 0);
        strut.set_size_request (int.max (width - em, 0), 0);
        var box = new Gtk.VBox (false, 0);
        widget.remove (content);
        box.pack_start (content, true, true, 0);
        box.pack_start (strut, false, false, 0);
        widget.add (box);
    }

    /**
     * Creates a Kindle-style button with two labels side by side, each
     * centered vertically on its own, so text of different sizes lines up.
     *
     * @param first label on the left
     * @param second label after it
     * @param style PRIMARY for the main action, SECONDARY otherwise
     * @param spread true to push second to the right edge, false to put
     *     it right after first
     * @return the button
     */
    public Gtk.Button split_button (Gtk.Label first, Gtk.Label second, ButtonStyle style, bool spread) {
        first.set_alignment (0.0f, 0.5f);
        second.set_alignment (spread ? 1.0f : 0.0f, 0.5f);
        var row = new Gtk.HBox (false, spread ? em * 2 / 3 : em / 8);
        row.pack_start (first, spread, true, 0);
        row.pack_start (second, false, true, 0);
        var widget = new KindleButton (style);
        widget.add (row);
        widget.apply_label_colors ();
        return widget;
    }

    /**
     * Creates a label with a scaled font, for split_button ().
     *
     * @param text label text
     * @param scale font size factor
     * @return the label
     */
    public Gtk.Label plain_label (string text, double scale = 1.0) {
        var label = new Gtk.Label (text);
        label.modify_font (font (scale));
        return label;
    }

    /**
     * Returns the label of a button made with button ().
     *
     * @param widget the button
     * @return the label, or null
     */
    private Gtk.Label? button_label (Gtk.Button widget) {
        var child = widget.get_child ();
        if (child is Gtk.Box) {
            child = ((Gtk.Box) child).get_children ().nth_data (0);
        }
        return child as Gtk.Label;
    }

    /**
     * Creates a thin horizontal line, like the Kindle's dividers.
     *
     * @param color line color, black by default; the Kindle settings list
     *     uses light gray lines between rows
     * @return the line
     */
    public Gtk.Widget rule (string color = "#000000") {
        var line = new Gtk.EventBox ();
        Gdk.Color parsed;
        Gdk.Color.parse (color, out parsed);
        line.modify_bg (Gtk.StateType.NORMAL, parsed);
        line.set_size_request (-1, 1);
        return line;
    }

    /**
     * Changes the text of a button made with button ().
     *
     * @param widget the button
     * @param text new text
     */
    public void set_button_text (Gtk.Button widget, string text) {
        var label = button_label (widget);
        if (label != null) {
            label.set_text (text);
        }
    }

    /**
     * Changes the text of a button made with button (), using Pango markup.
     *
     * @param widget the button
     * @param markup new text as valid Pango markup
     */
    public void set_button_markup (Gtk.Button widget, string markup) {
        var label = button_label (widget);
        if (label != null) {
            label.set_markup (markup);
        }
    }

    /**
     * Builds the bar at the top of a view: left widget, title, right widget.
     *
     * Both sides get the same width, so the title is centered on the
     * screen even when the side widgets differ in size.
     *
     * @param left widget on the left, or null
     * @param title text in the middle, "" for none
     * @param right widget on the right, or null
     * @return the bar
     */
    public Gtk.Widget top_bar (Gtk.Widget? left, string title, Gtk.Widget? right) {
        var bar = new Gtk.HBox (false, padding);
        var sides = new Gtk.SizeGroup (Gtk.SizeGroupMode.HORIZONTAL);
        var left_side = new Gtk.Alignment (0.0f, 0.5f, 0, 0);
        var right_side = new Gtk.Alignment (1.0f, 0.5f, 0, 0);
        if (left != null) {
            left_side.add (left);
        }
        if (right != null) {
            right_side.add (right);
        }
        sides.add_widget (left_side);
        sides.add_widget (right_side);

        var title_label = new Gtk.Label (title);
        title_label.modify_font (font (1.2, true));
        bar.pack_start (left_side, false, false, 0);
        bar.pack_start (title_label, true, true, 0);
        bar.pack_start (right_side, false, false, 0);
        var box = new Gtk.VBox (false, 4);
        box.pack_start (bar, false, false, 0);
        box.pack_start (rule (), false, false, 0);
        return box;
    }

    /**
     * Lets the user scroll a scroll area by dragging its content with a
     * finger, as on a phone. GTK 2 only scrolls with the scroll bar.
     *
     * Taps still reach the content (for example to show a reading); only
     * movement beyond a few pixels scrolls.
     *
     * @param viewport the viewport inside the scroll area
     * @param adjustment the scroll area's vertical adjustment
     */
    public void enable_drag_scroll (Gtk.Viewport viewport, Gtk.Adjustment adjustment) {
        double start_y = 0;
        double start_value = 0;
        bool pressed = false;
        viewport.add_events (Gdk.EventMask.BUTTON_PRESS_MASK | Gdk.EventMask.BUTTON_RELEASE_MASK
            | Gdk.EventMask.BUTTON1_MOTION_MASK);
        viewport.button_press_event.connect ((event) => {
            pressed = true;
            start_y = event.y_root;
            start_value = adjustment.value;
            return false;
        });
        viewport.button_release_event.connect ((event) => {
            pressed = false;
            return false;
        });
        viewport.motion_notify_event.connect ((event) => {
            if (!pressed) {
                return false;
            }
            double moved = event.y_root - start_y;
            if (moved.abs () < em / 4) {
                return false;
            }
            double highest = adjustment.upper - adjustment.page_size;
            adjustment.set_value ((start_value - moved).clamp (adjustment.lower, double.max (highest, 0)));
            return true;
        });
    }
}
