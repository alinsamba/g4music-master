using Gtk;
using Adw;

namespace G4 {

    [GtkTemplate (ui = "/com/github/neithern/g4music/gtk/lyrics-view.ui")]
    public class LyricsView : Gtk.Box {
        [GtkChild]
        private unowned Gtk.ScrolledWindow scrolled_window;
        [GtkChild]
        private unowned Gtk.ListBox lyrics_list_box;

        private Application _app;
        private GenericArray<LyricLine?> _sync_lyrics = new GenericArray<LyricLine?> ();
        private int last_highlighted_index = -1;

        private Gtk.ListBoxRow top_spacer = new Gtk.ListBoxRow ();
        private Gtk.ListBoxRow bottom_spacer = new Gtk.ListBoxRow ();

        private Adw.TimedAnimation? _scroll_animation = null;
        private bool _animating_scroll = false;
        private int64 _last_user_scroll_time = 0;
        private bool _loading_track = false;

        public LyricsView (Application app) {
            Object ();
            _app = app;

            lyrics_list_box.row_activated.connect ((row) => {
                var index = row.get_index ();
                if (index > 0 && index <= _sync_lyrics.length) {
                    var lyric_idx = index - 1;
                    var line = _sync_lyrics.get (lyric_idx);
                    if (line != null) {
                        var l = (!)line;
                        if (l.time_ms != ~0ULL) {
                            _app.player.seek (GstPlayer.from_second (l.time_ms / 1000.0));
                            update_playback_position (l.time_ms);
                        }
                    }
                }
            });

            _app.player.position_updated.connect ((pos) => {
                var pos_ms = (uint64) (pos / 1000000);
                update_playback_position (pos_ms);
            });

            _app.music_changed.connect ((music) => {
                load_track_lyrics (music, false);
            });

            _app.music_cover_parsed.connect ((music, cover, uri) => {
                var current = _app.current_music;
                if (current != null) {
                    unowned var c = (!)current;
                    if (c.uri == music.uri) {
                        load_track_lyrics (c, true);
                    }
                }
            });

            top_spacer.set_selectable (false);
            top_spacer.set_focusable (false);
            top_spacer.set_activatable (false);
            top_spacer.set_child (new Gtk.Box (Gtk.Orientation.VERTICAL, 0));

            bottom_spacer.set_selectable (false);
            bottom_spacer.set_focusable (false);
            bottom_spacer.set_activatable (false);
            bottom_spacer.set_child (new Gtk.Box (Gtk.Orientation.VERTICAL, 0));

            var adj = scrolled_window.get_vadjustment ();
            adj.value_changed.connect (() => {
                if (!_animating_scroll && !_loading_track) {
                    _last_user_scroll_time = GLib.get_monotonic_time ();
                }
            });

            if (_app.current_music != null) {
                load_track_lyrics (_app.current_music);
            }
        }

        public override void size_allocate (int width, int height, int baseline) {
            base.size_allocate (width, height, baseline);
            var spacer_height = int.max (0, height / 2 - 24);
            var top_child = top_spacer.get_child ();
            if (top_child != null) {
                ((!)top_child).set_size_request (-1, spacer_height);
            }
            var bottom_child = bottom_spacer.get_child ();
            if (bottom_child != null) {
                ((!)bottom_child).set_size_request (-1, spacer_height);
            }
        }

