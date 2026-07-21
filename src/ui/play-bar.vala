namespace G4 {

    public class PlayBar : Gtk.Box {
        private Gtk.Scale _seek = new Gtk.Scale (Gtk.Orientation.HORIZONTAL, null);
        private PeakBar _peak = new PeakBar ();
        private Gtk.Label _positive = new Gtk.Label ("0:00");
        private Gtk.Label _negative = new Gtk.Label ("0:00");
        private Gtk.ToggleButton _repeat = new Gtk.ToggleButton ();
        private Gtk.Button _prev = new Gtk.Button ();
        private Gtk.Button _play = new Gtk.Button ();
        private Gtk.Button _next = new Gtk.Button ();
        private Gtk.ToggleButton _pip = new Gtk.ToggleButton ();
        private int _duration = 0;
        private int _position = 0;
        private bool _remain_progress = false;
        private bool _seeking = false;

        // Spotify UI Track Info (Left)
        private Gtk.Image _cover_image = new Gtk.Image ();
        private Gtk.Label _title_label = new Gtk.Label ("");
        private Gtk.Label _artist_label = new Gtk.Label ("");

        // Spotify UI Volume & Utilities (Right)
        private Gtk.ToggleButton _lyrics_btn = new Gtk.ToggleButton ();
        private Gtk.Button _vol_btn = new Gtk.Button ();
        private Gtk.Scale _vol_slider = new Gtk.Scale (Gtk.Orientation.HORIZONTAL, null);

        public Gtk.ToggleButton lyrics_button { get { return _lyrics_btn; } }

        public signal void position_seeked (double position);

        construct {
            orientation = Gtk.Orientation.HORIZONTAL;

            var app = (Application) GLib.Application.get_default ();
            var player = app.player;

            // 1. Left Cluster: Track Info
            _cover_image.set_size_request (48, 48);
            _cover_image.pixel_size = 48;

            _title_label.set_xalign (0.0f);
            _title_label.set_ellipsize (Pango.EllipsizeMode.END);
            _title_label.set_justify (Gtk.Justification.LEFT);
            _title_label.add_css_class ("title-leading");

            _artist_label.set_xalign (0.0f);
            _artist_label.set_ellipsize (Pango.EllipsizeMode.END);
            _artist_label.set_justify (Gtk.Justification.LEFT);
            _artist_label.add_css_class ("dim-label");
            _artist_label.add_css_class ("title-secondly");

            var left_info_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
            left_info_box.valign = Gtk.Align.CENTER;
            left_info_box.append (_title_label);
            left_info_box.append (_artist_label);

            var left_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 12);
            left_box.valign = Gtk.Align.CENTER;
            left_box.halign = Gtk.Align.START;
            left_box.width_request = 240;
            left_box.append (_cover_image);
            left_box.append (left_info_box);

            // 2. Center Cluster: Playback controls and seek bar
            _seek.set_range (0, _duration);
            _seek.halign = Gtk.Align.FILL;
            setup_seek_bar (player);

            _positive.valign = Gtk.Align.CENTER;
            _positive.add_css_class ("dim-label");
            _positive.add_css_class ("numeric");
            _positive.width_request = 40;
            _positive.set_xalign (1.0f);

            _negative.valign = Gtk.Align.CENTER;
            _negative.add_css_class ("dim-label");
            _negative.add_css_class ("numeric");
            _negative.width_request = 40;
            _negative.set_xalign (0.0f);

            make_widget_clickable (_negative).pressed.connect (() => remain_progress = !remain_progress);

            // Overlay peak bar on top of seeker slider
            _peak.can_target = false;
            _peak.align = Pango.Alignment.CENTER;
            _peak.halign = Gtk.Align.CENTER;
            _peak.width_request = 168;
            _peak.add_css_class ("dim-label");

            var seek_overlay = new Gtk.Overlay ();
            seek_overlay.child = _seek;
            seek_overlay.add_overlay (_peak);
            seek_overlay.hexpand = true;

            var seek_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
            seek_box.halign = Gtk.Align.FILL;
            seek_box.valign = Gtk.Align.CENTER;
            seek_box.append (_positive);
            seek_box.append (seek_overlay);
            seek_box.append (_negative);

            var buttons_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 16);
            buttons_box.halign = Gtk.Align.CENTER;
            buttons_box.append (_repeat);
            buttons_box.append (_prev);
            buttons_box.append (_play);
            buttons_box.append (_next);

            var center_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 6);
            center_box.halign = Gtk.Align.FILL;
            center_box.valign = Gtk.Align.CENTER;
            center_box.hexpand = true;
            center_box.append (buttons_box);
            center_box.append (seek_box);

            // 3. Right Cluster: Utility controls (lyrics, volume button, volume slider, PiP)
            _vol_btn.icon_name = "audio-volume-high-symbolic";
            _vol_btn.valign = Gtk.Align.CENTER;
            _vol_btn.add_css_class ("flat");

            _vol_slider.valign = Gtk.Align.CENTER;
            _vol_slider.width_request = 100;
            _vol_slider.set_range (0, 1.0);
            _vol_slider.draw_value = false;
            player.bind_property ("volume", _vol_slider.adjustment, "value", BindingFlags.SYNC_CREATE | BindingFlags.BIDIRECTIONAL);

            _vol_btn.clicked.connect (() => {
                if (player.volume > 0.0) {
                    player.volume = 0.0;
                } else {
                    player.volume = 0.5;
                }
            });

            player.notify["volume"].connect (() => {
                var vol = player.volume;
                if (vol <= 0.0) {
                    _vol_btn.icon_name = "audio-volume-muted-symbolic";
                } else if (vol < 0.3) {
                    _vol_btn.icon_name = "audio-volume-low-symbolic";
                } else if (vol < 0.7) {
                    _vol_btn.icon_name = "audio-volume-medium-symbolic";
                } else {
                    _vol_btn.icon_name = "audio-volume-high-symbolic";
                }
            });

            _lyrics_btn.icon_name = "audio-input-microphone-symbolic";
            _lyrics_btn.valign = Gtk.Align.CENTER;
            _lyrics_btn.tooltip_text = _("Lyrics");
            _lyrics_btn.add_css_class ("flat");

            _pip.valign = Gtk.Align.CENTER;
            _pip.icon_name = "picture-in-picture-symbolic";
            _pip.tooltip_text = _("Picture in Picture");
            _pip.add_css_class ("flat");
            _pip.toggled.connect (() => {
                var win = get_root () as Window;
                if (win != null) {
                    ((!)win).toggle_pip_mode ();
                }
            });

            var right_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
            right_box.valign = Gtk.Align.CENTER;
            right_box.halign = Gtk.Align.END;
            right_box.width_request = 240;
            right_box.append (_lyrics_btn);
            right_box.append (_vol_btn);
            right_box.append (_vol_slider);
            right_box.append (_pip);

            // 4. CenterBox assembly
            var main_box = new Gtk.CenterBox ();
            main_box.set_start_widget (left_box);
            main_box.set_center_widget (center_box);
            main_box.set_end_widget (right_box);
            main_box.hexpand = true;
            append (main_box);

            // Button styling
            _repeat.icon_name = "media-playlist-repeat-symbolic";
            _repeat.valign = Gtk.Align.CENTER;
            _repeat.tooltip_text = _("Single Loop");
            _repeat.add_css_class ("flat");
            _repeat.toggled.connect (() => {
                _repeat.icon_name = _repeat.active ? "media-playlist-repeat-song-symbolic" : "media-playlist-repeat-symbolic";
                app.single_loop = ! app.single_loop;
            });

            _prev.valign = Gtk.Align.CENTER;
            _prev.action_name = ACTION_APP + ACTION_PREV;
            _prev.icon_name = "media-skip-backward-symbolic";
            _prev.tooltip_text = _("Play Previous");
            _prev.add_css_class ("circular");

            _play.valign = Gtk.Align.CENTER;
            _play.action_name = ACTION_APP + ACTION_PLAY_PAUSE;
            _play.icon_name = "media-playback-start-symbolic";
            _play.tooltip_text = _("Play/Pause");
            _play.add_css_class ("circular");
            _play.set_size_request (48, 48);

            _next.valign = Gtk.Align.CENTER;
            _next.action_name = ACTION_APP + ACTION_NEXT;
            _next.icon_name = "media-skip-forward-symbolic";
            _next.tooltip_text = _("Play Next");
            _next.add_css_class ("circular");

            player.duration_changed.connect (on_duration_changed);
            player.position_updated.connect (on_position_changed);
            player.state_changed.connect (on_state_changed);

            app.music_changed.connect (on_music_changed);
            app.music_cover_parsed.connect (on_music_cover_parsed);

            on_music_changed (app.current_music);

            var settings = app.settings;
            settings.bind ("show-peak", _peak, "visible", SettingsBindFlags.DEFAULT);
            settings.bind ("peak-characters", _peak, "characters", SettingsBindFlags.DEFAULT);
            settings.bind ("remain-progress", this, "remain-progress", SettingsBindFlags.DEFAULT);
        }

        private void on_music_changed (Music? music) {
            if (music == null) {
                _title_label.set_text ("");
                _artist_label.set_text ("");
                _cover_image.set_from_paintable (null);
                return;
            }
            var m = (!)music;
            _title_label.set_text (m.title);
            _artist_label.set_text (m.artist);

            var app = (Application) GLib.Application.get_default ();
            var paintable = app.thumbnailer.find (m);
            if (paintable != null) {
                _cover_image.set_from_paintable (paintable);
            } else {
                _cover_image.set_from_paintable (app.icon);
            }
        }

        private void on_music_cover_parsed (Music? music) {
            var app = (Application) GLib.Application.get_default ();
            if (app.current_music == music) {
                on_music_changed (music);
            }
        }

        public double peak {
            set {
                _peak.peak = value;
            }
        }

        public double position {
            get {
                return _seek.get_value ();
            }
        }

        public bool remain_progress {
            get {
                return _remain_progress;
            }
            set {
                _remain_progress = value;
                update_negative_label ();
            }
        }

        public void on_size_changed (int bar_width, int bar_spacing) {
            // centerbox handles resizing automatically
        }

        private void on_duration_changed (Gst.ClockTime duration) {
            var value = GstPlayer.to_second (duration);
            _duration = (int) (value + 0.5);
            _seek.set_range (0, _duration);
            update_negative_label ();
        }

        private void on_position_changed (Gst.ClockTime position) {
            if (!_seeking) {
                update_position (position);
            }
        }

        private void on_state_changed (Gst.State state) {
            var playing = state == Gst.State.PLAYING;
            _play.icon_name = playing ? "media-playback-pause-symbolic" : "media-playback-start-symbolic";
        }

        private void setup_seek_bar (GstPlayer player) {
            _seek.change_value.connect ((type, value) => {
                if (_seeking) {
                    position_seeked (value);
                    update_position (GstPlayer.from_second (value));
                    return true;
                }
                return false;
            });

            Gtk.GestureClick? click_gesture = null;
            var controllers = _seek.observe_controllers ();
            for (var i = 0; i < controllers.get_n_items (); i++) {
                var controller = controllers.get_item (i);
                if (controller is Gtk.GestureClick) {
                    click_gesture = (Gtk.GestureClick) controller;
                    break;
                }
            }
            if (click_gesture == null) {
                click_gesture = new Gtk.GestureClick ();
                _seek.add_controller ((!)click_gesture);
            }
            var gesture = (!)click_gesture;
            gesture.set_button (0);
            gesture.pressed.connect(() => _seeking = true);
            gesture.released.connect(() => {
                _seeking = false;
                player.seek(GstPlayer.from_second (_seek.get_value ()));
            });
        }

        private void update_negative_label () {
            if (_remain_progress)
                _negative.label = "-" + format_time (_duration - _position);
            else
                _negative.label = format_time (_duration);
        }

        private void update_position (Gst.ClockTime position) {
            var value = GstPlayer.to_second (position);
            if (_position != (int) value) {
                _position = (int) value;
                _positive.label = format_time (_position);
                if (_remain_progress)
                    _negative.label = "-" + format_time (_duration - _position);
            }
            _seek.set_value (value);
        }
    }

    public static string format_time (int seconds) {
        var sb = new StringBuilder ();
        var hours = seconds / 3600;
        var minutes = seconds / 60;
        seconds -= minutes * 60;
        if (hours > 0) {
            minutes -= hours * 60;
            sb.printf ("%d:%02d:%02d", hours, minutes, seconds);
        } else {
            sb.printf ("%d:%02d", minutes, seconds);
        }
        return sb.str;
    }

    public static Gtk.GestureClick make_widget_clickable (Gtk.Widget label) {
        var controller = new Gtk.GestureClick ();
        controller.button = Gdk.BUTTON_PRIMARY;
        label.add_controller (controller);
        label.set_cursor_from_name ("pointer");
        return controller;
    }
}
