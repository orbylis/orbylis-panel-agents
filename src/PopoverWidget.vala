/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop Project
 */

public class Agents.PopoverWidget : Gtk.Box {
    public signal void close_requested ();

    private Gtk.Box agents_box;
    private Gtk.Box sessions_box;
    private Gtk.Box sessions_section;
    private Gtk.Box model_section;
    private Gtk.DropDown model_dropdown;
    // What the drop-down was last filled from
    private string shown_models = "";
    private unowned Sessions sessions;
    private unowned Catalog catalog;
    private HashTable<string, Gtk.CheckButton> choices = new HashTable<string, Gtk.CheckButton> (str_hash, str_equal);
    private bool updating = false;
    // What the rows were last built from: unchanged rows are left alone
    private string shown_agents = "";
    private HashTable<string, AgentRow> rows = new HashTable<string, AgentRow> (str_hash, str_equal);
    private HashTable<string, Gtk.Widget> session_rows = new HashTable<string, Gtk.Widget> (str_hash, str_equal);

    class construct {
        // The toolkit draws a stub of the bar even for nothing used, which reads as something used
        var provider = new Gtk.CssProvider ();
        provider.load_from_string ("progressbar.agents-unused progress { opacity: 0; }");
        Gtk.StyleContext.add_provider_for_display (Gdk.Display.get_default (), provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
    }

    construct {
        sessions = Sessions.get_default ();
        catalog = Catalog.get_default ();

        // The header label brings its own side padding in a popover
        var heading = new Granite.HeaderLabel (_("Default agent"));

        agents_box = new Gtk.Box (VERTICAL, 9) {
            margin_start = 12,
            margin_end = 12,
            margin_bottom = 6
        };
        var scrolled = new Gtk.ScrolledWindow () {
            hscrollbar_policy = NEVER,
            propagate_natural_height = true,
            max_content_height = 520,
            child = agents_box
        };

        model_dropdown = new Gtk.DropDown (null, null) {
            hexpand = true,
            factory = model_labels (20),
            list_factory = model_labels (-1),
            header_factory = model_headers ()
        };
        model_dropdown.update_property (Gtk.AccessibleProperty.LABEL, _("Model"), -1);
        model_dropdown.notify["selected"].connect (on_model_chosen);
        // It sits in the default agent's own block, under its name and limits
        model_section = new Gtk.Box (HORIZONTAL, 9) {
            visible = false
        };
        model_section.append (new Gtk.Label (_("Model")));
        model_section.append (model_dropdown);

        sessions_box = new Gtk.Box (VERTICAL, 12) {
            margin_start = 12,
            margin_end = 12
        };
        sessions_section = new Gtk.Box (VERTICAL, 9);
        sessions_section.append (new Gtk.Separator (HORIZONTAL));
        sessions_section.append (sessions_box);

        var settings_button = new Wingpanel.PopoverMenuItem () {
            text = _("Agent Settings…")
        };
        settings_button.clicked.connect (() => {
            try {
                AppInfo.launch_default_for_uri ("settings://system/ai", null);
            } catch (Error e) {
                warning ("Could not open the AI settings: %s", e.message);
            }
            close_requested ();
        });

        orientation = VERTICAL;
        spacing = 9;
        margin_top = 6;
        width_request = 320;
        append (heading);
        append (scrolled);
        append (sessions_section);
        // The separator and the menu item as other indicators place them
        var last = new Gtk.Box (VERTICAL, 3);
        last.append (new Gtk.Separator (HORIZONTAL));
        last.append (settings_button);
        append (last);

        sessions.changed.connect (update_sessions);
        catalog.changed.connect (update_agents);
        catalog.default_changed.connect (update_choice);
        catalog.default_changed.connect (update_models);
        catalog.models_changed.connect (update_models);
        map.connect (on_map);
    }

    private void on_map () {
        update_agents ();
        update_models ();
        catalog.refresh_models.begin ();
        update_sessions ();
    }