        public void load_track_lyrics (Music? music, bool use_player_tags = false) {
            GLib.message ("[LyricsView] load_track_lyrics called for: %s, use_player_tags: %s", 
                music != null ? ((!)music).title : "null", use_player_tags.to_string ());

            _loading_track = true;
            _last_user_scroll_time = 0;

            // Reset scroll position to top
            scrolled_window.get_vadjustment ().set_value (0);

            Gtk.Widget? child;
            while ((child = lyrics_list_box.get_first_child ()) != null) {
                lyrics_list_box.remove ((!)child);
            }
            _sync_lyrics = new GenericArray<LyricLine?> ();
            last_highlighted_index = -1;

            if (music == null) {
                var empty_label = new Gtk.Label (_("No synchronized lyrics found."));
                empty_label.add_css_class ("dim-label");
                lyrics_list_box.append (empty_label);
                _loading_track = false;
                return;
            }

            var m = (!)music;
            string? raw_lyrics = null;

            if (use_player_tags) {
                var tags = _app.player.tag_list;
                if (tags != null) {
                    unowned var t = (!)tags;
                    GLib.message ("[LyricsView] player tags found, count: %d", t.n_tags ());
                    for (int i = 0; i < t.n_tags (); i++) {
                        GLib.message ("   tag: %s", t.nth_tag_name (i));
                    }
                    if (t.get_string (Gst.Tags.LYRICS, out raw_lyrics) ||
                        t.get_string ("synchronized-lyrics", out raw_lyrics) ||
                        t.get_string ("unsynced-lyrics", out raw_lyrics)) {
                        GLib.message ("[LyricsView] found lyrics in player tags, len: %d", raw_lyrics != null ? ((!)raw_lyrics).length : 0);
                    }

                    if (raw_lyrics == null || ((!)raw_lyrics).length == 0) {
                        var size = t.get_tag_size ("private-id3v2-frame");
                        for (uint i = 0; i < size; i++) {
                            Gst.Sample? sample = null;
                            if (t.get_sample_index ("private-id3v2-frame", i, out sample) && sample != null) {
                                var buf = ((!)sample).get_buffer ();
                                if (buf != null) {
                                    var map_info = Gst.MapInfo ();
                                    if (((!)buf).map (out map_info, Gst.MapFlags.READ)) {
                                        var parsed = LyricParser.parse_uslt_frame (map_info.data);
                                        if (parsed != null && ((!)parsed).length > 0) {
                                            raw_lyrics = parsed;
                                            GLib.message ("[LyricsView] extracted USLT lyrics from player private tags, len: %d", ((!)raw_lyrics).length);
                                            ((!)buf).unmap (map_info);
                                            break;
                                        }
                                        ((!)buf).unmap (map_info);
                                    }
                                }
                            }
                        }
                    }
                }
            }

            if (raw_lyrics == null || ((!)raw_lyrics).length == 0) {
                try {
                    var file = File.new_for_uri (m.uri);
                    var t = parse_gst_tags (file);
                    if (t != null) {
                        unowned var tag_lst = (!)t;
                        GLib.message ("[LyricsView] static parse tags found, count: %d", tag_lst.n_tags ());
                        for (int i = 0; i < tag_lst.n_tags (); i++) {
                            GLib.message ("   tag: %s", tag_lst.nth_tag_name (i));
                        }
                        if (tag_lst.get_string (Gst.Tags.LYRICS, out raw_lyrics) ||
                            tag_lst.get_string ("synchronized-lyrics", out raw_lyrics) ||
                            tag_lst.get_string ("unsynced-lyrics", out raw_lyrics)) {
                            GLib.message ("[LyricsView] found lyrics in static parse, len: %d", raw_lyrics != null ? ((!)raw_lyrics).length : 0);
                        }

                        if (raw_lyrics == null || ((!)raw_lyrics).length == 0) {
                            var size = tag_lst.get_tag_size ("private-id3v2-frame");
                            for (uint i = 0; i < size; i++) {
                                Gst.Sample? sample = null;
                                if (tag_lst.get_sample_index ("private-id3v2-frame", i, out sample) && sample != null) {
                                    var buf = ((!)sample).get_buffer ();
                                    if (buf != null) {
                                        var map_info = Gst.MapInfo ();
                                        if (((!)buf).map (out map_info, Gst.MapFlags.READ)) {
                                            var parsed = LyricParser.parse_uslt_frame (map_info.data);
                                            if (parsed != null && ((!)parsed).length > 0) {
                                                raw_lyrics = parsed;
                                                GLib.message ("[LyricsView] extracted USLT lyrics from static private tags, len: %d", ((!)raw_lyrics).length);
                                                ((!)buf).unmap (map_info);
                                                break;
                                            }
                                            ((!)buf).unmap (map_info);
                                        }
                                    }
                                }
                            }
                        }
                    }
                } catch (Error e) {
                    GLib.message ("[LyricsView] static parse failed: %s", e.message);
                }
            }

            if (raw_lyrics == null || ((!)raw_lyrics).strip ().length == 0) {
                var empty_label = new Gtk.Label (_("No synchronized lyrics found."));
                empty_label.add_css_class ("dim-label");
                lyrics_list_box.append (empty_label);
                _loading_track = false;
                return;
            }

            _sync_lyrics = LyricParser.parse_lyrics ((!)raw_lyrics);
            if (_sync_lyrics.length == 0) {
                var empty_label = new Gtk.Label (_("No synchronized lyrics found."));
                empty_label.add_css_class ("dim-label");
                lyrics_list_box.append (empty_label);
                _loading_track = false;
                return;
            }

            lyrics_list_box.append (top_spacer);

            for (int i = 0; i < _sync_lyrics.length; i++) {
                var line = _sync_lyrics.get (i);
                if (line == null) continue;
                var l = (!)line;
                var text = l.text;

                var label = new Gtk.Label (text);
                label.set_wrap (true);
                label.set_justify (Gtk.Justification.CENTER);
                label.set_halign (Gtk.Align.CENTER);
                label.set_xalign (0.5f);
                label.set_hexpand (true);
                label.add_css_class ("lyrics-line");

                var row = new Gtk.ListBoxRow ();
                row.set_child (label);
                row.set_activatable (l.time_ms != ~0ULL);
                row.set_focusable (false);
                if (l.time_ms != ~0ULL) {
                    row.set_cursor_from_name ("pointer");
                }
                lyrics_list_box.append (row);
            }

            lyrics_list_box.append (bottom_spacer);
            _loading_track = false;
        }

