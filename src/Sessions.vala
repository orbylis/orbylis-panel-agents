/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop Project
 */

public class Agents.Session : Object {
    public string name;
    public int pid;
    public bool unattended;
    public string snapshot;
    public string cwd;
}

/**
 * The coding agent sessions that orbylis-agent has recorded in $XDG_RUNTIME_DIR/orbylis-agent. A record whose process is
 * gone (the launcher was killed before it could clean up) is ignored and removed.
 */
public class Agents.Sessions : Object {
    public GenericArray<Session> list { get; private set; default = new GenericArray<Session> (); }
    public signal void changed ();

    private static Sessions? instance = null;
    private FileMonitor? monitor = null;
    private string directory;
    private bool reading = false;
    private bool read_again = false;

    public static unowned Sessions get_default () {
        if (instance == null) {
            instance = new Sessions ();
        }
        return instance;
    }

    private Sessions () {
        directory = Path.build_filename (Environment.get_variable ("XDG_RUNTIME_DIR") ?? Environment.get_tmp_dir (), "orbylis-agent");
        DirUtils.create_with_parents (directory, 0700);
        try {
            monitor = File.new_for_path (directory).monitor_directory (FileMonitorFlags.NONE);
            monitor.changed.connect (() => reload ());
        } catch (Error e) {
            warning ("Could not watch %s: %s", directory, e.message);
        }
        reload ();
    }

    // Reads the records again in the background; `changed` follows. Calls made while one read is on its way are
    // answered by one more.
    public void reload () {
        if (reading) {
            read_again = true;
            return;
        }

        reading = true;
        read_all.begin ();
    }

    private async void read_all () {
        do {
            read_again = false;
            var found = new GenericArray<Session> ();
            try {
                var entries = yield File.new_for_path (directory).enumerate_children_async (
                    FileAttribute.STANDARD_NAME, FileQueryInfoFlags.NONE);
                while (true) {
                    var batch = yield entries.next_files_async (32);
                    if (batch == null) break;
                    foreach (var info in batch) {
                        if (!info.get_name ().has_suffix (".json")) continue;
                        var file = File.new_for_path (Path.build_filename (directory, info.get_name ()));
                        var session = yield read (file);
                        if (session == null) continue;
                        if (Posix.kill ((Posix.pid_t) session.pid, 0) != 0 && Posix.errno == Posix.ESRCH) {
                            file.delete_async.begin ();
                            continue;
                        }
                        found.add (session);
                    }
                }
            } catch (Error e) {
                debug ("No sessions: %s", e.message);
            }
            found.sort ((a, b) => a.pid - b.pid);
            list = found;
            changed ();
        } while (read_again);
        reading = false;
    }

    private static async Session? read (File file) {
        try {
            uint8[] contents;
            yield file.load_contents_async (null, out contents, null);
            var parser = new Json.Parser ();
            parser.load_from_data ((string) contents);
            var o = parser.get_root ().get_object ();
            var s = new Session ();
            s.name = o.get_string_member ("name");
            s.pid = (int) o.get_int_member ("pid");
            s.unattended = o.get_boolean_member ("auto");
            s.snapshot = o.get_string_member ("snapshot");
            s.cwd = o.get_string_member ("cwd");
            return s;
        } catch (Error e) {
            return null;
        }
    }

    // Asks the session to end. The launcher passes the signal on by waiting for the agent, which gets it too.
    public static void stop (Session s) {
        Posix.kill ((Posix.pid_t) s.pid, Posix.Signal.TERM);
    }
}