    // Also while closed: the popover has to open at the height it keeps
    private void update_models () {
        var content = new StringBuilder ();
        foreach (var model in catalog.models) content.append_printf ("%s\n%s\n%s\n", model.id, model.label, model.group);
        updating = true;
        if (content.str != shown_models) {
            shown_models = content.str;
            var groups = new GLib.ListStore (typeof (GLib.ListStore));
            GLib.ListStore? group = null;
            for (var i = 0; i < catalog.models.length; i++) {
                if (group == null || catalog.models[i].group != catalog.models[i - 1].group) {
                    group = new GLib.ListStore (typeof (ModelOption));
                    groups.append (group);
                }
                group.append (catalog.models[i]);
            }
            // A flattened list of lists, so the drop-down can head each group
            model_dropdown.model = new Gtk.FlattenListModel (groups);
        }
        for (var i = 0; i < catalog.models.length; i++) {
            if (catalog.models[i].id == catalog.chosen_model) model_dropdown.selected = i;
        }
        updating = false;
        // The row stays while another agent's models are on the way, so that the popover keeps its height
        model_dropdown.sensitive = catalog.models_of == catalog.default_agent;
        model_section.visible = catalog.models.length > 0;
        place_model (rows[catalog.default_agent]);
    }

    private void on_model_chosen () {
        if (updating || model_dropdown.selected >= catalog.models.length) return;
        catalog.choose_model (catalog.models[model_dropdown.selected].id);
    }

    private static Gtk.ListItemFactory model_labels (int chars) {
        var factory = new Gtk.SignalListItemFactory ();
        factory.setup.connect ((item) => {
            var label = new Gtk.Label (null) { halign = START, xalign = 0 };
            if (chars > 0) {
                label.ellipsize = Pango.EllipsizeMode.END;
                label.max_width_chars = chars;
            }
            ((Gtk.ListItem) item).child = label;
        });
        factory.bind.connect ((item) => {
            var row = (Gtk.ListItem) item;
            ((Gtk.Label) row.child).label = ((ModelOption) row.item).label;
        });
        return factory;
    }

    private static Gtk.ListItemFactory model_headers () {
        var factory = new Gtk.SignalListItemFactory ();
        factory.setup.connect ((item) => {
            var label = new Gtk.Label (null) { halign = START, xalign = 0 };
            label.add_css_class (Granite.CssClass.SMALL);
            label.add_css_class (Granite.CssClass.DIM);
            ((Gtk.ListHeader) item).child = label;
        });
        factory.bind.connect ((item) => {
            var header = (Gtk.ListHeader) item;
            var label = (Gtk.Label) header.child;
            switch (((ModelOption) header.item).group) {
                case "cloud": label.label = _("Online"); break;
                case "older": label.label = _("Earlier Versions"); break;
                case "local": label.label = _("On This Computer"); break;
                default: label.label = ""; break;
            }
            label.visible = label.label != "";
        });
        return factory;
    }

    private static void clear (Gtk.Box box) {
        for (var child = box.get_first_child (); child != null; child = box.get_first_child ()) {
            box.remove (child);
        }
    }

    // Only while shown, here and below: a closed popover is brought up to date when it opens
    private void update_agents () {
        if (!get_mapped ()) return;

        string[] ids = {};
        for (int i = 0; i < catalog.installed.length; i++) ids += catalog.installed[i].id;
        var installed = string.joinv ("\n", ids);
        // Rows are only made anew when another set of agents is installed
        if (installed != shown_agents) {
            shown_agents = installed;
            add_agents ();
        }

        for (int i = 0; i < catalog.installed.length; i++) {
            show_agent (catalog.installed[i], rows[catalog.installed[i].id]);
        }
        update_choice ();
    }

    private void add_agents () {
        place_model (null);
        clear (agents_box);
        choices.remove_all ();
        rows.remove_all ();
        Gtk.CheckButton? group = null;
        for (int i = 0; i < catalog.installed.length; i++) {
            var agent = catalog.installed[i];
            var row = new AgentRow (agent);
            if (group == null) {
                group = row.choice;
            } else {
                row.choice.group = group;
            }
            choices.insert (agent.id, row.choice);
            rows.insert (agent.id, row);
            row.choice.toggled.connect (on_toggled);
            if (i > 0) agents_box.append (new Gtk.Separator (HORIZONTAL));
            agents_box.append (row);
        }
        // A button alone in its group is a check box; a second, hidden one makes it a radio button
        if (catalog.installed.length == 1) {
            var other = new Gtk.CheckButton () { group = group, visible = false };
            agents_box.append (other);
        }
    }

    private void on_toggled (Gtk.CheckButton choice) {
        if (updating || !choice.active) return;
        foreach (unowned var id in choices.get_keys ()) {
            if (choices[id] == choice) {
                catalog.default_agent = id;
                return;
            }
        }
    }

    // The default may not be installed, and then none of them is chosen
    private void update_choice () {
        if (!get_mapped ()) return;
        updating = true;
        var chosen = catalog.default_agent;
        foreach (unowned var id in choices.get_keys ()) choices[id].active = id == chosen;
        updating = false;
        place_model (rows[chosen]);
    }