        public void update_playback_position (uint64 current_time_ms) {
            if (_sync_lyrics.length == 0) return;

            var first = _sync_lyrics.get (0);
            if (first == null) return;
            var f = (!)first;
            if (f.time_ms == ~0ULL) return;

            int active_index = -1;
            for (int i = 0; i < _sync_lyrics.length; i++) {
                var line = _sync_lyrics.get (i);
                if (line != null && current_time_ms >= ((!)line).time_ms) {
                    active_index = i;
                } else {
                    break;
                }
            }

            if (active_index != -1 && active_index != last_highlighted_index) {
                if (last_highlighted_index != -1) {
                    var old_row = lyrics_list_box.get_row_at_index (last_highlighted_index + 1);
                    if (old_row != null) {
                        unowned var r = (!)old_row;
                        r.remove_css_class ("active-lyric-line");
                        var label = r.get_child() as Gtk.Label;
                        label?.remove_css_class ("active-lyric-line");
                    }
                }

                var current_row = lyrics_list_box.get_row_at_index (active_index + 1);
                if (current_row != null) {
                    unowned var r = (!)current_row;
                    r.add_css_class ("active-lyric-line");
                    var label = r.get_child() as Gtk.Label;
                    label?.add_css_class ("active-lyric-line");

                    var now = GLib.get_monotonic_time ();
                    if (now - _last_user_scroll_time >= 3 * 1000000) {
                        int idx = active_index;
                        GLib.Idle.add (() => {
                            var row_to_scroll = lyrics_list_box.get_row_at_index (idx + 1);
                            if (row_to_scroll != null) {
                                unowned var row_ref = (!)row_to_scroll;
                                double x = 0, y = 0;
                                if (row_ref.translate_coordinates (lyrics_list_box, 0, 0, out x, out y)) {
                                    var adjustment = scrolled_window.get_vadjustment ();
                                    double viewport_height = scrolled_window.get_height ();
                                    if (viewport_height <= 0) {
                                        viewport_height = this.get_height ();
                                    }
                                    if (viewport_height <= 0) {
                                        viewport_height = 500.0;
                                    }
                                    double target_value = y - (viewport_height / 2.0) + (row_ref.get_height () / 2.0);
                                    target_value = target_value.clamp (adjustment.get_lower (), adjustment.get_upper () - adjustment.get_page_size ());

                                    var anim = _scroll_animation;
                                    if (anim != null) {
                                        ((!)anim).pause ();
                                    }
                                    var anim_target = new Adw.CallbackAnimationTarget ((val) => {
                                        adjustment.set_value (val);
                                    });
                                    _animating_scroll = true;
                                    _scroll_animation = new Adw.TimedAnimation (scrolled_window, adjustment.get_value (), target_value, 400, anim_target);
                                    ((!)_scroll_animation).done.connect (() => {
                                        _animating_scroll = false;
                                    });
                                    ((!)_scroll_animation).play ();
                                }
                            }
                            return false;
                        });
                    }
                }
                last_highlighted_index = active_index;
            }
        }
    }
}