    private void place_model (AgentRow? row) {
        var held_by = (Gtk.Grid?) model_section.parent;
        if (held_by == row) return;
        if (held_by != null) held_by.remove (model_section);
        if (row != null) row.attach (model_section, 2, 2);
    }

    // The choice, the icon and the name share a line, so they are centred on each other; the limits go under the name
    private class AgentRow : Gtk.Grid {
        public Gtk.CheckButton choice;
        public Gtk.Box title;
        public Gtk.Box details;
        // What title and details were last filled from
        public string shown = "";

        public AgentRow (Agent agent) {
            column_spacing = 9;
            row_spacing = 6;
            choice = new Gtk.CheckButton () {
                valign = CENTER
            };
            choice.update_property (Gtk.AccessibleProperty.LABEL, agent.name, -1);
            var icon = new Gtk.Image.from_icon_name ("orbylis-agent-" + agent.id) {
                pixel_size = 32
            };
            title = new Gtk.Box (HORIZONTAL, 6) {
                hexpand = true
            };
            details = new Gtk.Box (VERTICAL, 9);
            attach (choice, 0, 0);
            attach (icon, 1, 0);
            attach (title, 2, 0);
            attach (details, 2, 1);
            choose_on_click (icon, choice);
            choose_on_click (title, choice);
        }

        // The icon and name choose the agent too, not only the small button. Static, so that the handler holds the
        // button alone and not the row the target is in
        private static void choose_on_click (Gtk.Widget target, Gtk.CheckButton choice) {
            var click = new Gtk.GestureClick ();
            click.released.connect (() => choice.active = true);
            target.add_controller (click);
        }
    }

    // Everything of an agent that the row says, as it says it
    private static string content_of (Agent agent) {
        var content = new StringBuilder ();
        content.append_printf ("%s\n%s\n%s", agent.plan, agent.status, agent.stale ? age_text (agent.fetched_at) : "");
        for (int i = 0; i < agent.limits.length; i++) {
            var limit = agent.limits[i];
            content.append_printf ("\n%s\n%f\n%s", window_text (limit), limit.percent,
                                   limit.resets_at > 0 ? reset_text (limit.resets_at) : "");
        }
        return content.str;
    }

    private void show_agent (Agent agent, AgentRow row) {
        var content = content_of (agent);
        if (content == row.shown) return;
        row.shown = content;
        clear (row.title);
        clear (row.details);

        var name = new Gtk.Label (Markup.printf_escaped ("<b>%s</b>", agent.name)) {
            use_markup = true,
            halign = START,
            hexpand = true,
            xalign = 0
        };
        row.title.append (name);
        if (agent.plan != "") {
            var plan = small (agent.plan);
            plan.wrap = false;
            row.title.append (plan);
        }

        for (int i = 0; i < agent.limits.length; i++) {
            row.details.append (build_limit (agent.limits[i]));
        }
        var none = agent.limits.length == 0;
        row.title.orientation = none ? Gtk.Orientation.VERTICAL : Gtk.Orientation.HORIZONTAL;
        row.title.spacing = none ? 0 : 6;
        row.title.valign = none ? Gtk.Align.CENTER : Gtk.Align.FILL;
        if (none) {
            row.title.append (small (status_text (agent.status)));
        } else if (agent.stale) {
            row.details.append (small (age_text (agent.fetched_at)));
        }
        row.details.visible = row.details.get_first_child () != null;
    }

    private static Gtk.Widget build_limit (Limit limit) {
        var used = small (_("%s · %d%%").printf (window_text (limit), (int) Math.round (limit.percent * 100)));
        used.hexpand = true;
        var top = new Gtk.Box (HORIZONTAL, 6);
        top.append (used);
        if (limit.resets_at > 0) top.append (small (reset_text (limit.resets_at)));

        var bar = new Gtk.ProgressBar () {
            fraction = limit.percent
        };
        if (Math.round (limit.percent * 100) == 0) bar.add_css_class ("agents-unused");
        if (limit.percent >= Limit.NEARLY_USED) {
            used.remove_css_class (Granite.CssClass.DIM);
            used.add_css_class (Granite.CssClass.WARNING);
            bar.add_css_class (Granite.CssClass.WARNING);
        }

        var box = new Gtk.Box (VERTICAL, 3);
        box.append (top);
        box.append (bar);
        return box;
    }

    private static Gtk.Label small (string content) {
        var label = new Gtk.Label (content) {
            halign = START,
            xalign = 0,
            wrap = true,
            max_width_chars = 30
        };
        label.add_css_class (Granite.CssClass.SMALL);
        label.add_css_class (Granite.CssClass.DIM);
        return label;
    }

    private static string window_text (Limit limit) {
        string span;
        switch (limit.window) {
            case "5h": span = _("5 hours"); break;
            case "week": span = _("Week"); break;
            case "month": span = _("Month"); break;
            default:
                var hours = limit.minutes / 60;
                span = hours > 0 ? ngettext ("%d hour", "%d hours", hours).printf (hours) : _("Limit");
                break;
        }
        return limit.name == "" ? span : _("%s, %s").printf (limit.name, span);
    }

    private static string reset_text (int64 resets_at) {
        var left = resets_at - new DateTime.now_utc ().to_unix ();
        var minutes = (int) (int64.max (left, 0) / 60);
        if (minutes < 60) return _("resets in %d min").printf (minutes);
        if (minutes < 24 * 60) return _("resets in %d h %d min").printf (minutes / 60, minutes % 60);
        var when = new DateTime.from_unix_local (resets_at);
        // A weekday says enough within the week; further off, the date
        return _("resets %s").printf (when.format (minutes < 7 * 24 * 60 ? "%a" : "%-e %b"));
    }

    private static string age_text (int64 fetched_at) {
        var minutes = (int) (int64.max (new DateTime.now_utc ().to_unix () - fetched_at, 0) / 60);
        if (minutes < 60) return _("Updated %d min ago").printf (minutes);
        var hours = minutes / 60;
        return ngettext ("Updated %d hour ago", "Updated %d hours ago", hours).printf (hours);
    }

    private static string status_text (string status) {
        switch (status) {
            case "": return _("Checking usage…");
            case "signed-out": return _("Sign in to see usage limits");
            case "unsupported": return _("No usage limits to show");
            case "paused": return _("Limits are read again after it next runs");
            default: return _("Couldn’t read usage limits");
        }
    }

    private void update_sessions () {
        if (!get_mapped ()) return;

        var wanted = new GenericSet<string> (str_hash, str_equal);
        Gtk.Widget? previous = null;
        for (int i = 0; i < sessions.list.length; i++) {
            var s = sessions.list[i];
            var key = "%d\n%s\n%s\n%s\n%s".printf (s.pid, s.name, s.cwd, s.unattended.to_string (), s.snapshot);
            wanted.add (key);
            var row = session_rows[key];
            if (row == null) {
                row = build_session (s);
                session_rows[key] = row;
                sessions_box.insert_child_after (row, previous);
            } else {
                sessions_box.reorder_child_after (row, previous);
            }
            previous = row;
        }
        foreach (var key in session_rows.get_keys_as_array ()) {
            if (!wanted.contains (key)) {
                sessions_box.remove (session_rows[key]);
                session_rows.remove (key);
            }
        }
        sessions_section.visible = sessions.list.length > 0;
    }

    private static Gtk.Widget build_session (Session s) {
        var name = new Gtk.Label (Markup.printf_escaped ("<b>%s</b>", s.name)) {
            use_markup = true,
            halign = START,
            xalign = 0
        };

        var detail = new Gtk.Label (Path.get_basename (s.cwd)) {
            halign = START,
            xalign = 0,
            ellipsize = MIDDLE,
            max_width_chars = 28,
            tooltip_text = s.cwd
        };
        detail.add_css_class (Granite.CssClass.DIM);

        var text = new Gtk.Box (VERTICAL, 2) {
            hexpand = true
        };
        text.append (name);
        text.append (detail);
        if (s.unattended) {
            var auto_label = new Gtk.Label (s.snapshot != "" ? _("Runs without asking. Snapshot taken first.") : _("Runs without asking. No snapshot.")) {
                halign = START,
                xalign = 0,
                wrap = true,
                max_width_chars = 28
            };
            auto_label.add_css_class (s.snapshot != "" ? Granite.CssClass.WARNING : Granite.CssClass.ERROR);
            text.append (auto_label);
        }

        var stop = new Gtk.Button.with_label (_("Stop")) {
            valign = CENTER
        };
        stop.add_css_class (Granite.CssClass.DESTRUCTIVE);
        stop.clicked.connect (() => Sessions.stop (s));

        var row = new Gtk.Box (HORIZONTAL, 12);
        row.append (text);
        row.append (stop);
        return row;
    }
}
